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
 * `checkProxyCall` is pure and exported for backend/scripts/check-spaces.mjs;
 * this file's other requires are lazy so the check loads it without a session
 * store or an OAuth client.
 */

const { checkSpaceCall, isSpaceNsid } = require('../../lib/spaces');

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
  const { rawXrpc } = require('../../lib/spaces');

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

    // Restore the OAuth session with retry.
    // Multiple concurrent requests can cause refresh token rotation races:
    // all load the same stale token, one wins the refresh, the rest fail.
    // A retry after a delay lets us read the winner's fresh tokens from Supabase.
    const MAX_RESTORE_ATTEMPTS = 3;
    let oauthSession = null;
    for (let attempt = 0; attempt < MAX_RESTORE_ATTEMPTS; attempt++) {
      try {
        oauthSession = await oauthClient.restoreSession(userDid);
        if (oauthSession) break;
        if (attempt < MAX_RESTORE_ATTEMPTS - 1) {
          const delay = 800 * (attempt + 1);
          console.log(`🔄 [Proxy] restoreSession returned null (attempt ${attempt + 1}) — retrying in ${delay}ms...`);
          await new Promise(r => setTimeout(r, delay));
        }
      } catch (restoreError) {
        if (attempt < MAX_RESTORE_ATTEMPTS - 1) {
          const delay = 800 * (attempt + 1);
          console.warn(`⚠️ [Proxy] OAuth restore error (attempt ${attempt + 1}): ${restoreError.message} — retrying in ${delay}ms...`);
          await new Promise(r => setTimeout(r, delay));
        } else {
          console.warn(`⚠️ [Proxy] OAuth restore error (final attempt): ${restoreError.message}`);
        }
      }
    }

    if (!oauthSession) {
      console.warn(`⚠️ [Proxy] OAuth session missing for ${userDid} after ${MAX_RESTORE_ATTEMPTS} attempts`);
      return res.status(401).json({
        success: false,
        error: 'OAuth session missing. Automatic re-authentication required.',
        code: 'OAUTH_SESSION_MISSING'
      });
    }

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
        return rawXrpc(session, xrpcMethod, {
          method: req.method,
          params: queryParams,
          body: requestBody,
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
            console.warn(`⚠️ [Proxy] "Invalid token" for ${xrpcMethod} — likely token rotation race, re-restoring session...`);
            await new Promise(r => setTimeout(r, 1200));
            try {
              const freshSession = await oauthClient.restoreSession(userDid, { fresh: true });
              if (freshSession) {
                oauthSession = freshSession;
                console.log(`🔄 [Proxy] Got fresh session for retry`);
                continue;
              }
            } catch (retryRestoreError) {
              console.warn(`⚠️ [Proxy] Re-restore failed: ${retryRestoreError.message}`);
            }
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
      if (isReadRequest && usingCustomAppView && !xrpcError.reauth && isUpstreamFailure) {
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
