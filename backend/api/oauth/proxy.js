/**
 * OAuth Proxy Endpoint
 * Forwards authenticated XRPC requests to the user's PDS.
 *
 * This is the core of the BFF (Backend For Frontend) pattern.
 * The frontend sends requests here with a frontend session token (Bearer) and
 * the target XRPC method in the `X-XRPC-Method` header; we restore the user's
 * OAuth session and execute the call against their PDS, optionally routed to a
 * specific AppView via the `X-Atproto-Proxy` header (Bluesky methods only).
 *
 * Only the methods the app makes are forwarded (`checkProxyCall`): the repo
 * methods and Bluesky's getProfile through generated Agent methods named in a
 * table (never a walk of the Agent's properties by the header's segments), and
 * the space methods raw through the session's fetch handler, each checked
 * against the app's three space types (lib/spaces.js#checkSpaceCall). Never
 * forwarded: anything that mints a token for another service
 * (com.atproto.server.getServiceAuth, com.atproto.space.getDelegationToken,
 * getSpaceCredential), the migration and notify methods, and every other NSID.
 *
 * The OAuth session is restored through lib/restore.js (three tries): 401
 * OAUTH_SESSION_MISSING when there is none, 503 VALIDATION_TRANSIENT_ERROR
 * when it couldn't be read just now (never a sign-out). Both restores (the
 * first, and the fresh one after an "Invalid token") have ANSWER_BY_MS as
 * their deadline: a wait between tries that wouldn't leave time to answer
 * isn't started, and that answers the 503. So is the fresh one itself: the
 * 1.2 s wait before it starts only with RESTORE_MIN_LEFT_MS still to go after
 * it, else the "Invalid token" answers the 503.
 *
 * A space call to the user's PDS has 20 s (lib/spaces.js#rawXrpc), and
 * com.atproto.space.clearRecords 55 s (`spaceCallTimeoutMs`): this function
 * has 60 s (vercel.json), and every space call is given up on by ANSWER_BY_MS
 * after the request came in, so an answer goes out before the platform stops
 * it. A space call left less than MIN_CALL_MS (a slow restore ran long) isn't
 * made: that answers 503 VALIDATION_TRANSIENT_ERROR, to try again. A restore
 * try itself, and an Agent call (the repo methods, getProfile), has no
 * timeout of its own here.
 *
 * `checkProxyCall` and `spaceCallTimeoutMs` are pure and exported for
 * backend/scripts/check-spaces.mjs; this file's other requires are lazy so the
 * check loads it without a session store or an OAuth client.
 */

const { checkSpaceCall, isSpaceNsid, rawXrpc, RAW_XRPC_TIMEOUT_MS } = require('../../lib/spaces');
const { restoreWithRetry, restorerFor, transientBody, TRANSIENT_MESSAGE, RESTORE_MIN_LEFT_MS } = require('../../lib/restore');

// How long a space call may wait on the user's PDS: rawXrpc's 20 s, except
// com.atproto.space.clearRecords (Delete what I wrote: every record of yours
// in a space in one call, which can run long on a big repo and which the
// browser waits up to 120 s for, oauth-client-backend.js
// CLEAR_RECORDS_TIMEOUT_MS).
const SPACE_CALL_TIMEOUT_MS = Object.freeze({ 'com.atproto.space.clearRecords': 55_000 });
// Every space call is given up on this long after the request came in, under
// the function's 60 s (vercel.json), so the answer still goes out; the
// restores take it as their deadline.
const ANSWER_BY_MS = 58_000;
// A space call is made only with at least this long to go before ANSWER_BY_MS.
const MIN_CALL_MS = 1_000;
// The wait before the fresh restore after an "Invalid token" (a rotation race:
// the winner's tokens land in the store meanwhile).
const TOKEN_RETRY_WAIT_MS = 1_200;

