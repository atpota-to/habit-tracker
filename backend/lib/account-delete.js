/**
 * Deleting what the server keeps about one account: the rules of
 * POST /account/delete (api/account/delete.js; docs/design/account-deletion.md
 * §9.1), over dependencies a script can fake. Nothing here deletes anything at
 * the account's host: the app does that first, and this asks the host whether
 * it did.
 */

const { ownHostFetch } = require('./hosts');
const { APP_COLLECTIONS } = require('./scopes');

const HOST_MS = 8000; // one look at the host, its DID document included
const TOKENS_MS = 5000;
const STRIPE_MS = 8000;
const BOARD_MS = 26 * 1000; // sql/028 gives the refresh 25 s
// A function runs for 30 s at most: this long after the tokens' row is gone, no
// request that had read it can still be writing to the account.
const SETTLE_MS = 32 * 1000;
const MARK_MS = 365 * 24 * 60 * 60 * 1000; // sql/028's 365 days
// How long after 4 another call still works out the standings, 25 s of the
// database's each. Later the consumer has: it does every day.
const BOARD_AGAIN_MS = 60 * 60 * 1000;
const HOST_BYTES = 1_000_000; // a host is a stranger's server; what is asked for is a few KB

/** What the host says when it will let nobody at the account's records. */
const REFUSALS = {
  RepoDeactivated: 'deactivated',
  AccountDeactivated: 'deactivated',
  RepoSuspended: 'barred',
  RepoTakendown: 'barred',
  AccountTakedown: 'barred',
  RepoNotFound: 'barred',
};

class DeleteRefused extends Error {
  constructor(status, code, more = {}) {
    super(code);
    Object.assign(this, { status, code, more });
  }
}

/** `promise`, or `late` once `ms` have gone by. Never rejects after it lost. */
function within(ms, promise, late) {
  let timer;
  const clock = new Promise((resolve) => { timer = setTimeout(() => resolve(late), ms); });
  return Promise.race([promise, clock]).finally(() => clearTimeout(timer));
}

/**
 * What the account's host lists of ours now, with no sign-in:
 *   { collections: [ours it lists] }
 *   { refuses: 'deactivated' | 'barred' }   it says so itself, in JSON
 *   { unreachable: true }                   no answer, or none that can be read
 * Only a JSON object with an array `collections`, for this account, is an
 * answer: a page of HTML with a 200 would otherwise read as "nothing left".
 * Nor is it one from where a host sends us on to, or one of a size no host has.
 */
