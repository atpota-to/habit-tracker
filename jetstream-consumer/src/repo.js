// repo.js
// Read a whole repo from its PDS (com.atproto.repo.listRecords) through the
// same registry and ingest path the live consumer uses. backfill.js runs it
// once over many repos (backfillRepo); accounts.js runs it for an account
// that is active again after its rows were purged, and asks a remembered
// account's PDS whether it is (repoStatus).
//
// Every request goes through outbound.js's host rules: the DID document names
// the did:web host and the PDS, and anyone can write those, so nothing is
// asked of a host that isn't https on a public DNS name (no IP literal, no
// local name, no private, loopback or link-local address), and no redirect
// is followed.

import { logger } from './logger.js';
import { BY_NSID, WANTED_COLLECTIONS } from './collections.js';
import { ingestCommit } from './ingest.js';
import { purgedSince, selectIn, deleteMatch, newTally, whenWritten } from './db.js';
import { getGuarded, outboundUrl } from './outbound.js';

const INACTIVE = 'trackerapp_inactive_accounts';

const HTTP_TIMEOUT_MS = 15000;
const PLC = 'https://plc.directory'; // matches resolver.js (ops code, not app code)
const BSKY = 'https://public.api.bsky.app';
const PAGE = 100; // listRecords page size (max)
const HEADERS = { 'User-Agent': 'TrackerBackfill/1.0', Accept: 'application/json' };

/** GET under the host rules: `{ status, ok, json }`, or `{ refused }` (the host rules said no) or `{ failed }` (no answer). */
async function request(url) {
  try {
    return await getGuarded(url, { timeoutMs: HTTP_TIMEOUT_MS, headers: HEADERS });
  } catch (err) {
    if (err?.code === 'blocked-host') {
      logger.warn('Host refused by the host rules: not called', { url: JSON.stringify(String(url).slice(0, 200)), err: err.message });
      return { refused: err.message };
    }
    logger.debug('GET failed', { url, code: err?.code, err: String(err?.message || err) });
    return { failed: err?.code || 'unreachable' };
  }
}

export async function getJson(url) {
  const res = await request(url);
  if (!res.ok) {
    if (res.status) logger.debug('GET not ok', { url, status: res.status });
    return null;
  }
  return res.json;
}

/** handle (or did) -> did */
export async function toDid(handleOrDid) {
  if (handleOrDid.startsWith('did:')) return handleOrDid;
  const handle = handleOrDid.replace(/^@/, '');
  const data = await getJson(`${BSKY}/xrpc/com.atproto.identity.resolveHandle?handle=${encodeURIComponent(handle)}`);
  if (!data?.did) throw new Error(`could not resolve handle: ${handleOrDid}`);
  return data.did;
}

/**
 * did -> PDS origin (did:plc via the PLC directory, did:web via well-known).
 * Throws when there is none, or when the DID's host or the PDS it names fails
 * the host rules (outbound.js): then nothing is asked of it.
 */
export async function resolvePds(did) {
  let res;
  if (did.startsWith('did:web:')) {
    const parts = did.slice('did:web:'.length).split(':').map(decodeURIComponent);
    const host = parts[0];
    const path = parts.length > 1 ? `/${parts.slice(1).join('/')}/did.json` : '/.well-known/did.json';
    res = await request(`https://${host}${path}`);
  } else {
    res = await request(`${PLC}/${encodeURIComponent(did)}`);
  }
  if (res.refused) throw new Error(`the DID document's host fails the host rules: ${res.refused}`);
  const doc = res.ok ? res.json : null;
  const svc = Array.isArray(doc?.service)
    ? doc.service.find((s) => s && (s.id === '#atproto_pds' || s.id === `${did}#atproto_pds` || s.type === 'AtprotoPersonalDataServer'))
    : null;
  if (typeof svc?.serviceEndpoint !== 'string') throw new Error(`no #atproto_pds endpoint for ${did}`);
  const url = outboundUrl(svc.serviceEndpoint);
  if (!url) throw new Error(`the #atproto_pds endpoint fails the host rules: ${JSON.stringify(svc.serviceEndpoint.slice(0, 200))}`);
  return url.origin;
}

/**
 * The account's hosting status at its own PDS (com.atproto.sync.getRepoStatus:
 * { did, active, status?, rev? }): `{ active, status }`, or `{ unknown }` with
 * why (RepoNotFound: that PDS doesn't hold it; refused: a host fails the host
 * rules; or no usable answer).
 */
export async function repoStatus(did) {
  let pds;
  try {
    pds = await resolvePds(did);
  } catch (err) {
    return { unknown: String(err?.message || err) };
  }
  const res = await request(`${pds}/xrpc/com.atproto.sync.getRepoStatus?did=${encodeURIComponent(did)}`);
  if (res.refused) return { unknown: 'refused' };
  if (!res.status) return { unknown: res.failed || 'unreachable' };
  const body = res.json;
  if (!res.ok) return { unknown: typeof body?.error === 'string' ? body.error : `HTTP ${res.status}` };
  if (body?.did !== did || typeof body?.active !== 'boolean') return { unknown: 'not a getRepoStatus answer' };
  return { active: body.active, status: typeof body.status === 'string' ? body.status : null };
}

