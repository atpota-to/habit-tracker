/**
 * OAuth Session Endpoint
 * Returns current session info to the frontend.
 *
 * Used by the frontend to check whether a session is valid and to get user info.
 */

const oauthClient = require('../../lib/oauth-client');
const { frontendSessionStore } = require('../../lib/oauth-storage');
const { Agent } = require('@atproto/api');
const config = require('../../lib/config');
const { notifyConfig: spaceNotifyConfig } = require('../../lib/space-notify');

// Does the session's granted scope include the member-side group grants?
// Unknown (no session, or the token info didn't answer) reads as yes, so a
// blip never hides groups from someone who has them; a call then fails on
// scope and says so.
async function hasGroupGrant(oauthSession) {
  if (!oauthSession) return true;
  try {
    const info = await oauthSession.getTokenInfo(false);
    if (typeof info?.scope !== 'string') return true;
    return info.scope.split(' ').some((s) => s.startsWith('space:org.atgrp.meta'));
  } catch {
    return true;
  }
}

module.exports = async (req, res) => {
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

    // Try to restore the OAuth session with retry.
    // Concurrent requests cause refresh token rotation races — a retry after
    // a delay lets us read the winning request's fresh tokens from Supabase.
    const MAX_RESTORE_ATTEMPTS = 3;
    let oauthSession = null;
    for (let attempt = 0; attempt < MAX_RESTORE_ATTEMPTS; attempt++) {
      try {
        oauthSession = await oauthClient.restoreSession(userDid);
        if (oauthSession) break;
        if (attempt < MAX_RESTORE_ATTEMPTS - 1) {
          const delay = 800 * (attempt + 1);
          console.log(`🔄 [Session] restoreSession returned null (attempt ${attempt + 1}) — retrying in ${delay}ms...`);
          await new Promise(r => setTimeout(r, delay));
        }
      } catch (restoreError) {
        if (attempt < MAX_RESTORE_ATTEMPTS - 1) {
          const delay = 800 * (attempt + 1);
          console.warn(`⚠️ [Session] OAuth restore error (attempt ${attempt + 1}): ${restoreError.message} — retrying in ${delay}ms...`);
          await new Promise(r => setTimeout(r, delay));
        } else {
          console.warn(`⚠️ [Session] OAuth restore error (final attempt): ${restoreError.message}`);
        }
      }
    }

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

    res.json({
      success: true,
      authenticated: true,
      // Flag if the OAuth session is missing so the frontend can trigger recovery
      oauthSessionMissing: !oauthSession,
      // What this deployment can do, so the frontend doesn't offer a surface the
      // backend can't serve. `spaces` false means no `space:` grant was ever
      // requested at login, so every space call would fail on scope alone.
      // `groups` is the same for Atmosphere Groups, and `groupHost` names where
      // New group starts one (null: joining only). `groupGrant` says whether
      // THIS sign-in holds the group scopes: one made before groups were on
      // doesn't, and needs signing out and in again. `groupNotify`: a group's
      // invite can reach this person's browsers as a push (lib/space-notify.js).
      capabilities: {
        spaces: config.spacesEnabled === true,
        groups: config.groupsEnabled === true,
        groupHost: config.groupHostUrl ? new URL(config.groupHostUrl).host : null,
        groupGrant: config.groupsEnabled === true ? await hasGroupGrant(oauthSession) : false,
        groupNotify: spaceNotifyConfig().enabled === true,
      },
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
};
