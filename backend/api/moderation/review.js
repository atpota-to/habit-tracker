/**
 * /moderation/review: the moderators' queue, and acting on it (D-66,
 * docs/MODERATION.md §4, sql/038).
 *
 *   GET   what is waiting and what stands:
 *         { reports, standing, log, excerpts }
 *   POST  { action: 'hide' | 'limit' | 'stop' | 'dismiss', subject: { type, did, uri? }, note? }
 *         { action: 'lift', id, reopen? }
 *
 * Only for a moderator (lib/moderators.js): the DID is the session's, never
 * one from the request, and it is asked on every call. Nobody else gets more
 * than 403 `not_moderator`, whatever they send, so the answer never says
 * whether there is anything in the queue.
 *
 * What an action does is sql/038's: one transaction that writes the action,
 * lifts what it replaces and closes the reports it answers. Nothing here
 * writes a notification: the person isn't told.
 *
 * A moderator can't be acted on (`protected`): a stolen moderator session
 * can't hide the other moderators.
 *
 * Only one of this app's own records can be hidden (`not_indexed`): the
 * index holds no other app's, so a hide of one (feedback, which is
 * userinput.app's and is reported through the same sheet) would be written
 * down and do nothing. Its reports can be dismissed and its account acted on.
 *
 * 503 `not_configured` where there is nowhere to keep it (no database, or
 * sql/038 not applied).
 */
const { isModerator, moderatorDids, DID_RE } = require('../../lib/moderators');
const { isAppCollection } = require('../../lib/scopes');

const ACTIONS = ['hide', 'limit', 'stop', 'dismiss'];
const RECORD_TYPES = ['tracker', 'entry', 'comment', 'challenge'];
const NOTE_MAX = 500;
const REPORTS_MAX = 500;
const STANDING_MAX = 1000;
const LOG_MAX = 100;
const EXCERPT_MAX = 280;
/** at://<did>/<collection>/<rkey>: a public record. A space's record is never in the index. */
const RECORD_URI_RE = /^at:\/\/(did:[a-z]+:[a-zA-Z0-9._:%-]+)\/([a-zA-Z][a-zA-Z0-9-]*(?:\.[a-zA-Z][a-zA-Z0-9-]*)+)\/([A-Za-z0-9._:~-]{1,512})$/;
/**
 * What a REPORT may be about (report.js#validateReport): also a record in a
 * space, and a record key of any characters but a space or a slash. Nothing
 * of that can be hidden, but a report about it must still be closable, so
 * Dismiss takes the address a report was filed with.
 */
const REPORTED_URI_RE = /^at:(\/\/|space\/)[^\s/]+(\/[^\s/]+)+$/;
const REPORTED_URI_MAX = 512;

/** `{ did, collection }` of an address a report may carry, else null. */
function reportedRecord(uri) {
  if (typeof uri !== 'string' || uri.length > REPORTED_URI_MAX || !REPORTED_URI_RE.test(uri)) return null;
  const space = uri.startsWith('at:space/');
  const parts = uri.slice(space ? 'at:space/'.length : 'at://'.length).split('/');
  if (parts.length !== (space ? 6 : 3)) return null;
  return { did: space ? parts[3] : parts[0], collection: space ? parts[4] : parts[1] };
}

const bad = (error, code = 'invalid') => ({ error, code });

/**
 * A request's body as what sql/038 is called with, or why not.
 * → { lift: { id, reopen } } | { args: { action, type, did, uri, collection, note } } | { error, code }
 */
