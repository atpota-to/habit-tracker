/**
 * OAuth Proxy Endpoint
 * Forwards authenticated XRPC requests to the user's PDS.
 *
 * This is the core of the BFF (Backend For Frontend) pattern.
 * The frontend sends requests here with a frontend session token (Bearer) and
 * the target XRPC method in the `X-XRPC-Method` header; we restore the user's
 * OAuth session and execute the call against their PDS, optionally routed to a
 * specific AppView via the `X-Atproto-Proxy` header.
 */

const oauthClient = require('../../lib/oauth-client');
const { frontendSessionStore } = require('../../lib/oauth-storage');
const { Agent } = require('@atproto/api');
const { isSpaceNsid, rawXrpc } = require('../../lib/spaces');
const { sayingNoRecord } = require('../../lib/record-not-found');
const { namingUnclear } = require('../../lib/unclear-answer');
const { hostErrorCode, rateLimitOf, retryAfterOf } = require('../../lib/host-answer');
const scopes = require('../../lib/scopes');

// A write the session's grant doesn't cover, in one shape the frontend can act
// on: `base` true means one of the app's own collections (the session predates
// a scope change: sign in again); false means an outside collection (ask for
// it with POST /oauth/step-up).
function scopeMissing(res, collection, actions, more = {}) {
  return res.status(403).json({
    success: false,
    error: `This sign-in can't write ${collection} records yet.`,
    code: 'SCOPE_MISSING',
    collection,
    actions,
    base: scopes.isAppCollection(collection),
    ...more,
  });
}

// The PDS's own refusal ("Missing required scope \"repo:x?action=create\"").
function missingScopeFromError(error) {
  const m = /Missing required scope "([^"]+)"/.exec(error?.message || '');
  if (!m) return null;
  const token = scopes.parseToken(m[1]);
  if (!token || token.resource !== 'repo') return { collection: null, actions: [] };
  return {
    collection: token.positional || (token.params.collection || [])[0] || null,
    actions: token.params.action || [],
  };
}

