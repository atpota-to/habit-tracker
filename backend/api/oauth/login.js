/**
 * OAuth Login Endpoint
 * Initiates the OAuth flow for user authentication using @atproto/oauth-client-node.
 *
 * Accepts the frontend's redirect target (redirect_uri / redirect_url), validates
 * it against the allowed frontend, and keeps it in the OAuth app state (held
 * server side by the library, keyed by its own `state` nonce) with the handle
 * and whether the sign-in asks for spaces: `{ handle, redirect_uri, spaces:
 * 'on'|'off', fallback? }`. The callback reads it back, on success and on an
 * error alike.
 *
 * Spaces (ENABLE_SPACES) add `space:` grants to the scope. `spaces=off` only
 * narrows: it asks for the base scope. When the authorization server refuses
 * the space grants (invalid_scope), the sign-in falls back to the base scope,
 * once, on the server: here when PAR refuses it, in the callback when consent
 * does (which is where a space declaration that won't resolve shows up).
 * `fallback=scope` (sent with spaces=off by the callback's retry) marks the
 * session as one whose authorization server refused spaces, for
 * /oauth/session's `spacesRefused`.
 *
 * `loginPlan` and `isScopeRefusal` are pure and exported for
 * backend/scripts/check-spaces.mjs; the OAuth client is required lazily.
 */

const config = require('../../lib/config');

const PROMPTS = ['login', 'none', 'consent', 'select_account', 'create'];
const MAX_IDENTIFIER = 512;

/**
 * Pure: what this login asks for, from its query. `{ handle, state, prompt? }`
 * or `{ status, error }`.
 */
function loginPlan(query, { spacesEnabled, frontendUrl, isAllowedFrontend, now = Date.now() }) {
  const q = query || {};
  const handle = typeof q.handle === 'string' ? q.handle.trim() : '';
  if (!handle || handle.length > MAX_IDENTIFIER) {
    return { status: 400, error: 'Handle is required for OAuth flow' };
  }
  // Support both redirect_uri and redirect_url for flexibility
  const redirect = q.redirect_uri ?? q.redirect_url;
  if (redirect !== undefined && (typeof redirect !== 'string' || !isAllowedFrontend(redirect))) {
    return { status: 400, error: 'Invalid redirect_uri. Must be an allowed frontend URL.' };
  }
  const spaces = spacesEnabled && q.spaces !== 'off' ? 'on' : 'off';
  const fallback = spacesEnabled && spaces === 'off' && q.fallback === 'scope';
  return {
    handle,
    prompt: PROMPTS.includes(q.prompt) ? q.prompt : undefined,
    state: {
      handle,
      redirect_uri: redirect || frontendUrl,
      spaces,
      ...(fallback ? { fallback: true } : {}),
      timestamp: now,
    },
  };
}

/** Did the authorization server refuse the scope asked for? (pure) */
function isScopeRefusal(err) {
  return err?.oauthError === 'invalid_scope' || err?.cause?.error === 'invalid_scope';
}

/** The frontend address with the error as query params (never joined as text). */
function withError(base, code, description) {
  const url = new URL(base);
  url.searchParams.set('error', code);
  if (description) url.searchParams.set('error_description', String(description).slice(0, 300));
  return url.toString();
}

async function handler(req, res) {
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'GET, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
    res.status(200).end();
    return;
  }

  // Set CORS headers
  res.setHeader('Access-Control-Allow-Origin', '*');

  const plan = loginPlan(req.query, {
    spacesEnabled: config.spacesEnabled,
    frontendUrl: config.frontendUrl,
    isAllowedFrontend: (u) => config.isAllowedFrontend(u),
  });
  if (plan.error) {
    if (plan.status === 400 && /redirect_uri/.test(plan.error)) {
      console.warn(`⚠️ [Login] Rejected redirect to non-allowed frontend`);
    }
    return res.status(plan.status).json({ success: false, error: plan.error });
  }

  const wantsJson = !!req.headers.accept?.includes('application/json');

  try {
    const oauthClient = require('../../lib/oauth-client');
    console.log(`🔐 [Login] Attempting OAuth login for handle: ${plan.handle} (spaces ${plan.state.spaces})`);

    const scopeFor = (spaces) =>
      config.buildOAuthScope({
        spacesEnabled: config.spacesEnabled,
        mode: config.spaceScopesMode,
        groupHosts: config.groupHosts,
        spaces,
      });
    const start = (state) =>
      oauthClient.generateLoginUrl(plan.handle, {
        scope: scopeFor(state.spaces),
        state: JSON.stringify(state),
        ...(plan.prompt ? { prompt: plan.prompt } : {}),
      });

    let state = plan.state;
    let authUrl;
    try {
      authUrl = await start(state);
    } catch (err) {
      // PAR refused the space grants: ask once more for the base scope.
      if (state.spaces !== 'on' || !isScopeRefusal(err)) throw err;
      console.warn('⚠️ [Login] The authorization server refused the space scope; signing in without spaces');
      state = { ...state, spaces: 'off', fallback: true };
      authUrl = await start(state);
    }

    // Validate the auth URL before redirecting
    if (!authUrl || typeof authUrl !== 'string') {
      throw new Error(`Invalid auth URL generated: type=${typeof authUrl}`);
    }

    // Return or redirect to auth URL
    if (wantsJson) {
      res.json({
        success: true,
        authUrl,
        handle: plan.handle,
        message: 'Visit the authUrl to complete authentication'
      });
    } else {
      // Redirect to OAuth provider
      res.redirect(authUrl);
    }

  } catch (error) {
    console.error('❌ [Login] OAuth login error:', error);
    // A browser that navigated here goes back to the page it came from, with
    // the reason as a code; a script asking for JSON gets JSON.
    if (!wantsJson) {
      return res.redirect(withError(plan.state.redirect_uri, 'server_error', error.message));
    }
    res.status(500).json({
      success: false,
      error: error.message
    });
  }
}

module.exports = handler;
module.exports.loginPlan = loginPlan;
module.exports.isScopeRefusal = isScopeRefusal;
