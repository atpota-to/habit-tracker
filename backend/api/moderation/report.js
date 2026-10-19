/**
 * Private community-guideline report intake.
 *
 * POST with the frontend session token (Bearer). Resolves the token → reporter
 * DID (the same store the OAuth session endpoint uses), then inserts one row into
 * the PRIVATE trackerapp_reports table with the service-role key.
 *
 * Why this is a backend endpoint and NOT a PDS record: every to.atpota.tracker.*
 * record is world-readable and on the firehose, so a report written to a repo
 * would expose who reported whom (and why) to everyone, including the reported
 * user. Reports are the one sensitive artifact in this app, so they live only in
 * a service-role-only Supabase table (see sql/021_moderation.sql: no CHECK on
 * subject_type, so a new type needs no migration); moderators read them
 * out-of-band (Supabase dashboard).
 *
 * Body: { subjectType, reason, subjectUri?, subjectDid?, subjectCollection?,
 *         details?, reporterHandle? }
 *   subjectType ∈ account | tracker | entry | comment | challenge
 *                 (comment: a reply to a check-in, or a note on a challenge)
 *   reason      ∈ spam | harassment | inappropriate | misleading | other
 * Response: { success, report: { id } }
 *   400 { success:false, error }                 the body doesn't validate
 *   401 { success:false, authenticated:false }   no or invalid session
 *   503 { success:false, code:'not_configured' } nowhere to keep reports (no Supabase)
 *   503 { success:false, authenticated:false }   a transient session-store failure (retry)
 *
 * `validateReport(body, reporterDid)` is the pure check, exported for
 * scripts/check-moderation.mjs (this file's requires are lazy so the check
 * loads it without the backend's dependencies).
 */

const SUBJECT_TYPES = ['account', 'tracker', 'entry', 'comment', 'challenge'];
const REASONS = ['spam', 'harassment', 'inappropriate', 'misleading', 'other'];
const MAX_DETAILS = 1000;
const MAX_URI = 512;
const MAX_DID = 256;
const MAX_NSID = 256;
const MAX_HANDLE = 256;

// A DID (did:plc:…, did:web:…), an NSID (to.atpota.tracker.entry) and an
// at-uri (at://<did>/<nsid>/<rkey>, or the permissioned form
// at://<authority>/space/<type>/<skey>/<did>/<nsid>/<rkey>): no spaces, no
// control characters, bounded.
const DID_RE = /^did:[a-z]+:[a-zA-Z0-9._:%-]+$/;
const NSID_RE = /^[a-zA-Z][a-zA-Z0-9-]*(\.[a-zA-Z0-9-]+){2,}$/;
const AT_URI_RE = /^at:\/\/[^\s/]+(\/[^\s/]+)+$/;

const str = (v) => (typeof v === 'string' ? v.trim() : '');

/**
 * The row to insert for a report body, or `{ error }`. Strict: every field is
 * a string of the right shape and size, an account report names a DID, a
 * content report an at-uri whose repo is the DID given (when one is) and
 * whose collection is the one given (when one is); nobody reports their own
 * account (content self-reports are harmless, and the client never offers
 * them).
 */
