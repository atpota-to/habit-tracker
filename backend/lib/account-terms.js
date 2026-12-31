/**
 * That an account accepted the terms and the privacy policy (D-39; sql/034;
 * docs/EMAIL.md). One private table only the backend touches:
 *
 *   trackerapp_terms_acceptances  one row per account and terms version. The
 *     first acceptance of a version stands; a later one changes nothing.
 *
 * The version and date are the ones the app showed
 * (src/constants/legal.js#TERMS_VERSION, POLICY_DATE); the server keeps no
 * copy of the terms to compare with.
 *
 * Every function takes the Supabase client (or a fake of it), so
 * scripts/check-account-terms.mjs drives them without a database.
 */

const TERMS_TABLE = 'trackerapp_terms_acceptances';

// Who showed the terms: the web app, or the native one.
const CLIENTS = Object.freeze(['web', 'ios']);
const MAX_VERSION = 1000;
const MAX_POLICY_DATE = 40;

/** The table isn't there: sql/034 was never applied. */
const missingTable = (error) => !!error && (error.code === '42P01' || error.code === 'PGRST205');

class TermsError extends Error {
  /** @param {'not_configured'|'store_failed'} code */
  constructor(code) {
    super(code);
    this.name = 'TermsError';
    this.code = code;
  }
}

const failed = (error) => new TermsError(missingTable(error) ? 'not_configured' : 'store_failed');

/**
 * An acceptance's body as `{ version, policyDate, client, news }`, or
 * `{ error }`. `news`: the newsletter's tick on the terms step, or undefined.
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

module.exports = {
  TERMS_TABLE,
  CLIENTS,
  MAX_VERSION,
  TermsError,
  missingTable,
  validAcceptance,
  acceptedVersion,
  recordAcceptance,
};
