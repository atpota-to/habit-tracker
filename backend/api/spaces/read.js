/**
 * Read a space across its writers (POST /spaces/read).
 *
 * POST with the frontend session token (Bearer) and JSON
 *   { space, collections: string[], dids?: string[] }
 * `space` is one of the app's three space types; every collection must be one
 * that type declares (plus com.atproto.memberspace.member in an app-made
 * group, for its published members). `dids` narrows the writers read; it never
 * widens them.
 *
 * Or one record:
 *   { space, record: { did, collection, rkey }, collections?: [collection], dids? }
 * `collection` must be one the type declares, `rkey` a record key, and `did`
 * one of `dids` when `dids` is given (`collections`, if sent, names only the
 * record's collection). After the same credential, writer-set and roster
 * checks, that writer's PDS is asked with com.atproto.space.getRecord (the
 * credential and the Atproto-Space-Want-Mac header the alpha requires of a
 * credentialed getRecord), and the answer has the usual shape: records holds
 * that record, or nothing when it isn't there (not in the writer set, or the
 * host says RecordNotFound or RepoNotFound), with a failure for that writer
 * when it couldn't be read. For a record read, partial and truncated speak of
 * that record only.
 *
 * We mint a space credential for this user (lib/spaces.js), ask the space's
 * authority which repos hold data in it, and read each writer's repo from its
 * own PDS: one listRecords per asked-for collection (`collection=`) for up to
 * three, else the repo once, filtered here. The call budget and the caps are
 * shared out equally between the writers, read in DID order, so a slow or a
 * heavy writer never crowds out the rest, and every writer cut short is named.
 * For an Open Social group's space we first read the group's roster from its
 * host (lib/groupHost.js) and leave out writers who aren't on it (the host
 * keeps people who left in the writer set). A roster that can't be read fails
 * the request: it is never read as "everyone".
 *
 * The whole request has READ_DEADLINE_MS (20 s) from its start, under the
 * function's 30 s: writers not read by then are named 'timeout' and what was
 * read comes back, partial.
 *
 * Why the backend and not the browser: the credential is bound to a key the
 * caller holds and signs every request with, and the delegation token behind
 * it is the user's. Both stay in the confidential client.
 *
 * Why not the Jetstream consumer / Supabase AppView: permissioned repos have
 * no firehose. Private data can only be assembled by pulling from each
 * writer's host, which is exactly what this does.
 *
 * Responses (all bodies JSON):
 *   200 { success: true, data: { space, records: [{ uri, did, collection, rkey, cid, value }],
 *         writers, partial, truncated, writersTruncated,
 *         failures: [{ did, code, collections }] } }
 *       partial: some writer couldn't be read, or a cap was hit (say so, don't
 *       present it as complete); truncated: a cap was hit (writers, records,
 *       pages or the call budget); writersTruncated: the authority listed more
 *       writers than are read (they can't be named). failures: one per writer
 *       whose records are missing or incomplete, `collections` the asked-for
 *       ones not read to the end, `code` one of lib/spaces.js#READ_FAILURE_CODES:
 *       unresolved, timeout, unreachable, refused, error, bad-response,
 *       too-large, truncated (read in part), budget (not read at all).
 *   200 { success: true, data: { space, refused } }   the space can't be read, for a
 *       reason (lib/spaces.js#REFUSAL_CODES): unsupported, scope, not-member,
 *       deleted, app-refused, version, deactivated, unknown-host
 *   400 { success: false, code: 'bad-request', error }
 *   401 { success: false, authenticated: false } | { code: 'OAUTH_SESSION_MISSING' }
 *       (the OAuth session is tried three times, as /oauth/proxy does, before
 *       it is called missing)
 *   404 { success: false, code: 'not_configured' }   spaces are off on this server
 *   429 { success: false, code: 'rate_limited' }      more than 120 reads a minute
 *   502 { success: false, code }  host-unreachable, host-unresolved, host-error,
 *       bad-response, roster-unavailable, pds-error: a host failed; try again
 *   503 { success: false, code: 'VALIDATION_TRANSIENT_ERROR' }   the session couldn't
 *       be checked or restored just now (lib/restore.js), or a token rotated
 *       under the read with too little time left to read again: try again
 *       (never a sign-out)
 * A code, never a remote host's message.
 */

const config = require('../../lib/config');
const {
  validateReadRequest,
  readSpace,
  createRateLimiter,
  OutboundError,
  READ_DEADLINE_MS,
  deadlineClock,
} = require('../../lib/spaces');
const { restoreWithRetry, restorerFor, transientBody } = require('../../lib/restore');

const READS_PER_MINUTE = 120;
const limiter = createRateLimiter({ max: READS_PER_MINUTE, windowMs: 60_000 });
// A read is run again after a token problem only with this long still to go:
// a second run can take as long as the first.
const MIN_SECOND_RUN_MS = 10_000;

// What the check script replaces: the waits between restore tries, and the
// read's time.
const deps = {
  sleep: (ms) => new Promise((r) => setTimeout(r, ms)),
  readDeadlineMs: READ_DEADLINE_MS,
  minSecondRunMs: MIN_SECOND_RUN_MS,
};

const TRANSIENT = Object.freeze(transientBody());

/** A restore that found no session (401, sign in again), or one that failed for now (503, try again). */
function sessionAnswer(res, restored) {
  if (restored.missing) {
    return res.status(401).json({
      success: false,
      error: 'OAuth session missing. Automatic re-authentication required.',
      code: 'OAUTH_SESSION_MISSING',
    });
  }
  return res.status(503).json(TRANSIENT);
}