/** The repo's newest revision (com.atproto.sync.getLatestCommit), or null. */
export async function latestRev(pds, did) {
  const data = await getJson(`${pds}/xrpc/com.atproto.sync.getLatestCommit?did=${encodeURIComponent(did)}`);
  return typeof data?.rev === 'string' ? data.rev : null;
}

/**
 * Async-iterate every record in a repo collection, following the cursor.
 * Throws when a page doesn't come back, so a caller can tell a short read
 * from the end of the collection. The PDS picks the cursor, so a listing is
 * bounded: a cursor it gave before ends it (thrown, as a page not read), and
 * so does `deadline` (a time, ms) passing before the next page; `stopped()`
 * (optional) ends it quietly before a page.
 */
export async function* listRecords(pds, did, collection, { deadline = null, stopped = null } = {}) {
  let cursor;
  const seen = new Set();
  do {
    if (stopped?.()) return;
    if (deadline != null && Date.now() >= deadline) throw new Error(`listRecords out of time: ${collection}`);
    const url = new URL(`${pds}/xrpc/com.atproto.repo.listRecords`);
    url.searchParams.set('repo', did);
    url.searchParams.set('collection', collection);
    url.searchParams.set('limit', String(PAGE));
    if (cursor) url.searchParams.set('cursor', cursor);
    const data = await getJson(url.toString());
    if (!data) throw new Error(`listRecords failed: ${collection}`);
    for (const rec of data.records || []) yield rec; // { uri, cid, value }
    cursor = data.cursor ? String(data.cursor) : null;
    if (cursor && seen.has(cursor)) throw new Error(`listRecords cursor repeated: ${collection}`);
    if (cursor) seen.add(cursor);
  } while (cursor);
}

const rkeyOf = (uri) => uri.split('/').pop();

/**
 * Ingest every record of `did` in the registry's collections. `onCollection`
 * (optional) hears each collection's count as it goes (and at its end) and may flush. Returns
 * { listed, failed, purged }: `failed` names collections whose read broke off.
 *
 * A read-back (accounts.js) passes `requireRev` (without the repo's revision
 * the records this process saw commits for recently would be skipped, so it
 * throws to be tried again), `since` (its purge mark: the read stops, with
 * `purged: true`, once the account is purged again), `restore`, `tally` and
 * `t` (the time_us of the event that brought the account back: each row holds
 * it against the saved cursor until written), passed on to ingestCommit, and
 * `deadline` (a time, ms): a collection not read by then counts as failed, so
 * a PDS that pages forever can't hold a read-back slot (accounts.js) for good.
 */
export async function syncRepo(did, { onCollection = null, requireRev = false, since = null, restore = null, tally = null, t = null, deadline = null } = {}) {
  const pds = await resolvePds(did);
  const rev = await latestRev(pds, did);
  if (!rev && requireRev) throw new Error('no repo revision (com.atproto.sync.getLatestCommit)');
  const opts = { fromRepoRead: true, since, restore, tally, t };
  const stopped = () => since != null && purgedSince(did, since);
  let listed = 0;
  const failed = [];
  for (const collection of WANTED_COLLECTIONS) {
    if (stopped()) break;
    if (deadline != null && Date.now() >= deadline) {
      failed.push(collection); // out of time: not asked
      continue;
    }
    const def = BY_NSID.get(collection);
    let n = 0;
    try {
      for await (const rec of listRecords(pds, did, collection, { deadline, stopped })) {
        if (stopped()) break;
        const commit = { operation: 'create', collection, rkey: rkeyOf(rec.uri), record: rec.value, cid: rec.cid, rev };
        if ((await ingestCommit(def, did, commit, opts)) === 'upsert') n++;
        if (onCollection && n && n % 200 === 0) await onCollection(collection, n, false);
      }
    } catch (err) {
      failed.push(collection);
      logger.error('listRecords failed', { did, collection, err: String(err) });
    }
    if (onCollection) await onCollection(collection, n, true);
    listed += n;
  }
  return { pds, listed, failed, purged: stopped() };
}

/**
 * backfill.js's read of one repo. An account the consumer purged and still
 * remembers (trackerapp_inactive_accounts: its read-back gave up, and the
 * consumer's log says to run backfill.js) is restored the way the read-back
 * does it: its rows and their notifications at their own time (`restore`), so
 * they don't top the feeds or read as new, and its inactive row cleared, only
 * as it was read, once every row is written. Any other repo is read as
 * before. Returns syncRepo's result, plus `restored` and `cleared`.
 */
export async function backfillRepo(did, { onCollection = null } = {}) {
  const { data, error } = await selectIn(INACTIVE, 'did', [did], 'did,purged_at');
  if (error) throw new Error(`could not read ${INACTIVE}: ${error.message || error.code || 'failed'}`);
  const purgedAt = (data || []).find((r) => r.did === did)?.purged_at;
  if (!purgedAt) return { ...(await syncRepo(did, { onCollection })), restored: false, cleared: false };
  const tally = newTally();
  const res = await syncRepo(did, { onCollection, restore: { purgedAt }, tally });
  let cleared = false;
  if (!res.failed.length && (await whenWritten(tally))) {
    const del = await deleteMatch(INACTIVE, { did, purged_at: purgedAt });
    cleared = !del.error && !del.dryRun;
  }
  return { ...res, restored: true, cleared };
}