/** Pure: the timeout for a space call to the user's PDS, with `leftMs` to go before ANSWER_BY_MS. */
function spaceCallTimeoutMs(nsid, leftMs = Infinity) {
  const own = Object.prototype.hasOwnProperty.call(SPACE_CALL_TIMEOUT_MS, nsid) ? SPACE_CALL_TIMEOUT_MS[nsid] : RAW_XRPC_TIMEOUT_MS;
  return Math.max(MIN_CALL_MS, Math.min(own, leftMs));
}

// What the check script replaces: the space call, the waits, the clock.
const deps = {
  rawXrpc,
  sleep: (ms) => new Promise((r) => setTimeout(r, ms)),
  now: () => Date.now(),
};

// The non-space methods the app calls, and how. Each is a generated method of
// @atproto/api's Agent, called by name.
const AGENT_METHODS = Object.freeze({
  'com.atproto.repo.createRecord': { http: 'POST', call: (agent, params, body) => agent.com.atproto.repo.createRecord(body) },
  'com.atproto.repo.putRecord': { http: 'POST', call: (agent, params, body) => agent.com.atproto.repo.putRecord(body) },
  'com.atproto.repo.deleteRecord': { http: 'POST', call: (agent, params, body) => agent.com.atproto.repo.deleteRecord(body) },
  'com.atproto.repo.getRecord': { http: 'GET', call: (agent, params) => agent.com.atproto.repo.getRecord(params) },
  'com.atproto.repo.listRecords': { http: 'GET', call: (agent, params) => agent.com.atproto.repo.listRecords(params) },
  'com.atproto.repo.describeRepo': { http: 'GET', call: (agent, params) => agent.com.atproto.repo.describeRepo(params) },
  'app.bsky.actor.getProfile': { http: 'GET', appView: true, call: (agent, params) => agent.app.bsky.actor.getProfile(params) },
});

const NSID_RE = /^[a-zA-Z][a-zA-Z0-9-]*(\.[a-zA-Z0-9][a-zA-Z0-9-]*)+$/;
// did:<method>:<id>#<service>, the shape of an atproto-proxy target.
const PROXY_TARGET_RE = /^did:[a-z]+:[a-zA-Z0-9._:%-]+#[a-zA-Z0-9_-]+$/;

/**
 * Pure: may this call go through? `{ ok: true, kind: 'agent'|'space', rule? }`
 * or `{ ok: false, status, code, error }` with a fixed message.
 */
function checkProxyCall({ nsid, httpMethod, query, body, userDid, spacesEnabled }) {
  const deny = (status, code, error) => ({ ok: false, status, code, error });
  if (typeof nsid !== 'string' || nsid.length > 317 || !NSID_RE.test(nsid)) {
    return deny(400, 'InvalidRequest', 'X-XRPC-Method must be an NSID');
  }
  if (httpMethod !== 'GET' && httpMethod !== 'POST') return deny(405, 'MethodNotAllowed', 'GET or POST only');
  if (isSpaceNsid(nsid)) {
    // Spaces off on this server: answered like a PDS without them, so a queued
    // private write is held rather than dropped.
    if (!spacesEnabled) return deny(501, 'MethodNotImplemented', 'Spaces are off on this server');
    const verdict = checkSpaceCall(nsid, { httpMethod, args: httpMethod === 'GET' ? query : body, userDid });
    return verdict.ok ? { ok: true, kind: 'space' } : verdict;
  }
  const rule = Object.prototype.hasOwnProperty.call(AGENT_METHODS, nsid) ? AGENT_METHODS[nsid] : null;
  if (!rule) return deny(400, 'MethodNotSupported', `${nsid} is not offered through this proxy`);
  if (httpMethod !== rule.http) return deny(405, 'MethodNotAllowed', `${nsid} is a ${rule.http}`);
  if (rule.http === 'POST' && (!body || typeof body !== 'object' || Array.isArray(body))) {
    return deny(400, 'InvalidRequest', 'A JSON body is required');
  }
  return { ok: true, kind: 'agent', rule };
}

