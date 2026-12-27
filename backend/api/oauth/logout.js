/**
 * OAuth Logout Endpoint
 * Revokes the user's session (both frontend and OAuth).
 */

const oauthClient = require('../../lib/oauth-client');
const { frontendSessionStore, sessionStore } = require('../../lib/oauth-storage');
const { deleteSubscriptionsForDid: deletePushSubscriptionsForDid } = require('../../lib/push-store');
const { forgetAllGroupSessions } = require('../../lib/group-oauth');
const { forgetAccount: forgetNotifyRegistrations } = require('../../lib/space-notify');

module.exports = async (req, res) => {
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.status(200).end();
    return;
  }

  // Set CORS headers
  res.setHeader('Access-Control-Allow-Origin', '*');

  if (req.method !== 'POST') {
    return res.status(405).json({
      success: false,
      error: 'Method not allowed'
    });
  }

  try {
    // Get session token from Authorization header
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      // No session to logout - that's fine
      return res.json({
        success: true,
        message: 'No session to logout'
      });
    }

    const sessionToken = authHeader.substring(7);

    // Validate frontend session and get user DID
    const userDid = await frontendSessionStore.validate(sessionToken);

    if (userDid) {
      console.log(`🔐 [Logout] Logging out user: ${userDid}`);

      // Revoke the OAuth session with the PDS
      try {
        await oauthClient.revokeSession(userDid);
        console.log(`✅ [Logout] OAuth session revoked with PDS for: ${userDid}`);
      } catch (oauthError) {
        console.warn(`⚠️ [Logout] Could not revoke OAuth session with PDS:`, oauthError.message);
        // Continue with cleanup
      }

      // Force delete the OAuth session from Supabase
      // (The normal del() is a no-op to prevent library-triggered deletions,
      // so we use forceDelete() for explicit user-initiated logouts)
      try {
        await sessionStore.forceDelete(userDid);
        console.log(`✅ [Logout] OAuth session deleted from Supabase for: ${userDid}`);
      } catch (deleteError) {
        console.warn(`⚠️ [Logout] Could not delete OAuth session from Supabase:`, deleteError.message);
      }

      // Delete all frontend sessions for this user
      console.log(`🗑️ [Logout] About to delete frontend sessions for: ${userDid}`);
      await frontendSessionStore.deleteAllForUser(userDid);
      console.log(`✅ [Logout] Frontend session deletion completed for: ${userDid}`);

      // Check-in reminders (P6.3): every browser of the account stops being
      // reminded, as every session of it just ended. Each holds that device's
      // check-in times (sql/024), which have no reason to outlive the session.
      try {
        await deletePushSubscriptionsForDid(userDid);
      } catch (pushError) {
        console.warn(`⚠️ [Logout] Could not delete reminder subscriptions:`, pushError.message);
      }
      // The groups they signed this app in as (lib/group-oauth.js).
      try {
        await forgetAllGroupSessions(userDid);
      } catch (groupError) {
        console.warn(`⚠️ [Logout] Could not give group sessions back:`, groupError.message);
      }
      // Group invites by push (sql/029): the inbox registration goes too.
      try {
        await forgetNotifyRegistrations(userDid);
      } catch (notifyError) {
        console.warn(`⚠️ [Logout] Could not delete inbox registrations:`, notifyError.message);
      }
    } else {
      console.log(`⚠️ [Logout] Could not validate session token, deleting single token`);
      // Session token was invalid, but we can still try to delete it
      await frontendSessionStore.delete(sessionToken);
    }

    res.json({
      success: true,
      message: 'Logged out successfully'
    });

  } catch (error) {
    console.error('❌ [Logout] Error:', error);
    // Still return success - we want the frontend to clear its state
    res.json({
      success: true,
      message: 'Logged out (with errors)',
      error: error.message
    });
  }
};