module.exports = async (req, res) => {
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PUT, DELETE, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization, X-XRPC-Method, X-PDS-URL, X-Atproto-Proxy');
    res.status(200).end();
    return;
  }

  // Set CORS headers for actual request
  res.setHeader('Access-Control-Allow-Origin', '*');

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
    const validation = await frontendSessionStore.validateWithDetails(sessionToken, { cached: true });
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

    // Get the XRPC method from header or query
    const xrpcMethod = req.headers['x-xrpc-method'] || req.query.method;

    if (!xrpcMethod) {
      return res.status(400).json({
        success: false,
        error: 'Missing X-XRPC-Method header or method query parameter'
      });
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

    // A repo write the session's grant can't cover would only bounce off the
    // PDS (and the offline queue would keep retrying it). Say so up front.
    if (req.method === 'POST' && req.body) {
      const writes = scopes.repoWritesOf(xrpcMethod, req.body);
      if (writes.length) {
        const granted = await oauthClient.grantedScope(userDid, oauthSession);
        const missing = granted ? scopes.firstMissingWrite(granted, writes) : null;
        if (missing) return scopeMissing(res, missing.collection, missing.actions);
      }
    }

    // Build query parameters from the request.
    // URL query params arrive as strings — coerce known types for the ATProto SDK.
    const queryParams = { ...req.query };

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

    let requestBody = null;
    if (req.method === 'POST' && req.body) {
      requestBody = req.body;
    }

    const customProxyHeader = req.headers['x-atproto-proxy'];

    // Bluesky's official AppView proxy DID — the fallback target when a user's
    // chosen AppView (custom) is down or erroring on a read.
    const BLUESKY_APPVIEW_PROXY = 'did:web:api.bsky.app#bsky_appview';
    const isReadRequest = req.method !== 'POST';
    const usingCustomAppView = !!customProxyHeader && customProxyHeader !== BLUESKY_APPVIEW_PROXY;

    // Helper: create an Agent (optionally pointed at a specific AppView via the
    // atproto-proxy header) and make the XRPC call. The proxy header is a
    // parameter so we can retry against a different AppView on failure.
    async function executeXrpcCall(session, proxyHeader) {
      // atproto Spaces (com.atproto.space.* / com.atproto.simplespace.*) post-date
      // the @atproto/api release this backend pins, so the Agent has no generated
      // method to walk to and the loop below would throw "Unknown XRPC method".
      // Rather than move the whole production auth path onto an alpha SDK
      // snapshot, these NSIDs go straight out through the OAuth session's fetch
      // handler, which already applies the DPoP-bound access token and resolves
      // the user's PDS. Space methods are never AppView-proxied, so the proxy
      // header is irrelevant here.
      if (isSpaceNsid(xrpcMethod)) {
        return rawXrpc(session, xrpcMethod, {
          method: req.method,
          params: queryParams,
          body: requestBody,
        });
      }

      const answering = xrpcMethod === 'com.atproto.repo.getRecord' ? sayingNoRecord : req.method === 'POST' ? namingUnclear : (s) => s;
      const agent = new Agent(answering(session));
      let targetAgent = agent;

      if (proxyHeader) {
        const [proxyDid, serviceType] = proxyHeader.includes('#')
          ? [proxyHeader.split('#')[0], proxyHeader.split('#')[1]]
          : [proxyHeader, 'bsky_fg'];
        targetAgent = agent.withProxy(serviceType, proxyDid);
      }

      const methodParts = xrpcMethod.split('.');
      let parent = null;
      let current = targetAgent;
      for (const part of methodParts) {
        if (current && current[part] !== undefined) {
          parent = current;
          current = current[part];
        } else {
          throw new Error(`Unknown XRPC method: ${xrpcMethod}`);
        }
      }

      if (typeof current !== 'function') {
        throw new Error(`${xrpcMethod} is not a callable method`);
      }

      const boundMethod = current.bind(parent);
      if (req.method === 'POST' && requestBody) {
        return boundMethod(requestBody);
      } else if (Object.keys(queryParams).length > 0) {
        return boundMethod(queryParams);
      }
      return boundMethod();
    }

    // Run the call against a given AppView proxy, with one retry on "Invalid
    // token". The first failure could be a token rotation race (a concurrent
    // request just refreshed, invalidating our copy); re-restore reads the
    // winner's fresh tokens from Supabase. If the retry ALSO fails on the token,
    // the session is genuinely dead (refresh token permanently revoked) — throw
    // a tagged error so the caller maps it to a 401 re-auth and never falls back.
    async function callWithTokenRetry(proxyHeader) {
      const MAX_XRPC_ATTEMPTS = 2;
      for (let xrpcAttempt = 0; xrpcAttempt < MAX_XRPC_ATTEMPTS; xrpcAttempt++) {
        try {
          return await executeXrpcCall(oauthSession, proxyHeader);
        } catch (xrpcError) {
          // `invalid_token` is what a host calls every way a token can be
          // wrong, "Invalid DPoP key binding" among them: a copy of this
          // server that still holds the sign-in before the last one.
          const isInvalidToken = xrpcError.message === 'Invalid token' ||
            xrpcError.message?.includes('Invalid token') ||
            xrpcError.error === 'InvalidToken' ||
            xrpcError.error === 'invalid_token';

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

    // What the host lets this account write, on every repo or space write,
    // beside `data` or `error`: a job of many writes (deleting an account)
    // paces itself by it. Absent when the host sends no RateLimit-* headers.
    const isWrite = !isReadRequest && (isSpaceNsid(xrpcMethod) || xrpcMethod.startsWith('com.atproto.repo.'));
    function limitOf(headers) {
      const limit = isWrite ? rateLimitOf(headers) : null;
      return limit ? { limit } : {};
    }

    // Send an XRPC failure to the frontend in the established response shape.
    function sendXrpcError(xrpcError) {
      const scopeGap = missingScopeFromError(xrpcError);
      if (scopeGap) {
        // Our cached grant was stale; read it afresh next time.
        oauthClient.forgetGrant(userDid);
        if (scopeGap.collection) return scopeMissing(res, scopeGap.collection, scopeGap.actions, limitOf(xrpcError.headers));
        return res.status(403).json({ success: false, error: xrpcError.message, code: 'SCOPE_MISSING', ...limitOf(xrpcError.headers) });
      }
      if (xrpcError.reauth) {
        return res.status(401).json({
          success: false,
          error: xrpcError.message,
          code: 'OAUTH_SESSION_MISSING'
        });
      }
      // The library's own statuses for a host that didn't answer, or not in
      // the method's shape, are 1 and 2: no HTTP answer can carry those.
      const errorStatus = xrpcError.status || xrpcError.statusCode;
      return res.status(errorStatus >= 400 ? errorStatus : 500).json({
        success: false,
        error: xrpcError.message,
        code: hostErrorCode(xrpcError.error),
        ...limitOf(xrpcError.headers),
        ...(errorStatus === 429 ? { retryAfter: retryAfterOf(xrpcError.headers) } : {})
      });
    }

    try {
      const { data, headers } = await callWithTokenRetry(customProxyHeader);
      return res.json({ success: true, data, ...limitOf(headers) });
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
          const { data } = await callWithTokenRetry(BLUESKY_APPVIEW_PROXY);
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
};