async function lookAtHost(did, { pdsFor, fetch: ask = ownHostFetch, timeoutMs = HOST_MS }) {
  const signal = AbortSignal.timeout(timeoutMs);
  const look = async () => {
    let host;
    try {
      host = await pdsFor(did, { fresh: true });
    } catch (e) {
      // The directory says the DID itself was ended.
      if (e && e.status === 410) return { refuses: 'barred' };
      throw e;
    }
    if (!host || !/^https:\/\//i.test(host)) return { unreachable: true };
    const url = `${String(host).replace(/\/+$/, '')}/xrpc/com.atproto.repo.describeRepo?repo=${encodeURIComponent(did)}`;
    const res = await ask(url, { headers: { accept: 'application/json' }, redirect: 'error', signal });
    const body = JSON.parse(await textOf(res, HOST_BYTES));
    if (!body || typeof body !== 'object') return { unreachable: true };
    if (res.ok) {
      if (!Array.isArray(body.collections) || (body.did != null && body.did !== did)) return { unreachable: true };
      return { collections: APP_COLLECTIONS.filter((c) => body.collections.includes(c)) };
    }
    if (res.status < 500 && Object.hasOwn(REFUSALS, body.error)) return { refuses: REFUSALS[body.error] };
    return { unreachable: true };
  };
  return within(timeoutMs, look().catch(() => ({ unreachable: true })), { unreachable: true });
}

/** An answer's text; throws once it is longer than `most` bytes. */
async function textOf(res, most) {
  const parts = [];
  let size = 0;
  for await (const part of res.body || []) {
    size += part.length;
    if (size > most) throw new Error('too long'); // which ends the request
    parts.push(part);
  }
  return Buffer.concat(parts).toString('utf8');
}

/** The session, from the table: `{ did }`, `{ again, ranAt }`, or a refusal. */
async function readSession(token, deps) {
  const s = await deps.validateSession(token);
  if (s.userDid) return { did: s.userDid };
  if (s.dataDeleted) return { again: true, ranAt: Number.isFinite(s.expiresAt) ? s.expiresAt - MARK_MS : null };
  if (s.error) throw new DeleteRefused(503, 'VALIDATION_TRANSIENT_ERROR');
  throw new DeleteRefused(401, 'FRONTEND_SESSION_INVALID');
}

/**
 * The whole of it. Answers `{ again, recordsLeft, support, counts }`, or throws
 * DeleteRefused with nothing deleted (or, for a second NULL and a database
 * error, nothing known to be). Safe to call again at any point.
 */
async function deleteAccount({ token, did, recordsKept }, deps) {
  let done = null; // what sql/028 answered
  let ranAt = null;
  let again = false;

  for (let look = 0; !done && !again; look++) {
    // 1. The session.
    const session = await readSession(token, deps);
    if (session.again) {
      again = true;
      ranAt = session.ranAt;
      break;
    }
    if (session.did !== did) throw new DeleteRefused(409, 'WRONG_ACCOUNT');
    if (look > 1) throw new DeleteRefused(500, 'SERVER_DELETE_FAILED');

    // 2. What the host still lists. Not one record of ours, or the person said so.
    if (!recordsKept) {
      const host = await deps.lookAtHost(did);
      if (host.refuses) throw new DeleteRefused(409, 'HOST_REFUSES', { reason: host.refuses });
      if (!host.collections) throw new DeleteRefused(503, 'HOST_UNREACHABLE');
      if (host.collections.length) throw new DeleteRefused(409, 'RECORDS_LEFT', { collections: host.collections });
    }

    // 3. The tokens, at the host. Best effort: 4 takes away what could use them.
    await within(TOKENS_MS + 500, Promise.resolve(deps.endTokens(did, { timeoutMs: TOKENS_MS })).catch(() => {}), null);

    // 4. Everything, in one transaction, or nothing. NULL: the session ended
    // meanwhile (its other device's call), so it is looked at once more.
    try {
      done = await deps.forget(did, token);
    } catch (error) {
      console.error('❌ [Account delete] the database:', error && error.message);
      throw new DeleteRefused(500, 'SERVER_DELETE_FAILED');
    }
    if (done) ranAt = deps.now();
  }

  // 5. Stripe, the standings, and the wait, at once.
  const support = done && Array.isArray(done.support) ? done.support : [];
  const stripeIds = support.filter((s) => s.provider === 'stripe' && !String(s.id).startsWith('legacy:')).map((s) => s.id);
  const board = again ? ranAt !== null && deps.now() - ranAt < BOARD_AGAIN_MS : !!(done && done.board);
  const [stripe] = await Promise.all([
    stripeIds.length ? within(STRIPE_MS, cancel(stripeIds, deps), 'pending') : null,
    // A call that worked and whose answer was lost may never have got this far.
    board ? within(BOARD_MS, refresh(deps), null) : null,
    deps.sleep(Math.min(SETTLE_MS, Math.max(0, (ranAt ?? deps.now()) + SETTLE_MS - deps.now()))),
  ]);

  // What a request already under way when 4 ran still wrote to our tables (a
  // purchase being checked, a reminder being set). Only after a deletion of
  // this very call: a marked session no longer says whose it was.
  if (done) {
    try {
      await deps.forgetLate(did);
    } catch (error) {
      console.error('❌ [Account delete] the second look:', error && error.message);
    }
  }

  // 6. Anything saved while this finished. No answer: the first look found none.
  const last = recordsKept ? null : await deps.lookAtHost(did).catch(() => null);

  return {
    again,
    recordsLeft: (last && last.collections) || [],
    support: again ? null : {
      stripe,
      billing: support.map(({ provider, renews = null, until = null }) => (
        { provider, renews, until: until === null ? null : new Date(until).toISOString() })),
    },
    counts: { rows: (done && done.rows) || 0, stripe: stripeIds.length },
  };
}

async function cancel(ids, deps) {
  try {
    // One that isn't in the list any more was cancelled meanwhile.
    const { failed } = await deps.cancelUnowned({ ids, limit: ids.length });
    return failed.length ? 'pending' : 'cancelled';
  } catch (error) {
    console.error('❌ [Account delete] Stripe:', error && error.message);
    return 'pending';
  }
}

async function refresh(deps) {
  try {
    await deps.refreshLeaderboard();
  } catch (error) {
    console.error('❌ [Account delete] the leaderboard:', error && error.message);
  }
}

/** sql/028's functions, over the service key's client. */
function liveDatabase(getClient) {
  const rpc = async (name, args) => {
    const supabase = getClient();
    if (!supabase) throw new Error('Supabase unavailable');
    const { data, error } = await supabase.rpc(name, args);
    if (error) throw new Error(`${name}: ${error.message}`);
    return data;
  };
  return {
    forget: (did, token) => rpc('trackerapp_delete_account', { p_did: did, p_token: token }),
    forgetLate: (did) => rpc('trackerapp_forget_private', { p_did: did, p_late: true }),
    refreshLeaderboard: () => rpc('trackerapp_refresh_leaderboard'),
  };
}

module.exports = {
  HOST_MS,
  SETTLE_MS,
  MARK_MS,
  DeleteRefused,
  lookAtHost,
  deleteAccount,
  liveDatabase,
};
