/**
 * The groups on the group host we run, and how many people are in each
 * (D-68, group-host/README.md "Counting the groups"), for the people who look
 * after it (api/admin/groups.js).
 *
 * Two ways to ask, and never more than they say:
 *
 *   the count        GET <host>/gate/census, with GROUP_HOST_CENSUS_KEY: each
 *                    group's address, the day it came, how many are in it and
 *                    whether it is on, and how many people that is in all
 *   the public list  com.atproto.sync.listRepos and describeRepo, which the
 *                    host tells anyone: which groups there are, and no counts.
 *                    Where no key is set, or the count doesn't come
 *
 * Nothing here can say who is in a group, who runs it or what is in it: the
 * count is made without them, and whatever else an answer held is left behind
 * in `cleanCount`. Nothing is kept: each call asks the host, and only the log's
 * reason for a failure stays, which names no group.
 */

const WAIT_MS = 8 * 1000;
const MOST_GROUPS = 5000;
const PAGE = 500;
// Addresses for the public list, each a question of its own.
const MOST_ASKED = 200;
const ASKED_AT_ONCE = 8;
// The least group-host/gate.cjs takes as a key.
const KEY_LEAST = 32;
const STATES = ['on', 'off', 'down', 'arriving'];
const DID_RE = /^did:[a-z0-9]+:[a-zA-Z0-9._:%-]+$/;
const DAY_RE = /^\d{4}-\d{2}-\d{2}$/;

const isDid = (v) => typeof v === 'string' && v.length <= 256 && DID_RE.test(v);
const addressOf = (v) => (typeof v === 'string' && v.length <= 253 && /^[a-z0-9-]+(\.[a-z0-9-]+)+$/i.test(v) ? v.toLowerCase() : null);
const countOf = (v) => (Number.isSafeInteger(v) && v >= 0 ? v : null);

const hostnameOf = (url) => {
  try {
    return new URL(url).hostname.toLowerCase();
  } catch {
    return '';
  }
};

/**
 * Is the host New group starts groups on one of ours? A host under the app's
 * own name is, and so is one that gave us the key to its count. Another's
 * (GROUP_HOST_URL may name any) isn't ours to list the groups of.
 */
function isOurHost({ groupHostUrl, frontendUrl, key } = {}) {
  const host = hostnameOf(groupHostUrl);
  if (!host) return false;
  if (key) return true;
  const ours = hostnameOf(frontendUrl).replace(/^www\./, '');
  return ours.includes('.') && host.endsWith(`.${ours}`);
}

/** The count as it may go on: what is named here and nothing else it held. Null for what isn't one. */
function cleanCount(data) {
  if (!data || data.v !== 1 || !Number.isSafeInteger(data.at) || data.at <= 0 || !Array.isArray(data.groups)) return null;
  const groups = data.groups
    .filter((g) => isDid(g?.did))
    .slice(0, MOST_GROUPS)
    .map((g) => ({
      did: g.did,
      address: addressOf(g.address),
      since: DAY_RE.test(g.since) ? g.since : null,
      members: countOf(g.members),
      state: STATES.includes(g.state) ? g.state : 'on',
      public: g.public === true,
    }));
  return { at: data.at, people: countOf(data.people), groups };
}

async function ask(fetchOf, url, headers = {}) {
  const res = await fetchOf(url, { headers: { Accept: 'application/json', ...headers }, redirect: 'error', signal: AbortSignal.timeout(WAIT_MS) });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.json();
}

/** The host's own count, or a throw. */
async function readCount(hostUrl, key, fetchOf) {
  const count = cleanCount(await ask(fetchOf, `${hostUrl}/gate/census`, { Authorization: `Bearer ${key}` }));
  if (!count) throw new Error('not a count');
  return count;
}

/** Which groups there are, as the host tells anyone. An address it won't say (a group switched off) is null. */
async function readPublicList(hostUrl, fetchOf) {
  const groups = [];
  let cursor = '';
  do {
    const page = await ask(fetchOf, `${hostUrl}/xrpc/com.atproto.sync.listRepos?limit=${PAGE}${cursor ? `&cursor=${encodeURIComponent(cursor)}` : ''}`);
    if (!Array.isArray(page?.repos)) throw new Error('not a list');
    for (const r of page.repos) {
      if (!isDid(r?.did)) continue;
      const state = r.active !== false ? 'on' : r.status === 'takendown' ? 'down' : 'off';
      groups.push({ did: r.did, address: null, since: null, members: null, state, public: null });
    }
    const next = typeof page.cursor === 'string' && page.cursor !== cursor ? page.cursor : '';
    cursor = page.repos.length ? next : '';
  } while (cursor && groups.length < MOST_GROUPS);

  const wanted = groups.filter((g) => g.state === 'on').slice(0, MOST_ASKED);
  let at = 0;
  const next = async () => {
    while (at < wanted.length) {
      const g = wanted[at++];
      const said = await ask(fetchOf, `${hostUrl}/xrpc/com.atproto.repo.describeRepo?repo=${encodeURIComponent(g.did)}`).catch(() => null);
      g.address = addressOf(said?.handle);
    }
  };
  await Promise.all(Array.from({ length: ASKED_AT_ONCE }, next));
  return groups.slice(0, MOST_GROUPS);
}

/**
 * The groups here, as the page reads them:
 *
 *   { host, counts, at, people, groups: [{ did, address, since, members, state, public }] }
 *
 * `counts` says what the figures are: 'ready' as of `at` (ms); 'unset' where no
 * key is, and 'failed' where the count didn't come, each with the public list,
 * every figure null. Throws only when neither could be had.
 */
async function hostedGroups({ groupHostUrl, key, fetchOf = (...a) => fetch(...a), log = console.warn } = {}) {
  const host = hostnameOf(groupHostUrl);
  let counts = 'unset';
  if (key) {
    try {
      if (key.length < KEY_LEAST) throw new Error(`GROUP_HOST_CENSUS_KEY is under ${KEY_LEAST} characters`);
      return { host, counts: 'ready', ...(await readCount(groupHostUrl, key, fetchOf)) };
    } catch (e) {
      counts = 'failed';
      log(`⚠️ [Hosted groups] The count didn't come: ${(e && e.message) || e}`);
    }
  }
  return { host, counts, at: null, people: null, groups: await readPublicList(groupHostUrl, fetchOf) };
}

module.exports = { isOurHost, cleanCount, hostedGroups, KEY_LEAST };
