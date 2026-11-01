/**
 * OAuth Session Endpoint
 * Returns current session info to the frontend.
 *
 * Used by the frontend to check whether a session is valid and to get user info,
 * and what this session can do (`capabilities`, from `buildCapabilities`):
 *
 *   spaces          the GRANTED scope holds a space: grant (and ENABLE_SPACES is on)
 *   spaceTypes      { personal, group, hostedGroup }: what the grant covers for each
 *                   type (lib/spaces.js#spaceCoverage; a space:* grant covers all)
 *   spacesEnv       ENABLE_SPACES
 *   spacesRefused   the sign-in fell back to the base scope because the account's
 *                   authorization server refused the space grants
 *   groups          Open Social groups can work: hostedGroup is covered and
 *                   GROUP_HOSTS names a host
 *   spacesWildcard  the grant is the wide space:* form (the Private spaces
 *                   setting says what that lets the app do)
 *   groupHosts      the configured group hosts' names, for the words that name them
 *   scopeUnknown    present (true) only when the granted scope couldn't be read
 *                   (no OAuth session restored, or its token set unreadable):
 *                   then spaces, each spaceTypes entry, groups and
 *                   spacesWildcard are null, not false, since a failed read is
 *                   not "no space grant", and spacesRefused isn't looked up
 *
 * The OAuth session is restored through lib/restore.js (three tries). None
 * after every try answers 200 with `oauthSessionMissing: true` (the frontend
 * asks to sign in again); one that couldn't be read just now answers 503
 * VALIDATION_TRANSIENT_ERROR, as a session store that couldn't be asked does
 * (the frontend keeps the saved session and asks again).
 *
 * `buildCapabilities` is pure and exported for backend/scripts/check-spaces.mjs;
 * the other requires are lazy.
 */

const config = require('../../lib/config');
const { spaceCoverage, spacesRefusedKey } = require('../../lib/spaces');

/**
 * Pure: the session's capabilities from the deployment and the granted scope.
 * `scopeKnown: false` (the scope couldn't be read) answers unknown for
 * everything the scope decides; with ENABLE_SPACES off the scope decides
 * nothing, so that answer stays a known no.
 */
function buildCapabilities({ spacesEnabled, grantedScope, userDid, groupHosts = [], spacesRefused = false, scopeKnown = true }) {
  const hostNames = groupHosts.map((origin) => {
    try {
      return new URL(origin).hostname;
    } catch {
      return null;
    }
  }).filter(Boolean);
  if (spacesEnabled && !scopeKnown) {
    return {
      spaces: null,
      spaceTypes: { personal: null, group: null, hostedGroup: null },
      spacesEnv: true,
      spacesRefused: false,
      groups: null,
      spacesWildcard: null,
      groupHosts: hostNames,
      scopeUnknown: true,
    };
  }
  const coverage = spacesEnabled
    ? spaceCoverage(grantedScope, userDid)
    : { any: false, wildcard: false, personal: false, group: false, hostedGroup: false };
  return {
    spaces: coverage.any,
    spaceTypes: { personal: coverage.personal, group: coverage.group, hostedGroup: coverage.hostedGroup },
    spacesEnv: !!spacesEnabled,
    spacesRefused: !!spacesEnabled && !coverage.any && !!spacesRefused,
    groups: coverage.hostedGroup && groupHosts.length > 0,
    spacesWildcard: coverage.wildcard,
    groupHosts: hostNames,
  };
}