/** The X-Atproto-Proxy header as [did, serviceId], or null when absent or malformed (pure). */
function proxyTargetOf(header) {
  if (typeof header !== 'string' || header.length > 512 || !PROXY_TARGET_RE.test(header)) return null;
  const i = header.indexOf('#');
  return [header.slice(0, i), header.slice(i + 1)];
}

async function handler(req, res) {
  const answerBy = deps.now() + ANSWER_BY_MS;
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization, X-XRPC-Method, X-Atproto-Proxy');
    res.status(200).end();
    return;
  }

  // Set CORS headers for actual request
  res.setHeader('Access-Control-Allow-Origin', '*');

  const oauthClient = require('../../lib/oauth-client');
  const { frontendSessionStore } = require('../../lib/oauth-storage');
  const config = require('../../lib/config');

  try {
    // Get session token from Authorization header
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({
        success: false,
        error: 'Missing or invalid authorization header'
      });
    }

    const sessionToken = authHeader.substring(7);

    // Validate frontend session with detailed result
    const validation = await frontendSessionStore.validateWithDetails(sessionToken);
    if (!validation.userDid) {
      if (validation.error) {
        console.warn(`⚠️ [Proxy] Transient validation failure: ${validation.error}`);
        return res.status(503).json({
          success: false,
          error: 'Session validation temporarily unavailable, please retry',
          code: 'VALIDATION_TRANSIENT_ERROR'
        });
      }
      return res.status(401).json({
        success: false,
        error: 'Invalid or expired session',
        code: 'FRONTEND_SESSION_INVALID'
      });
    }

    const userDid = validation.userDid;

    // The XRPC method: the header (the query's `method` is the older form, and
    // is never passed on as a parameter).
    const headerMethod = req.headers['x-xrpc-method'];
    const xrpcMethod = typeof headerMethod === 'string' && headerMethod ? headerMethod : req.query?.method;
    const rawQuery = { ...(req.query || {}) };
    if (!(typeof headerMethod === 'string' && headerMethod)) delete rawQuery.method;

    if (!xrpcMethod) {
      return res.status(400).json({
        success: false,
        error: 'Missing X-XRPC-Method header or method query parameter'
      });
    }

    const requestBody = req.method === 'POST' ? req.body : null;
    const verdict = checkProxyCall({
      nsid: xrpcMethod,
      httpMethod: req.method,
      query: rawQuery,
      body: requestBody,
      userDid,
      spacesEnabled: config.spacesEnabled,
    });
    if (!verdict.ok) {
      return res.status(verdict.status).json({ success: false, error: verdict.error, code: verdict.code });
    }

    // Restore the OAuth session with retry (lib/restore.js): a refresh-token
    // rotation race or a session store blip is not a dead grant, and a
    // restore that couldn't be read is not a missing one.
    const restore = restorerFor(oauthClient, userDid);
    const restored = await restoreWithRetry(restore, { label: 'Proxy', sleep: deps.sleep, deadline: answerBy, now: deps.now });
    if (restored.transient) {
      console.warn(`⚠️ [Proxy] OAuth session for ${userDid} couldn't be restored just now`);
      return res.status(503).json(transientBody());
    }
    if (!restored.session) {
      console.warn(`⚠️ [Proxy] OAuth session missing for ${userDid} after every attempt`);
      return res.status(401).json({
        success: false,
        error: 'OAuth session missing. Automatic re-authentication required.',
        code: 'OAUTH_SESSION_MISSING'
      });
    }
    let oauthSession = restored.session;

    // Build query parameters from the request.
    // URL query params arrive as strings — coerce known types for the ATProto SDK.
    const queryParams = { ...rawQuery };

    const booleanParams = ['reverse', 'validate', 'includeTakedowns', 'includeItemCount', 'includePins', 'excludeValues'];
    for (const param of booleanParams) {
      if (queryParams[param] !== undefined) {
        queryParams[param] = queryParams[param] === 'true';
      }
    }

    const numericParams = ['limit', 'depth', 'parentHeight'];
    for (const param of numericParams) {
      if (queryParams[param] !== undefined) {
        queryParams[param] = Number(queryParams[param]);
      }
    }

    const arrayParams = ['feeds', 'uris', 'actors', 'dids', 'handles', 'members', 'labelers'];
    for (const param of arrayParams) {
      if (queryParams[param] && typeof queryParams[param] === 'string') {
        queryParams[param] = queryParams[param].split(',').map(s => s.trim()).filter(Boolean);
      }
    }

    // The AppView proxy header counts only for an AppView method, and only in
    // the did#service shape.
    const customProxyHeader = verdict.kind === 'agent' && verdict.rule.appView
      ? req.headers['x-atproto-proxy']
      : undefined;
    const proxyTarget = proxyTargetOf(customProxyHeader);

    // Bluesky's official AppView proxy DID — the fallback target when a user's
    // chosen AppView (custom) is down or erroring on a read.
    const BLUESKY_APPVIEW_PROXY = 'did:web:api.bsky.app#bsky_appview';
    const isReadRequest = req.method !== 'POST';
    const usingCustomAppView = !!proxyTarget && customProxyHeader !== BLUESKY_APPVIEW_PROXY;

    // Make the XRPC call, through a given AppView when one is named.
    async function executeXrpcCall(session, target) {
      // atproto Spaces post-date the @atproto/api release this backend pins,
      // so these go straight out through the OAuth session's fetch handler,
      // which applies the DPoP-bound access token and resolves the user's PDS.
      // Space methods are never AppView-proxied.
      if (verdict.kind === 'space') {
        const leftMs = answerBy - deps.now();
        // Too little time left to make the call and answer: try again later.
        if (leftMs < MIN_CALL_MS) throw Object.assign(new Error(TRANSIENT_MESSAGE), { transient: true });
        return deps.rawXrpc(session, xrpcMethod, {
          method: req.method,
          params: queryParams,
          body: requestBody,
          timeoutMs: spaceCallTimeoutMs(xrpcMethod, leftMs),
        });
      }

      const { Agent } = require('@atproto/api');
      const agent = new Agent(session);
      const targetAgent = target ? agent.withProxy(target[1], target[0]) : agent;
      return verdict.rule.call(targetAgent, queryParams, requestBody);
    }

    // Run the call against a given AppView proxy, with one retry on "Invalid
    // token". The first failure could be a token rotation race (a concurrent
    // request just refreshed, invalidating our copy); re-restore reads the
    // winner's fresh tokens from Supabase. If the retry ALSO fails on the token,
    // the session is genuinely dead (refresh token permanently revoked) — throw
    // a tagged error so the caller maps it to a 401 re-auth and never falls back.
    async function callWithTokenRetry(target) {
      const MAX_XRPC_ATTEMPTS = 2;
      for (let xrpcAttempt = 0; xrpcAttempt < MAX_XRPC_ATTEMPTS; xrpcAttempt++) {
        try {
          const result = await executeXrpcCall(oauthSession, target);
          return result.data;
        } catch (xrpcError) {
          const isInvalidToken = xrpcError.message === 'Invalid token' ||
            xrpcError.message?.includes('Invalid token') ||
            xrpcError.error === 'InvalidToken';

          if (isInvalidToken && xrpcAttempt < MAX_XRPC_ATTEMPTS - 1) {
            // The wait and a fresh restore try must fit before ANSWER_BY_MS,
            // as restoreWithRetry asks of its own waits: too late, try again.
            if (answerBy - deps.now() < TOKEN_RETRY_WAIT_MS + RESTORE_MIN_LEFT_MS) {
              throw Object.assign(new Error(TRANSIENT_MESSAGE), { transient: true });
            }
            console.warn(`⚠️ [Proxy] "Invalid token" for ${xrpcMethod} — likely token rotation race, re-restoring session...`);
            await deps.sleep(TOKEN_RETRY_WAIT_MS);
            const again = await restoreWithRetry(restore, { fresh: true, label: 'Proxy', sleep: deps.sleep, deadline: answerBy, now: deps.now });
            if (again.session) {
              oauthSession = again.session;
              console.log(`🔄 [Proxy] Got fresh session for retry`);
              continue;
            }
            // Couldn't be read just now: try again later, not a dead grant.
            if (again.transient) throw Object.assign(new Error(TRANSIENT_MESSAGE), { transient: true });
          }

          // "Invalid token" after retry means the refresh token in Supabase is
          // permanently dead (PDS revoked the grant, likely after detecting a
          // replayed refresh token from a previous race). The frontend needs to
          // re-authenticate to get fresh tokens.
          if (isInvalidToken) {
            console.warn(`⚠️ [Proxy] OAuth session dead for ${userDid} — needs re-authentication`);
            oauthClient.evictSession(userDid);
            const deadTokenError = new Error('OAuth session expired. Automatic re-authentication required.');
            deadTokenError.reauth = true;
            throw deadTokenError;
          }

          throw xrpcError;
        }
      }
    }

    // Send an XRPC failure to the frontend in the established response shape.
    function sendXrpcError(xrpcError) {
      if (xrpcError.transient) return res.status(503).json(transientBody());
      if (xrpcError.reauth) {
        return res.status(401).json({
          success: false,
          error: xrpcError.message,
          code: 'OAUTH_SESSION_MISSING'
        });
      }
      const errorStatus = xrpcError.status || xrpcError.statusCode;
      return res.status(errorStatus || 500).json({
        success: false,
        error: xrpcError.message,
        code: xrpcError.error
      });
    }

    try {
      const data = await callWithTokenRetry(proxyTarget);
      return res.json({ success: true, data });
    } catch (xrpcError) {
      // AppView fallback: a READ whose chosen (non-Bluesky) AppView is down or
      // erroring — a network failure or a 5xx — retries once against Bluesky's
      // official AppView. Excluded: writes (avoid double-effect), dead-token
      // re-auth, and clean 4xx (a real not-found/bad-request just repeats on
      // Bluesky). The retry reuses the same PDS session, only swapping which
      // AppView the PDS forwards to.
      const status = xrpcError.status || xrpcError.statusCode;
      const isUpstreamFailure = !status || status >= 500;
      if (isReadRequest && usingCustomAppView && !xrpcError.reauth && !xrpcError.transient && isUpstreamFailure) {
        console.warn(`⚠️ [Proxy] AppView failed for ${xrpcMethod} (${status || 'network error'}); falling back to Bluesky AppView`);
        try {
          const data = await callWithTokenRetry(proxyTargetOf(BLUESKY_APPVIEW_PROXY));
          return res.json({ success: true, data });
        } catch (fallbackError) {
          console.error(`❌ [Proxy] Bluesky AppView fallback also failed for ${xrpcMethod}:`, fallbackError.message);
          return sendXrpcError(fallbackError);
        }
      }

      console.error(`❌ [Proxy] XRPC error for ${xrpcMethod}:`, xrpcError.message);
      return sendXrpcError(xrpcError);
    }

  } catch (error) {
    console.error('❌ [Proxy] Error:', error);
    res.status(500).json({
      success: false,
      error: error.message
    });
  }
}

module.exports = handler;
module.exports.checkProxyCall = checkProxyCall;
module.exports.proxyTargetOf = proxyTargetOf;
module.exports.AGENT_METHODS = AGENT_METHODS;
module.exports.spaceCallTimeoutMs = spaceCallTimeoutMs;
module.exports.SPACE_CALL_TIMEOUT_MS = SPACE_CALL_TIMEOUT_MS;
module.exports.ANSWER_BY_MS = ANSWER_BY_MS;
module.exports.MIN_CALL_MS = MIN_CALL_MS;
module.exports.TOKEN_RETRY_WAIT_MS = TOKEN_RETRY_WAIT_MS;
module.exports.deps = deps;
