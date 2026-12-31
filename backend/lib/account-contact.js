/**
 * What the server keeps so it knows an account accepted the terms, and can
 * reach it (D-39, D-40; sql/034; docs/EMAIL.md). Two private tables only the
 * backend touches:
 *
 *   trackerapp_terms_acceptances  one row per account and terms version. The
 *     first acceptance of a version stands; a later one changes nothing.
 *   trackerapp_account_emails     the address the account's host gave, whether
 *     the host says it is confirmed, and whether the person asked for news by
 *     email. A row may hold the news choice alone, before any address is read.
 *
 * The address comes from the host and nowhere else: com.atproto.server.getSession
 * answers `email` only to a sign-in that holds `account:email`
 * (lib/scopes.js#allowsEmail), and leaves it out, without refusing, for one
 * that doesn't. Nothing a client sends is ever kept as an address.
 *
 * Every function takes the Supabase client (or a fake of it), so
 * scripts/check-account-contact.mjs drives them without a database. None logs
 * an address.
 */

const { allowsEmail } = require('./scopes');

const TERMS_TABLE = 'trackerapp_terms_acceptances';
const EMAIL_TABLE = 'trackerapp_account_emails';

// Who showed the terms: the web app, or the native one.
const CLIENTS = Object.freeze(['web', 'ios']);
const MAX_VERSION = 1000;
const MAX_POLICY_DATE = 40;
const MAX_EMAIL = 320;
// How long the account's host gets to answer. A sign-in never waits longer.
const HOST_MS = 4000;

/** The table isn't there: sql/034 was never applied. */
const missingTable = (error) => !!error && (error.code === '42P01' || error.code === 'PGRST205');

class ContactError extends Error {
  /** @param {'not_configured'|'store_failed'} code */
  constructor(code) {
    super(code);
    this.name = 'ContactError';
    this.code = code;
  }
}

const failed = (error) => new ContactError(missingTable(error) ? 'not_configured' : 'store_failed');

/**
 * An acceptance's body as `{ version, policyDate, client, news }`, or
 * `{ error }`. The version and date are the ones the app showed; the server
 * keeps no copy of the terms to compare with.
 */
function validAcceptance(body) {
  const b = body && typeof body === 'object' ? body : {};
  const { version, policyDate, client = 'web', news } = b;
  if (!Number.isInteger(version) || version < 1 || version > MAX_VERSION) return { error: 'Invalid version' };
  if (typeof policyDate !== 'string') return { error: 'Invalid policy date' };
  const date = policyDate.trim();
  if (!date || date.length > MAX_POLICY_DATE || /[\u0000-\u001f\u007f]/.test(date)) return { error: 'Invalid policy date' };
  if (!CLIENTS.includes(client)) return { error: 'Invalid client' };
  if (!(news === undefined || typeof news === 'boolean')) return { error: 'Invalid news choice' };
  return { version, policyDate: date, client, news };
}

/**
 * The newest terms version `did` accepted: `{ known: true, version }` (0 for
 * none), or `{ known: false, missing }` when the table couldn't answer
 * (`missing`: it isn't there).
 */
async function acceptedVersion(db, did) {
  const { data, error } = await db
    .from(TERMS_TABLE)
    .select('version')
    .eq('did', did)
    .order('version', { ascending: false })
    .limit(1);
  if (error) return { known: false, missing: missingTable(error) };
  return { known: true, version: data && data[0] ? data[0].version : 0 };
}

/** Keep an acceptance. One already kept for that version stands as it is. */
async function recordAcceptance(db, did, { version, policyDate, client }) {
  const { error } = await db
    .from(TERMS_TABLE)
    .upsert({ did, version, policy_date: policyDate, client }, { onConflict: 'did,version', ignoreDuplicates: true });
  if (error) throw failed(error);
}

/** A host's `email` as an address worth keeping, or null. */
function cleanEmail(value) {
  if (typeof value !== 'string') return null;
  const email = value.trim();
  if (!email || email.length > MAX_EMAIL || !/^[^\s@]+@[^\s@]+$/.test(email)) return null;
  return email;
}

/**
 * The account's address as its host gives it to this sign-in: `{ email,
 * confirmed }`, or null (no grant for it, no address, the host didn't answer
 * in time, anything else). Never throws.
 */
async function readHostEmail(session, { timeoutMs = HOST_MS } = {}) {
  if (!session || typeof session.fetchHandler !== 'function') return null;
  let timer;
  const late = new Promise((resolve) => { timer = setTimeout(() => resolve(null), timeoutMs); });
  const ask = (async () => {
    const res = await session.fetchHandler('/xrpc/com.atproto.server.getSession', {
      method: 'GET',
      headers: { accept: 'application/json' },
      signal: AbortSignal.timeout(timeoutMs),
    });
    if (!res || !res.ok) return null;
    const body = await res.json();
    const email = cleanEmail(body && body.email);
    if (!email) return null;
    return { email, confirmed: typeof body.emailConfirmed === 'boolean' ? body.emailConfirmed : null };
  })().catch(() => null);
  try {
    return await Promise.race([ask, late]);
  } finally {
    clearTimeout(timer);
  }
}

/** Keep the address a host gave. The news choice on the row is left as it is. */
async function keepEmail(db, did, { email, confirmed }, now = new Date()) {
  const at = now.toISOString();
  const { error } = await db
    .from(EMAIL_TABLE)
    .upsert({ did, email, confirmed, read_at: at, updated_at: at }, { onConflict: 'did' });
  if (error) throw failed(error);
}

/** Keep the news choice. The address on the row, if any, is left as it is. */
async function setNews(db, did, news, now = new Date()) {
  const at = now.toISOString();
  const { error } = await db
    .from(EMAIL_TABLE)
    .upsert({ did, news: news === true, news_at: at, updated_at: at }, { onConflict: 'did' });
  if (error) throw failed(error);
}

/**
 * What is kept to reach `did`: `{ known: true, address, confirmed, news }`
 * (address null when none is kept), or `{ known: false, missing }`.
 */
async function contactOf(db, did) {
  const { data, error } = await db
    .from(EMAIL_TABLE)
    .select('email, confirmed, news')
    .eq('did', did)
    .maybeSingle();
  if (error) return { known: false, missing: missingTable(error) };
  return {
    known: true,
    address: (data && data.email) || null,
    confirmed: data && typeof data.confirmed === 'boolean' ? data.confirmed : null,
    news: !!data && data.news === true,
  };
}

/**
 * Read the address from the host and keep it, when the deployment asks for
 * addresses and this sign-in may read one. True when one was kept. Never
 * throws: a sign-in, an acceptance and a settings sheet all go on without it.
 */
async function refreshEmail({ db, did, session, granted, enabled, timeoutMs }) {
  if (!enabled || !db || !session || !allowsEmail(granted)) return false;
  try {
    const read = await readHostEmail(session, { timeoutMs });
    if (!read) return false;
    await keepEmail(db, did, read);
    return true;
  } catch (error) {
    console.warn(`⚠️ [Contact] The address wasn't kept: ${error && error.code ? error.code : 'error'}`);
    return false;
  }
}

module.exports = {
  TERMS_TABLE,
  EMAIL_TABLE,
  CLIENTS,
  MAX_VERSION,
  HOST_MS,
  ContactError,
  missingTable,
  validAcceptance,
  acceptedVersion,
  recordAcceptance,
  cleanEmail,
  readHostEmail,
  keepEmail,
  setNews,
  contactOf,
  refreshEmail,
};