async function handler(req, res) {
  const oauthClient = require('../../lib/oauth-client');
  const { frontendSessionStore, stateStore } = require('../../lib/oauth-storage');
  const { restoreWithRetry, restorerFor, transientBody } = require('../../lib/restore');
  const { Agent } = require('@atproto/api');

  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'GET, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.status(200).end();
    return;
  }

  // Set CORS headers
  res.setHeader('Access-Control-Allow-Origin', '*');

  if (req.method !== 'GET') {
    return res.status(405).json({
      success: false,
      error: 'Method not allowed'
    });
  }

  try {
    // Get session token from Authorization header
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({
        success: false,
        error: 'Missing or invalid authorization header',
        authenticated: false
      });
    }

    const sessionToken = authHeader.substring(7);

    // Validate frontend session with detailed result so we can distinguish
    // "token genuinely not found" from "Supabase hiccup."
    const validation = await frontendSessionStore.validateWithDetails(sessionToken);

    if (!validation.userDid) {
      if (validation.error) {
        // Transient failure -- Supabase connection issue, timeout, etc.
        // The token might be perfectly valid; we just couldn't check right now.
        console.warn(`⚠️ [Session] Transient validation failure: ${validation.error}`);
        return res.status(503).json({
          success: false,
          error: 'Session validation temporarily unavailable, please retry',
          authenticated: false,
          code: 'VALIDATION_TRANSIENT_ERROR'
        });
      }

      // Definitive: token not found or expired
      return res.status(401).json({
        success: false,
        error: 'Invalid or expired session',
        authenticated: false,
        code: 'FRONTEND_SESSION_INVALID'
      });
    }

    const userDid = validation.userDid;
    console.log(`🔍 [Session] Checking session for user: ${userDid}`);

    // Try to restore the OAuth session with retry (lib/restore.js).
    // Concurrent requests cause refresh token rotation races — a retry after
    // a delay lets us read the winning request's fresh tokens from Supabase.
    // None after every try: oauthSessionMissing below. One that couldn't be
    // read just now says nothing either way: a 503 to ask again, as when the
    // session store couldn't be asked.
    const restored = await restoreWithRetry(restorerFor(oauthClient, userDid), { label: 'Session' });
    if (restored.transient) {
      console.warn(`⚠️ [Session] OAuth session for ${userDid} couldn't be restored just now`);
      return res.status(503).json(transientBody({ authenticated: false }));
    }
    let oauthSession = restored.session || null;

    // Get full profile info if we have an OAuth session.
    // The profile fetch can fail with "Invalid token" if a concurrent request
    // just rotated the tokens. Retry once with a fresh session if so.
    let profile = null;
    if (oauthSession) {
      const MAX_PROFILE_ATTEMPTS = 2;
      for (let profileAttempt = 0; profileAttempt < MAX_PROFILE_ATTEMPTS; profileAttempt++) {
        try {
          const agent = new Agent(oauthSession);
          const profileResult = await agent.getProfile({ actor: userDid });
          profile = {
            did: profileResult.data.did,
            handle: profileResult.data.handle,
            displayName: profileResult.data.displayName,
            avatar: profileResult.data.avatar,
            description: profileResult.data.description,
            followersCount: profileResult.data.followersCount,
            followsCount: profileResult.data.followsCount,
            postsCount: profileResult.data.postsCount,
            banner: profileResult.data.banner
          };
          break;
        } catch (profileError) {
          const isInvalidToken = profileError.message === 'Invalid token' ||
            profileError.message?.includes('Invalid token');
          if (isInvalidToken && profileAttempt < MAX_PROFILE_ATTEMPTS - 1) {
            console.warn(`⚠️ [Session] Profile fetch got "Invalid token" — token rotation race, re-restoring...`);
            await new Promise(r => setTimeout(r, 1200));
            try {
              const freshSession = await oauthClient.restoreSession(userDid, { fresh: true });
              if (freshSession) { oauthSession = freshSession; continue; }
            } catch (e) { /* fall through to no-profile response */ }
          }
          console.warn(`⚠️ [Session] Could not fetch profile for ${userDid}:`, profileError.message);
        }
      }
    } else {
      console.warn(`⚠️ [Session] No OAuth session available for ${userDid} - returning basic session info`);
    }

    console.log(`✅ [Session] Session valid for: ${userDid}`);

    // What this session can do, from the scope it was actually GRANTED (the
    // stored token set, read without a refresh), so the frontend doesn't offer
    // a surface every call would refuse on scope alone. That read goes to the
    // session store again, so it can fail on its own: then the scope is
    // unknown (capabilities.scopeUnknown), never "no space grant".
    let grantedScope = null;
    let scopeKnown = false;
    if (oauthSession) {
      try {
        grantedScope = (await oauthSession.getTokenInfo(false))?.scope ?? null;
        scopeKnown = true;
      } catch (scopeError) {
        console.warn(`⚠️ [Session] Could not read the granted scope for ${userDid}: ${scopeError.message}`);
      }
    }
    let spacesRefused = false;
    if (config.spacesEnabled && scopeKnown && !spaceCoverage(grantedScope, userDid).any) {
      try {
        spacesRefused = !!(await stateStore.get(spacesRefusedKey(userDid)));
      } catch {}
    }
    const capabilities = buildCapabilities({
      spacesEnabled: config.spacesEnabled,
      grantedScope,
      userDid,
      groupHosts: config.groupHosts,
      spacesRefused,
      scopeKnown,
    });

    res.json({
      success: true,
      authenticated: true,
      // Flag if the OAuth session is missing so the frontend can trigger recovery
      oauthSessionMissing: !oauthSession,
      capabilities,
      user: {
        did: userDid,
        ...profile
      }
    });

  } catch (error) {
    console.error('❌ [Session] Error:', error);
    res.status(500).json({
      success: false,
      error: error.message,
      authenticated: false
    });
  }
}

module.exports = handler;
module.exports.buildCapabilities = buildCapabilities;
