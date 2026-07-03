/**
 * Private community-guideline report intake.
 *
 * POST with the frontend session token (Bearer). Resolves the token → reporter
 * DID (the same store the OAuth session endpoint uses), then inserts one row into
 * the PRIVATE trackerapp_reports table with the service-role key.
 *
 * Why this is a backend endpoint and NOT a PDS record: every to.atpota.tracker.*
 * record is world-readable and on the firehose, so a report written to a repo
 * would expose who reported whom (and why) to everyone — including the reported
 * user. Reports are the one sensitive artifact in this app, so they live only in
 * a service-role-only Supabase table (see sql/020_moderation.sql); moderators
 * read them out-of-band (Supabase dashboard).
 *
 * Body: { subjectType, reason, subjectUri?, subjectDid?, subjectCollection?,
 *         details?, reporterHandle? }
 *   subjectType ∈ account | tracker | entry | challenge
 *   reason      ∈ spam | harassment | inappropriate | misleading | other
 * Response: { success, report: { id } }
 */

const { frontendSessionStore } = require('../../lib/oauth-storage');
const { getSupabaseClient } = require('../../lib/supabase');

const SUBJECT_TYPES = ['account', 'tracker', 'entry', 'challenge'];
const REASONS = ['spam', 'harassment', 'inappropriate', 'misleading', 'other'];
const MAX_DETAILS = 1000;

module.exports = async (req, res) => {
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

    const body = req.body || {};
    const subjectType = String(body.subjectType || '').trim();
    const reason = String(body.reason || '').trim();
    if (!SUBJECT_TYPES.includes(subjectType)) {
      return res.status(400).json({ success: false, error: 'Invalid subject type' });
    }
    if (!REASONS.includes(reason)) {
      return res.status(400).json({ success: false, error: 'Invalid reason' });
    }

    const subjectUri = body.subjectUri ? String(body.subjectUri).slice(0, 512) : null;
    const subjectDid = body.subjectDid ? String(body.subjectDid).slice(0, 256) : null;
    const subjectCollection = body.subjectCollection ? String(body.subjectCollection).slice(0, 256) : null;
    const details = body.details ? String(body.details).slice(0, MAX_DETAILS) : null;
    const reporterHandle = body.reporterHandle ? String(body.reporterHandle).slice(0, 256) : null;

    // Account reports identify a DID; content reports identify an at-uri.
    if (subjectType === 'account' && !subjectDid) {
      return res.status(400).json({ success: false, error: 'Account report requires subjectDid' });
    }
    if (subjectType !== 'account' && !subjectUri) {
      return res.status(400).json({ success: false, error: 'Content report requires subjectUri' });
    }
    // A reporter cannot report their own account (content self-reports are
    // harmless but pointless — let the client suppress the affordance instead).
    if (subjectType === 'account' && subjectDid === reporterDid) {
      return res.status(400).json({ success: false, error: 'You cannot report yourself' });
    }

    const supabase = getSupabaseClient();
    if (!supabase) {
      return res.status(503).json({ success: false, error: 'Reporting is temporarily unavailable' });
    }

    const { data, error } = await supabase
      .from('trackerapp_reports')
      .insert({
        reporter_did: reporterDid,
        reporter_handle: reporterHandle,
        subject_type: subjectType,
        subject_uri: subjectUri,
        subject_did: subjectDid,
        subject_collection: subjectCollection,
        reason,
        details,
        status: 'open',
        created_at: new Date().toISOString(),
      })
      .select('id')
      .single();

    if (error) {
      console.error('❌ [Report] insert error:', error);
      return res.status(500).json({ success: false, error: 'Could not save report' });
    }

    res.json({ success: true, report: { id: data?.id ?? null } });
  } catch (error) {
    console.error('❌ [Report] Error:', error);
    res.status(500).json({ success: false, error: error.message });
  }
};
