/**
 * The signing-in account's email address.
 *
 * Every sign-in asks for `account:email` (lib/scopes.js#EMAIL_SCOPE, read
 * only). When the account's server grants it, com.atproto.server.getSession
 * includes the address and whether it's confirmed; the OAuth callback reads it
 * once per sign-in and keeps it here so atpotato can reach the person about
 * their account, and, only if they turn them on in Settings, send them the
 * newsletter and email notifications (see the privacy policy,
 * src/constants/legal.js).
 *
 * One private table (sql/027_account_email.sql): written and read only by the
 * backend with the service-role key, never put in a record or a log line, and
 * served only to its own account (api/account/email.js) so Settings can say
 * where email goes.
 *
 * The two choices (`news`, `notifications`) start off and change only through
 * setEmailChoices, on the person's own press. A sign-in that replaces the
 * address keeps them; an account that no longer has an address loses its row,
 * choices included.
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

function rowToChoices(row) {
  if (!row) return { email: null, confirmed: false, news: false, notifications: false };
  return {
    email: row.email,
    confirmed: row.email_confirmed === true,
    news: row.news_opt_in === true,
    notifications: row.notify_opt_in === true,
  };
}

/**
 * The account's address and its two choices: { email, confirmed, news,
 * notifications }, with email null when none is kept. Throws when it can't be
 * read (the caller answers 503).
 */
async function getEmailChoices(did) {
  const supabase = getSupabaseClient();
  if (!supabase) throw new Error('Supabase is not configured');
  const { data, error } = await supabase
    .from(TABLE)
    .select('email, email_confirmed, news_opt_in, notify_opt_in')
    .eq('did', did)
    .maybeSingle();
  if (error) throw error;
  return rowToChoices(data);
}

/**
 * Turn the newsletter and/or email notifications on or off: `changes` is
 * { news?: boolean, notifications?: boolean }. Only an account with a kept
 * address has choices; without one this returns null. Returns the choices as
 * they now stand.
 */
async function setEmailChoices(did, changes = {}) {
  const supabase = getSupabaseClient();
  if (!supabase) throw new Error('Supabase is not configured');
  const now = new Date().toISOString();
  const patch = {};
  if (typeof changes.news === 'boolean') Object.assign(patch, { news_opt_in: changes.news, news_opt_in_at: now });
  if (typeof changes.notifications === 'boolean') Object.assign(patch, { notify_opt_in: changes.notifications, notify_opt_in_at: now });
  if (!Object.keys(patch).length) {
    const current = await getEmailChoices(did);
    return current.email ? current : null;
  }
  const { data, error } = await supabase
    .from(TABLE)
    .update(patch)
    .eq('did', did)
    .select('email, email_confirmed, news_opt_in, notify_opt_in')
    .maybeSingle();
  if (error) throw error;
  return data ? rowToChoices(data) : null;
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
  getEmailChoices,
  setEmailChoices,
  rowToChoices,
};
