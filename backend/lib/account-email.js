/**
 * The signing-in account's email address.
 *
 * Every sign-in asks for `account:email` (lib/scopes.js#EMAIL_SCOPE, read
 * only). When the account's server grants it, com.atproto.server.getSession
 * includes the address and whether it's confirmed; the OAuth callback reads it
 * once per sign-in and keeps it here so atpotato can reach the person about
 * their account (see the privacy policy, src/constants/legal.js).
 *
 * One private table (sql/027_account_email.sql): written and read only by the
 * backend with the service-role key, never served to a client and never put in
 * a record, a log line or a response.
 *
 * Fails soft: a sign-in never fails because the address couldn't be read or
 * kept (the table missing, Supabase down, a server that leaves it out).
 */

// Loaded when first needed, so the shape checks above can run without the
// backend's packages (scripts/check-oauth-scopes.mjs).
function getSupabaseClient() {
  return require('./supabase').getSupabaseClient();
}

const TABLE = 'trackerapp_account_emails';

// A sanity check, not validation: the account's server owns the address.
const MAX_EMAIL_LENGTH = 320;
function looksLikeEmail(value) {
  return typeof value === 'string' && value.length <= MAX_EMAIL_LENGTH && /^[^\s@]+@[^\s@]+$/.test(value);
}

/**
 * The account's email from its server: { email, confirmed } or null when the
 * session has none to give (no address, or the grant doesn't cover it).
 */
async function fetchAccountEmail(session) {
  if (!session || typeof session.fetchHandler !== 'function') return null;
  const res = await session.fetchHandler('/xrpc/com.atproto.server.getSession', { method: 'GET' });
  if (!res.ok) {
    throw new Error(`getSession failed (HTTP ${res.status})`);
  }
  const body = await res.json().catch(() => ({}));
  if (!looksLikeEmail(body?.email)) return null;
  return { email: body.email, confirmed: body.emailConfirmed === true };
}

/** Keep (or replace) the account's address. Returns true when it was saved. */
async function saveAccountEmail(did, { email, confirmed }) {
  const supabase = getSupabaseClient();
  if (!supabase || !did || !looksLikeEmail(email)) return false;
  const { error } = await supabase
    .from(TABLE)
    .upsert(
      { did, email, email_confirmed: confirmed === true, updated_at: new Date().toISOString() },
      { onConflict: 'did' },
    );
  if (error) throw error;
  return true;
}

/** Drop the account's address (it has none any more). */
async function forgetAccountEmail(did) {
  const supabase = getSupabaseClient();
  if (!supabase || !did) return false;
  const { error } = await supabase.from(TABLE).delete().eq('did', did);
  if (error) throw error;
  return true;
}

/**
 * After a sign-in: read the address when the grant covers it, and keep it, or
 * forget an old one when the account no longer has one. A grant without
 * `account:email` changes nothing. Never throws.
 */
async function recordAccountEmail(did, session, { allowed }) {
  if (!allowed) return 'not-granted';
  try {
    const found = await fetchAccountEmail(session);
    if (found) {
      await saveAccountEmail(did, found);
      return 'saved';
    }
    await forgetAccountEmail(did);
    return 'none';
  } catch (err) {
    console.warn(`⚠️ [AccountEmail] Could not read or keep the account's email (is sql/027 applied?):`, err.message || err);
    return 'failed';
  }
}

module.exports = {
  TABLE,
  looksLikeEmail,
  fetchAccountEmail,
  saveAccountEmail,
  forgetAccountEmail,
  recordAccountEmail,
};