function validateAct(body, { moderators = moderatorDids() } = {}) {
  const b = body && typeof body === 'object' ? body : {};
  if (b.action === 'lift') {
    const id = typeof b.id === 'string' && /^\d{1,15}$/.test(b.id) ? Number(b.id) : b.id;
    if (!Number.isSafeInteger(id) || id <= 0) return bad('Which action?');
    return { lift: { id, reopen: b.reopen === true } };
  }
  if (!ACTIONS.includes(b.action)) return bad('Unknown action');
  const subject = b.subject && typeof b.subject === 'object' ? b.subject : {};
  const did = typeof subject.did === 'string' ? subject.did : '';
  if (!DID_RE.test(did) || did.length > 2048) return bad('Whose is it?');
  if (moderators.has(did)) return bad('A moderator can’t be moderated here', 'protected');
  let note = null;
  if (b.note !== undefined && b.note !== null) {
    if (typeof b.note !== 'string') return bad('The note must be text');
    note = b.note.trim().slice(0, NOTE_MAX) || null;
  }
  const account = b.action === 'limit' || b.action === 'stop' || (b.action === 'dismiss' && !subject.uri);
  if (account) return { args: { action: b.action, type: 'account', did, uri: null, collection: null, note } };
  const uri = typeof subject.uri === 'string' ? subject.uri : '';
  if (!RECORD_TYPES.includes(subject.type)) return bad('What kind of record?');
  if (b.action === 'dismiss') {
    // Closing reports hides nothing, so it takes any address a report may
    // carry. It is only ever compared with the reports' own (sql/038).
    const reported = reportedRecord(uri);
    if (!reported) return bad('Which record?');
    if (reported.did !== did) return bad('That record isn’t theirs');
    return { args: { action: b.action, type: subject.type, did, uri, collection: reported.collection, note } };
  }
  const m = RECORD_URI_RE.exec(uri);
  if (!m || uri.length > 2048) return bad('Which record?');
  if (m[1] !== did) return bad('That record isn’t theirs');
  if (!isAppCollection(m[2])) return bad('Only one of this app’s records can be hidden here', 'not_indexed');
  return { args: { action: b.action, type: subject.type, did, uri, collection: m[2], note } };
}

/** sql/038 isn't applied: the table, a view or a function isn't there. */
function missing(error) {
  const code = error && error.code;
  return code === '42P01' || code === '42883' || code === 'PGRST205' || code === 'PGRST202';
}

function notConfigured(res) {
  return res.status(503).json({ success: false, code: 'not_configured', error: 'Moderation is not set up here' });
}

/** An action's row, in the app's words. */
function actionOut(row) {
  if (!row) return null;
  return {
    id: row.id,
    action: row.action,
    type: row.subject_type,
    did: row.subject_did,
    uri: row.subject_uri || null,
    collection: row.subject_collection || null,
    by: row.actor_did,
    note: row.note || null,
    reports: row.reports && typeof row.reports === 'object' ? row.reports : {},
    at: row.created_at,
    liftedAt: row.lifted_at || null,
    liftedBy: row.lifted_by || null,
  };
}

/** A report's row. The reporter is named: a moderator weighs who reports whom. */
function reportOut(row) {
  return {
    id: row.id,
    type: row.subject_type,
    did: row.subject_did || null,
    uri: row.subject_uri || null,
    collection: row.subject_collection || null,
    reason: row.reason,
    details: row.details || null,
    reporter: row.reporter_did,
    reporterHandle: row.reporter_handle || null,
    at: row.created_at,
  };
}

const cut = (text) => {
  const t = typeof text === 'string' ? text.replace(/\s+/g, ' ').trim() : '';
  return t.length > EXCERPT_MAX ? `${t.slice(0, EXCERPT_MAX - 1)}…` : t;
};

/**
 * A line or two of each record a report or a standing hide is about, read
 * from the index with the server's key (which still reads what is hidden).
 * Best effort: a record the index doesn't hold has no excerpt.
 */
async function excerptsFor(supabase, subjects) {
  const out = {};
  const of = (type) => [...new Set(subjects.filter((s) => s.type === type && s.uri).map((s) => s.uri))].slice(0, 200);
  const read = async (table, columns, uris) => {
    if (!uris.length) return [];
    const { data, error } = await supabase.from(table).select(columns).in('uri', uris);
    return error ? [] : data || [];
  };
  const entries = await read('trackerapp_entry_records', 'uri,handle,tracker_uri,entry_date,note,record', of('entry'));
  const trackerUris = [...new Set([...of('tracker'), ...entries.map((e) => e.tracker_uri).filter(Boolean)])].slice(0, 400);
  const trackers = await read('trackerapp_tracker_records', 'uri,handle,name,description', trackerUris);
  const names = new Map(trackers.map((t) => [t.uri, t]));
  for (const e of entries) {
    const rec = e.record && typeof e.record === 'object' ? e.record : {};
    out[e.uri] = { title: names.get(e.tracker_uri)?.name || '', text: cut([rec.title, e.note || rec.note].filter(Boolean).join(': ')), day: e.entry_date || null, handle: e.handle || null };
  }
  for (const uri of of('tracker')) {
    const t = names.get(uri);
    if (t) out[uri] = { title: t.name || '', text: cut(t.description), day: null, handle: t.handle || null };
  }
  for (const c of await read('trackerapp_comment_records', 'uri,handle,text', of('comment'))) {
    out[c.uri] = { title: '', text: cut(c.text), day: null, handle: c.handle || null };
  }
  for (const c of await read('trackerapp_challenge_records', 'uri,handle,name', of('challenge'))) {
    out[c.uri] = { title: c.name || '', text: '', day: null, handle: c.handle || null };
  }
  return out;
}

