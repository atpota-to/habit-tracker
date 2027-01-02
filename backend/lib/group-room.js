/**
 * Who may start a group on this app's own group host, and how many (D-73,
 * docs/GROUPS.md "Who may start a group").
 *
 *   without support   one group, after logging on 7 different days
 *   supporting        up to 5 at once, no wait
 *
 * A day is one on which a log of theirs first reached our index, never a date
 * in a record: those are whatever their writer says, and a year of them can be
 * written in a minute (sql/041). What counts as support is lib/supporters.js's
 * to say, full access without paying included.
 *
 * Two ask: /groups/rpc before it starts a group from our app, and the gate in
 * front of the host for every other app and the host's own console
 * (group-host/gate.cjs, /groups/gate). Joining a group, and a private group on
 * one's own account, are never asked about.
 *
 * A read that failed is never an answer: it throws GROUP_ROOM_READ_FAILED, and
 * no group is started.
 */

const { isStripeReady } = require('./stripe');

const GROUP_ROOM_READ_FAILED = 'GROUP_ROOM_READ_FAILED';
const STARTS_TABLE = 'trackerapp_group_starts';
const ASK_MS = 4000;

const whole = (v, otherwise) => {
  const text = String(v ?? '').trim();
  return /^\d{1,4}$/.test(text) ? Number(text) : otherwise;
};

/**
 * The numbers, here on the server so they can change with no release of either
 * app: `{ days, free, supporters }`.
 */
function groupRule(env = process.env) {
  return {
    days: whole(env.GROUP_DAYS, 7),
    free: whole(env.FREE_GROUPS, 1),
    supporters: whole(env.SUPPORTER_GROUPS, 5),
  };
}

/**
 * What the rule says of someone. Pure.
 *
 * `groups` is how many they started that are still there. `reason` is null when
 * they may, else what stands in the way: `stopped` (a moderator stopped the
 * account, D-66), `full` or `days`.
 */
function decide({ days, groups, supporter, stopped }, rule) {
  const most = supporter ? rule.supporters : rule.free;
  let reason = null;
  if (stopped) reason = 'stopped';
  else if (groups >= most) reason = 'full';
  else if (!supporter && days < rule.days) reason = 'days';
  return { may: !reason, reason, days: Math.min(days, rule.days), daysNeeded: rule.days, groups, most, supporter };
}

const many = (n, one) => `${n} ${one}${n === 1 ? '' : 's'}`;

/**
 * A refusal in words, for whoever meets it in any app or the host's console,
 * so it names ours. Support is named only where it can be had and would help.
 */
function refusalWords(room) {
  const { reason, days, daysNeeded, groups, most, supporter, supporterMost } = room;
  if (reason === 'days') {
    const offer = supporterMost > 0 ? ' Supporters of Ethogram don’t wait.' : '';
    return `You can start a group here once you’ve logged on ${many(daysNeeded, 'different day')} in Ethogram. So far that’s ${days}.${offer}`;
  }
  if (reason === 'full') {
    if (!most) return supporterMost > 0 ? 'Supporters of Ethogram can start groups here.' : 'You can’t start a group here.';
    const offer = !supporter && supporterMost > most ? ` Supporters of Ethogram can have ${supporterMost}.` : '';
    return `You’ve started ${groups === 1 ? 'a group' : many(groups, 'group')} here, and ${most === 1 ? 'one' : most} is the most you can have. Deleting a group makes room.${offer}`;
  }
  return 'You can’t start a group here.';
}

const failed = (message) => Object.assign(new Error(message), { status: 503, error: GROUP_ROOM_READ_FAILED });

/** What is read and kept, over Supabase and the group host. */
function liveStore({ hostUrl = null, getClient = null, fetchHost = null } = {}) {
  const client = () => {
    const supabase = (getClient || require('./supabase').getSupabaseClient)();
    if (!supabase) throw failed('Supabase unavailable');
    return supabase;
  };
  return {
    /** `{ days, groups: [did], stopped }` (sql/041). */
    async read(did) {
      const { data, error } = await client().rpc('trackerapp_group_room', { p_did: did });
      if (error) throw failed(error.message);
      if (!Number.isInteger(data?.days) || !Array.isArray(data.groups) || typeof data.stopped !== 'boolean') {
        throw failed(`trackerapp_group_room answered ${JSON.stringify(data)}`);
      }
      return data;
    },
    async supports(did) {
      const { supporter } = await require('./supporters').readSupport(did);
      return !!supporter?.active;
    },
    /** Is a group still on the host? null when the host didn't say. */
    async there(group) {
      if (!hostUrl) return null;
      const url = new URL('/xrpc/com.atproto.sync.getRepoStatus', hostUrl);
      url.searchParams.set('did', group);
      try {
        const res = await (fetchHost || require('./hosts').publicFetch)(url, { signal: AbortSignal.timeout(ASK_MS) });
        const said = await res.json();
        // One that is switched off, or taken down, is still there.
        if (res.ok) return said?.did === group ? true : null;
        return said?.error === 'RepoNotFound' ? false : null;
      } catch {
        return null;
      }
    },
    async forget(did, groups) {
      const { error } = await client().from(STARTS_TABLE).delete().eq('did', did).in('group_did', groups);
      if (error) throw failed(error.message);
    },
    /** Whoever started it last is whose it is: one that left and came back is its new starter's. */
    async keep(did, group) {
      const { error } = await client()
        .from(STARTS_TABLE)
        .upsert({ group_did: group, did, started_at: new Date().toISOString() }, { onConflict: 'group_did' });
      if (error) throw failed(error.message);
    },
  };
}

/**
 * Whether `did` may start a group now: decide()'s answer, with `supporterMost`,
 * how many a supporter may have, null where support can't be had.
 *
 * `moving` is the account being brought here, when it is one: a move begun
 * again is still the same group. The host is asked whether the groups they
 * started are still there only when that would change the answer.
 */
async function roomFor(did, { store, moving = null, rule = groupRule(), payable = isStripeReady() }) {
  const [kept, supporter] = await Promise.all([store.read(did), store.supports(did)]);
  let groups = kept.groups.filter((g) => g !== moving);
  const ruling = () => decide({ days: kept.days, groups: groups.length, supporter, stopped: kept.stopped }, rule);
  let room = ruling();
  if (room.reason === 'full' && groups.length) {
    const there = await Promise.all(groups.map((g) => store.there(g)));
    const gone = groups.filter((_, i) => there[i] === false);
    if (gone.length) {
      // Counted as gone now; a row that stays is asked about again next time.
      await store.forget(did, gone).catch((e) => console.warn('⚠️ [Groups] couldn’t drop a start:', e.message));
      groups = groups.filter((g) => !gone.includes(g));
      room = ruling();
    }
    if (room.reason === 'full' && groups.length - there.filter((t) => t === null).length < room.most) {
      throw failed('the group host didn’t say which groups are still there');
    }
  }
  return { ...room, supporterMost: payable ? rule.supporters : null };
}

module.exports = { GROUP_ROOM_READ_FAILED, groupRule, decide, refusalWords, liveStore, roomFor };