function validateReport(body, reporterDid) {
  const b = body && typeof body === 'object' ? body : {};
  const subjectType = str(b.subjectType);
  const reason = str(b.reason);
  if (!SUBJECT_TYPES.includes(subjectType)) return { error: 'Invalid subject type' };
  if (!REASONS.includes(reason)) return { error: 'Invalid reason' };

  const subjectUri = str(b.subjectUri) || null;
  const subjectDid = str(b.subjectDid) || null;
  const subjectCollection = str(b.subjectCollection) || null;
  const reporterHandle = str(b.reporterHandle) || null;
  const details = b.details == null ? null : typeof b.details === 'string' ? b.details.trim() || null : undefined;

  if (details === undefined) return { error: 'Invalid details' };
  if (details && details.length > MAX_DETAILS) return { error: 'Details are too long' };
  if (subjectDid && (subjectDid.length > MAX_DID || !DID_RE.test(subjectDid))) return { error: 'Invalid subject DID' };
  if (subjectCollection && (subjectCollection.length > MAX_NSID || !NSID_RE.test(subjectCollection))) return { error: 'Invalid subject collection' };
  if (subjectUri && (subjectUri.length > MAX_URI || !AT_URI_RE.test(subjectUri))) return { error: 'Invalid subject URI' };
  if (reporterHandle && reporterHandle.length > MAX_HANDLE) return { error: 'Invalid reporter handle' };

  let repo = null;
  let nsid = null;
  if (subjectType === 'account') {
    // An account report identifies a DID, and only a DID.
    if (!subjectDid) return { error: 'Account report requires subjectDid' };
    if (subjectUri) return { error: 'Account report takes no subjectUri' };
    if (subjectDid === reporterDid) return { error: 'You cannot report yourself' };
  } else {
    // Content reports identify an at-uri; its parts must agree with the rest.
    if (!subjectUri) return { error: 'Content report requires subjectUri' };
    const parts = subjectUri.slice('at://'.length).split('/');
    const space = parts[1] === 'space';
    // at://<did>/<nsid>/<rkey>, or at://<authority>/space/<type>/<skey>/<did>/<nsid>/<rkey>
    const shape = space ? parts.length === 7 : parts.length === 3;
    if (!shape) return { error: 'Invalid subject URI' };
    repo = space ? parts[4] : parts[0];
    nsid = space ? parts[5] : parts[1];
    if (!DID_RE.test(repo) || !NSID_RE.test(nsid)) return { error: 'Invalid subject URI' };
    if (subjectDid && subjectDid !== repo) return { error: 'Subject DID does not match the URI' };
    if (subjectCollection && subjectCollection !== nsid) return { error: 'Subject collection does not match the URI' };
  }

  return {
    row: {
      reporter_did: reporterDid,
      reporter_handle: reporterHandle,
      subject_type: subjectType,
      subject_uri: subjectType === 'account' ? null : subjectUri,
      // The reported account, or whose the content is (its repo).
      subject_did: subjectDid || repo,
      subject_collection: subjectType === 'account' ? null : nsid,
      reason,
      details,
      status: 'open',
    },
  };
}

async function handler(req, res) {
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.status(200).end();
    return;
  }
  res.setHeader('Access-Control-Allow-Origin', '*');

  if (req.method !== 'POST') {
    return res.status(405).json({ success: false, error: 'Method not allowed' });
  }

  try {
    const { frontendSessionStore } = require('../../lib/oauth-storage');
    const { getSupabaseClient } = require('../../lib/supabase');

    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({ success: false, authenticated: false, error: 'Missing authorization' });
    }
    const token = authHeader.substring(7);
    const validation = await frontendSessionStore.validateWithDetails(token);
    if (!validation.userDid) {
      // error set = transient Supabase failure (retry); null = invalid token.
      const code = validation.error ? 503 : 401;
      return res.status(code).json({ success: false, authenticated: false });
    }
    const reporterDid = validation.userDid;

    const checked = validateReport(req.body, reporterDid);
    if (checked.error) {
      return res.status(400).json({ success: false, error: checked.error });
    }

    const supabase = getSupabaseClient();
    if (!supabase) {
      return res.status(503).json({ success: false, code: 'not_configured', error: 'Reporting is not set up on this server' });
    }

    const { data, error } = await supabase
      .from('trackerapp_reports')
      .insert({ ...checked.row, created_at: new Date().toISOString() })
      .select('id')
      .single();

    if (error) {
      console.error('❌ [Report] insert error:', error);
      return res.status(500).json({ success: false, error: 'Could not save report' });
    }

    res.json({ success: true, report: { id: data?.id ?? null } });
  } catch (error) {
    console.error('❌ [Report] Error:', error);
    res.status(500).json({ success: false, error: 'Could not save report' });
  }
}

module.exports = handler;
module.exports.validateReport = validateReport;
module.exports.SUBJECT_TYPES = SUBJECT_TYPES;
module.exports.REASONS = REASONS;