const OUTBOUND_CODES = {
  'blocked-host': 'host-unresolved',
  unresolved: 'host-unresolved',
  timeout: 'host-unreachable',
  unreachable: 'host-unreachable',
  'too-large': 'bad-response',
  'bad-response': 'bad-response',
  'host-error': 'host-error',
  budget: 'host-unreachable',
};

/** A thrown read failure as { status, code } for the browser (pure). */
function failureOf(err) {
  if (err instanceof OutboundError) return { status: 502, code: OUTBOUND_CODES[err.code] || 'host-error' };
  if (err?.name === 'GroupHostError') {
    if (err.code === 'session') return { status: 401, code: 'OAUTH_SESSION_MISSING' };
    return { status: err.status && err.status >= 400 ? err.status : 502, code: err.code === 'roster-unavailable' ? 'roster-unavailable' : err.code };
  }
  if (err?.status === 401) return { status: 401, code: 'OAUTH_SESSION_MISSING' };
  if (Number.isInteger(err?.status)) return { status: 502, code: 'pds-error' };
  return { status: 500, code: 'internal' };
}

/** Is this a dead or rotated access token on the user's own PDS (worth one fresh restore)? */
const isTokenProblem = (err) =>
  (err?.name === 'GroupHostError' && err.code === 'session') ||
  (!(err instanceof OutboundError) &&
    err?.name !== 'GroupHostError' &&
    (err?.status === 401 || err?.error === 'InvalidToken' || err?.error === 'ExpiredToken' || /invalid token/i.test(err?.message || '')));

async function handler(req, res) {
  const deadline = Date.now() + deps.readDeadlineMs;
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.status(200).end();
    return;
  }
  res.setHeader('Access-Control-Allow-Origin', '*');

  if (req.method !== 'POST') {
    return res.status(405).json({ success: false, error: 'Method not allowed' });
  }

  const oauthClient = require('../../lib/oauth-client');
  const { frontendSessionStore } = require('../../lib/oauth-storage');
  const groupHost = require('../../lib/groupHost');

  try {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({ success: false, error: 'Missing authorization' });
    }
    const validation = await frontendSessionStore.validateWithDetails(authHeader.substring(7));
    if (!validation.userDid) {
      if (validation.error) {
        return res.status(503).json({ success: false, authenticated: false, code: 'VALIDATION_TRANSIENT_ERROR' });
      }
      return res.status(401).json({ success: false, authenticated: false });
    }
    const userDid = validation.userDid;

    if (!config.spacesEnabled) {
      return res.status(404).json({ success: false, code: 'not_configured', error: 'Spaces are off on this server' });
    }
    if (!limiter.take(userDid)) {
      return res.status(429).json({ success: false, code: 'rate_limited', error: 'Too many reads. Try again in a minute.' });
    }

    const request = validateReadRequest(req.body);
    if (!request.ok) return res.status(400).json({ success: false, code: 'bad-request', error: request.error });

    // A concurrent refresh can leave one restore with nothing for a moment:
    // tried three times, 800 ms and 1600 ms apart (lib/restore.js).
    const restore = restorerFor(oauthClient, userDid);
    const restored = await restoreWithRetry(restore, { deadline, sleep: deps.sleep, label: 'Spaces' });
    if (!restored.session) return sessionAnswer(res, restored);

    // The read's deadline covers the roster call as well as the read.
    const clock = deadlineClock(deadline);
    try {
      const run = async (s) => {
        const options = { collections: request.collections, dids: request.dids, record: request.record, deadline, signal: clock.signal };
        if (request.type === config.SPACE_TYPES.hostedGroup) {
          // The host decides who is in the group; ask before any token goes out.
          if (config.groupHosts.length === 0) return { space: request.space, refused: 'unknown-host' };
          const roster = await groupHost.rosterFor(s, userDid, request.authority, { signal: clock.signal });
          if (roster.refused) return { space: request.space, refused: roster.refused };
          options.allowWriter = (did) => roster.roster.has(did);
        } else {
          // An app-made group's owner holds its published members, whether or
          // not they have written anything else.
          options.alsoRead = [request.authority];
        }
        return readSpace(s, userDid, request.space, options);
      };

      let data;
      try {
        data = await run(restored.session);
      } catch (err) {
        // A token rotated under us (a concurrent refresh): read the winner's
        // and try once more, when there is time for a second run.
        if (!isTokenProblem(err)) throw err;
        if (clock.left() < deps.minSecondRunMs) return res.status(503).json(TRANSIENT);
        const again = await restoreWithRetry(restore, { fresh: true, deadline, sleep: deps.sleep, label: 'Spaces' });
        if (!again.session) return sessionAnswer(res, again);
        if (clock.left() < deps.minSecondRunMs) return res.status(503).json(TRANSIENT);
        data = await run(again.session);
      }
      return res.json({ success: true, data });
    } finally {
      clock.dispose();
    }
  } catch (error) {
    const { status, code } = failureOf(error);
    console.error(`❌ [Spaces] read failed (${status} ${code}): ${error?.name || 'Error'}`);
    return res.status(status).json({ success: false, code });
  }
}

module.exports = handler;
module.exports.failureOf = failureOf;
module.exports.READS_PER_MINUTE = READS_PER_MINUTE;
module.exports.MIN_SECOND_RUN_MS = MIN_SECOND_RUN_MS;
module.exports.deps = deps;
