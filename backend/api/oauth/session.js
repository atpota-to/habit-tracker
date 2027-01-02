/**
 * OAuth Session Endpoint
 * Returns current session info to the frontend.
 *
 * Used by the frontend to check whether a session is valid and to get user info.
 */

const oauthClient = require('../../lib/oauth-client');
const { frontendSessionStore } = require('../../lib/oauth-storage');
const config = require('../../lib/config');
const scopes = require('../../lib/scopes');
const { notifyConfig: spaceNotifyConfig } = require('../../lib/space-notify');
const { acceptedVersion } = require('../../lib/account-terms');
const { emailHeld } = require('../../lib/account-email');
const { getSupabaseClient } = require('../../lib/supabase');
const { isModerator } = require('../../lib/moderators');
const { isOurHost } = require('../../lib/group-census');
const { noteSeen } = require('../../lib/usage');

const PUBLIC_APPVIEW_URL = (process.env.PUBLIC_APPVIEW_URL || 'https://public.api.bsky.app').replace(/\/+$/, '');

async function publicProfile(did) {
  const url = `${PUBLIC_APPVIEW_URL}/xrpc/app.bsky.actor.getProfile?actor=${encodeURIComponent(did)}`;
  const res = await fetch(url, { signal: AbortSignal.timeout(5000) });
  if (!res.ok) throw new Error(`AppView answered ${res.status}`);
  const p = await res.json();
  return {
    did: p.did,
    handle: p.handle,
    displayName: p.displayName,
    avatar: p.avatar,
    description: p.description,
    followersCount: p.followersCount,
    followsCount: p.followsCount,
    postsCount: p.postsCount,
    banner: p.banner,
  };
}

// Does the granted scope hold one of these words? A server writes a permission
// set out in the grant, and one that hands back the set's own name holds it
// too. Unknown (the grant couldn't be read) reads as yes, so a blip never
// hides groups from someone who has them; a call then fails on scope and says
// so.
const holds = (granted, ...words) =>
  !granted || granted.split(' ').some((s) => words.some((w) => s === w || s.startsWith(`${w}?`)));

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

      // The person deleted this account's data, here or on another device
      // (sql/028 marks its sessions): the app clears what it keeps of the
      // account. An older app reads it as a session that ran out.
      if (validation.dataDeleted) {
        return res.status(401).json({
          success: false,
          error: 'Invalid or expired session',
          authenticated: false,
          code: 'DATA_DELETED'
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

    // What needs only the DID is read while the sign-in is restored, since the
    // app's launch waits for this answer. Each takes its own failure as it
    // starts: one that failed with nobody waiting for it yet would end the
    // whole server.
    //
    // The profile comes from the public AppView: a sign-in no longer carries
    // an `rpc:` grant for app.bsky.actor.getProfile (lib/scopes.js), and the
    // profile is public anyway. A failure leaves the user with just a DID.
    const readingProfile = publicProfile(userDid).catch((profileError) => {
      console.warn(`⚠️ [Session] Could not fetch profile for ${userDid}:`, profileError.message);
      return null;
    });
    // Which terms this account accepted (D-40, sql/034) and whether an
    // address is kept for it (D-41, lib/account-email.js). Unknown (no table,
    // a failed read) is null, and the app never holds anyone at the terms on
    // an unknown.
    const db = getSupabaseClient();
    const unknown = () => ({ known: false });
    const readingTerms = db ? acceptedVersion(db, userDid).catch(unknown) : unknown();
    const readingEmail = db && config.emailEnabled ? emailHeld(userDid).catch(unknown) : unknown();
    // That this account opened the app today (D-71, lib/usage.js): counted
    // once a day, beside the rest. It takes its own failure, and it is waited
    // for (a second and a half at most, while the sign-in is restored) because
    // a function that has answered may be stopped where it stands.
    const counting = db ? noteSeen(userDid).catch(() => {}) : null;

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

    // What this session may write, read from its token (no refresh), so the
    // frontend can ask for more before a write fails rather than after; the
    // server that issued it; and the address of the account's host.
    const signIn = oauthSession ? await oauthClient.signInOf(userDid, oauthSession) : null;
    const grants = signIn?.scope ? { scope: signIn.scope, ...scopes.describeGrant(signIn.scope) } : null;
    if (!oauthSession) {
      console.warn(`⚠️ [Session] No OAuth session available for ${userDid} - returning basic session info`);
    }

    const [profile, accepted, kept] = await Promise.all([readingProfile, readingTerms, readingEmail, counting]);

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
      // New group starts one (null: joining only). `hostsGroups`: that host is
      // one we run, so a moderator or an admin has Groups we host in Settings
      // (D-70; /api/admin/groups asks who is asking). `groupGrant` says whether
      // THIS sign-in holds the group scopes: one made before groups were on
      // doesn't, and needs signing out and in again. `groupNotify`: a group's
      // invite can reach this person's browsers as a push (lib/space-notify.js).
      // `accountDeletion`: POST /account/delete is here, and the SQL it runs
      // (sql/028) too. The app deletes nothing without it: it would delete every
      // record, and then our part would fail for good.
      capabilities: {
        spaces: config.spacesEnabled === true,
        groups: config.groupsEnabled === true,
        groupHost: config.groupHostUrl ? new URL(config.groupHostUrl).host : null,
        hostsGroups: isOurHost({ groupHostUrl: config.groupHostUrl, frontendUrl: config.frontendUrl, key: config.groupCensusKey }),
        groupGrant: config.groupsEnabled === true && holds(grants?.scope, 'space:org.atgrp.meta', 'include:org.atgrp.authParticipate'),
        groupNotify: spaceNotifyConfig().enabled === true,
        accountDeletion: validation.canDelete === true,
        // `terms`: acceptances are kept here (sql/034), so the app may ask.
        // `email`: this deployment asks for the account's address at sign-in
        // and keeps it (ENABLE_EMAIL). Whether THIS sign-in may read it is
        // `grants.email`: one from before the flag can't, and brings the
        // address at the next sign-in.
        terms: accepted.known === true,
        email: config.emailEnabled === true && kept.known === true,
        // `moderator`: this account is in MODERATOR_DIDS (lib/moderators.js),
        // so the app draws the moderator's controls. It grants nothing:
        // /moderation/review asks again on every call.
        moderator: isModerator(validation.userDid),
      },
      // The newest terms version this account accepted (0: none), or null
      // when it couldn't be read.
      terms: accepted.known ? { accepted: accepted.version } : null,
      // Whether an address is kept; never the address (GET /account/email
      // gives that, to its own account, when Settings asks).
      email: kept.known ? { held: kept.held === true } : null,
      // { scope, generic, anyCollection, collections, missingAppCollections,
      // images, email } or null when the grant couldn't be read (treat as
      // unknown).
      grants,
      // The server that issued the sign-in, or null when it couldn't be read.
      issuer: signIn?.issuer ?? null,
      // Where the account's writes go (an https origin, no slash at the end),
      // read from the sign-in at every call. The app may read the account's own
      // public records there with no sign-in; null, when it can't be read or
      // isn't https, leaves it /oauth/proxy.
      pds: signIn?.pds ?? null,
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