async function queue(supabase, res) {
  const [reports, standing, log] = await Promise.all([
    supabase.from('trackerapp_reports')
      .select('id,reporter_did,reporter_handle,subject_type,subject_uri,subject_did,subject_collection,reason,details,created_at')
      .eq('status', 'open').order('created_at', { ascending: false }).limit(REPORTS_MAX),
    supabase.from('trackerapp_moderation_actions').select('*')
      .in('action', ['hide', 'limit', 'stop']).is('lifted_at', null).order('created_at', { ascending: false }).limit(STANDING_MAX),
    supabase.from('trackerapp_moderation_actions').select('*').order('created_at', { ascending: false }).limit(LOG_MAX),
  ]);
  for (const r of [reports, standing, log]) {
    if (!r.error) continue;
    if (missing(r.error)) return notConfigured(res);
    console.error('❌ [Moderation] queue read error:', r.error.code || r.error.message);
    return res.status(500).json({ success: false, error: 'Could not read the queue' });
  }
  const reportRows = (reports.data || []).map(reportOut);
  const standingRows = (standing.data || []).map(actionOut);
  const excerpts = await excerptsFor(supabase, [...reportRows, ...standingRows]).catch(() => ({}));
  return res.json({ success: true, reports: reportRows, standing: standingRows, log: (log.data || []).map(actionOut), excerpts });
}

async function act(supabase, res, body, actorDid) {
  const checked = validateAct(body);
  if (checked.error) return res.status(400).json({ success: false, code: checked.code, error: checked.error });
  const call = checked.lift
    ? supabase.rpc('trackerapp_moderation_lift', { p_actor: actorDid, p_id: checked.lift.id, p_reopen: checked.lift.reopen })
    : supabase.rpc('trackerapp_moderate', {
        p_actor: actorDid,
        p_action: checked.args.action,
        p_subject_type: checked.args.type,
        p_subject_did: checked.args.did,
        p_subject_uri: checked.args.uri,
        p_subject_collection: checked.args.collection,
        p_note: checked.args.note,
      });
  const { data, error } = await call;
  if (error) {
    if (missing(error)) return notConfigured(res);
    console.error('❌ [Moderation] action error:', error.code || error.message);
    return res.status(500).json({ success: false, error: 'Could not save that' });
  }
  if (!data) return res.status(404).json({ success: false, code: 'not_found', error: 'No such action' });
  return res.json({ success: true, already: data.already === true, action: actionOut(data) });
}

async function handler(req, res) {
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.status(200).end();
    return;
  }
  res.setHeader('Access-Control-Allow-Origin', '*');
  // What a moderator reads is never kept by a cache between them and here.
  res.setHeader('Cache-Control', 'no-store');

  if (req.method !== 'GET' && req.method !== 'POST') {
    return res.status(405).json({ success: false, error: 'Method not allowed' });
  }

  try {
    const { frontendSessionStore } = require('../../lib/oauth-storage');
    const { getSupabaseClient } = require('../../lib/supabase');

    const supabase = getSupabaseClient();
    if (!supabase) return notConfigured(res);

    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({ success: false, authenticated: false, error: 'Missing authorization' });
    }
    const validation = await frontendSessionStore.validateWithDetails(authHeader.substring(7));
    if (!validation.userDid) {
      // error set = transient Supabase failure (retry); null = invalid token.
      return res.status(validation.error ? 503 : 401).json({ success: false, authenticated: false });
    }
    if (!isModerator(validation.userDid)) {
      return res.status(403).json({ success: false, code: 'not_moderator', error: 'Not a moderator' });
    }

    if (req.method === 'GET') return await queue(supabase, res);
    return await act(supabase, res, req.body, validation.userDid);
  } catch (error) {
    console.error('❌ [Moderation] Error:', error && error.message);
    res.status(500).json({ success: false, error: 'Could not do that' });
  }
}

module.exports = handler;
module.exports.validateAct = validateAct;
module.exports.actionOut = actionOut;
module.exports.reportOut = reportOut;
module.exports.missing = missing;
module.exports.ACTIONS = ACTIONS;
module.exports.RECORD_TYPES = RECORD_TYPES;
