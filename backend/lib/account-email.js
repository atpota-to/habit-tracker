/**
 * The signing-in account's email address (D-40, docs/EMAIL.md).
 *
 * Where the deployment asks for it (lib/config.js, ENABLE_EMAIL) a sign-in
 * asks for `account:email` (lib/scopes.js#EMAIL_SCOPE, read only). When the
 * account's server grants it, com.atproto.server.getSession includes the
 * address and whether it's confirmed; the OAuth callback reads it once per
 * sign-in and keeps it here so Ethogram can reach the person about their
 * account, and, only if they turn them on, send them the newsletter and email
 * notifications (see the privacy policy, src/constants/legal.js).
 *
 * One private table (sql/027_account_email.sql, 028_email_sending.sql,
 * 034_terms_and_email.sql): written and read only by the backend with the
 * service-role key, never put in a record or a log line, and served only to
 * its own account (api/account/email.js) so Settings can say where email
 * goes.
 *
 * The two choices (`news`, `notifications`) start off and change only through
 * setEmailChoices, on the person's own press (Settings, or the newsletter's
 * tick on the terms step, api/account/terms.js). A sign-in that replaces the
 * address keeps them; an account that no longer has an address loses its row,
 * choices included.
 *
 * `withheld` (sql/034) marks an account whose owner asked us not to keep
 * their address. It is set by hand, in the database. The row then stays, with
 * no address and both choices off, and a trigger keeps it that way whatever
 * a later sign-in writes; nothing here deletes it, or the mark would go.
 *
 * Fails soft: a sign-in never fails, or waits more than HOST_MS, because the
 * address couldn't be read or kept (the table missing, Supabase down, a
 * server that leaves it out or doesn't answer).
 */

// Loaded when first needed, so the shape checks above can run without the
// backend's packages (scripts/check-oauth-scopes.mjs).
function getSupabaseClient() {
  return require('./supabase').getSupabaseClient();
}

const TABLE = 'trackerapp_account_emails';

// How long the account's server gets to answer. A sign-in never waits longer.
const HOST_MS = 4000;

// A sanity check, not validation: the account's server owns the address.
const MAX_EMAIL_LENGTH = 320;
function looksLikeEmail(value) {
  return typeof value === 'string' && value.length <= MAX_EMAIL_LENGTH && /^[^\s@]+@[^\s@]+$/.test(value);
}

/**
 * The account's email from its server: { email, confirmed } or null when the
 * session has none to give (no address, or the grant doesn't cover it).
 * Throws when the server refuses or takes longer than `timeoutMs`.
 */
async function fetchAccountEmail(session, { timeoutMs = HOST_MS } = {}) {
  if (!session || typeof session.fetchHandler !== 'function') return null;
  let timer;
  const late = new Promise((_, reject) => {
    timer = setTimeout(() => reject(new Error('getSession timed out')), timeoutMs);
  });
  const ask = (async () => {
    const res = await session.fetchHandler('/xrpc/com.atproto.server.getSession', {
      method: 'GET',
      signal: AbortSignal.timeout(timeoutMs),
    });
    if (!res.ok) {
      throw new Error(`getSession failed (HTTP ${res.status})`);
    }
    const body = await res.json().catch(() => ({}));
    if (!looksLikeEmail(body?.email)) return null;
    return { email: body.email, confirmed: body.emailConfirmed === true };
  })();
  // The race, not the signal alone: a session that ignores the signal must
  // not hold the sign-in either.
  ask.catch(() => {});
  try {
    return await Promise.race([ask, late]);
  } finally {
    clearTimeout(timer);
  }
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
  // A row with no address (`withheld`) has nowhere to send to: no choices.
  return data && data.email ? rowToChoices(data) : null;
}

/**
 * Drop the account's address (it has none any more). A `withheld` row stays:
 * it is the mark that the person asked us not to keep one.
 */
async function forgetAccountEmail(did) {
  const supabase = getSupabaseClient();
  if (!supabase || !did) return false;
  const { error } = await supabase.from(TABLE).delete().eq('did', did).eq('withheld', false);
  if (error) throw error;
  return true;
}

/**
 * Whether an address is kept for `did`: { known: true, held } or
 * { known: false } when it couldn't be read. For /oauth/session, which says
 * `held` and never the address.
 */
async function emailHeld(did) {
  try {
    const choices = await getEmailChoices(did);
    return { known: true, held: !!choices.email };
  } catch {
    return { known: false };
  }
}

/**
 * After a sign-in: read the address when the grant covers it, and keep it, or
 * forget an old one when the account no longer has one. A grant without
 * `account:email` changes nothing. Never throws, and never waits on the
 * account's server longer than `timeoutMs` (HOST_MS).
 */
async function recordAccountEmail(did, session, { allowed, timeoutMs } = {}) {
  if (!allowed) return 'not-granted';
  try {
    const found = await fetchAccountEmail(session, { timeoutMs });
    if (found) {
      await saveAccountEmail(did, found);
      return 'saved';
    }
    await forgetAccountEmail(did);
    return 'none';
  } catch (err) {
    console.warn(`⚠️ [AccountEmail] Could not read or keep the account's email (are sql/027 and sql/034 applied?):`, err.message || err);
    return 'failed';
  }
}

module.exports = {
  TABLE,
  HOST_MS,
  emailHeld,
  looksLikeEmail,
  fetchAccountEmail,
  saveAccountEmail,
  forgetAccountEmail,
  recordAccountEmail,
  getEmailChoices,
  setEmailChoices,
  rowToChoices,
};
