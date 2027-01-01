// Community-guideline reporting. Reports are PRIVATE: unlike every other
// record in this app they are NOT written to the user's PDS (world-readable on
// the firehose) but POSTed to the BFF backend, which stores them in a
// service-role-only Supabase table only the app's moderators can read (see
// backend/api/moderation/report.js and sql/021_moderation.sql). The reported
// person is never told.
//
// Mirrors supporterService's use of the BFF: read the same session token the
// OAuth client already holds and send it as a Bearer header.
//
// The one report sheet (screens/moderation/ReportSheet.jsx, opened with
// app/overlays.js#openReport) is the only caller; utils/moderation.js builds
// the subject and the words.

const BACKEND_URL = (import.meta.env.VITE_BACKEND_URL || '').replace(/\/+$/, '')

// Whether reporting is wired up at all (needs a backend to POST to). The
// backend can still say it has nowhere to keep reports (no Supabase): then
// submitReport throws with `code: 'not_configured'`.
export const reportingEnabled = !!BACKEND_URL

// The reason taxonomy shown in the report sheet. Plain string values (NOT the
// com.atproto.moderation.defs#reason* NSIDs): these go to our own private queue,
// not a Bluesky labeler. Kept in parity with the backend's REASONS and the sql.
export const REPORT_REASONS = [
  { value: 'spam', label: 'Spam', help: 'Ads, scams or the same thing over and over' },
  { value: 'harassment', label: 'Harassment', help: 'Aimed at someone, or abusive' },
  { value: 'inappropriate', label: 'Inappropriate', help: 'Something that doesn’t belong here' },
  { value: 'misleading', label: 'Misleading', help: 'Pretending to be someone else, or false claims' },
  { value: 'other', label: 'Something else', help: 'Tell us what in the note, if you can' },
]

export const REPORT_DETAILS_MAX = 1000

// The record word for a subject's type (pinned by check-social-models).
// Unknown types read as "content". The report sheet's own words (a title for
// every type, "comment" included) are utils/moderation.js#reportTitle.
export const SUBJECT_LABEL = {
  account: 'account',
  tracker: 'tracker',
  entry: 'entry',
  challenge: 'challenge',
}

/** The subject word for a report target's `type` (see `SUBJECT_LABEL`). */
export function subjectLabel(type) {
  return SUBJECT_LABEL[type] || 'content'
}

// Submit a report. `subject` is
//   { type: 'account', did }                                       an account
//   { type: 'tracker'|'entry'|'comment'|'challenge', uri, did, collection }   content
// (utils/moderation.js#reportSubject builds it). Throws on failure so the
// caller can say so: the error carries `status` (the HTTP status, absent when
// the request never got an answer) and `code` ('not_configured' when there is
// nowhere to keep reports, from the backend or from a missing backend URL;
// 'rate_limited' with a 429 when one account sends too many in an hour).
// Who reports comes from the session on the backend alone: the body names
// no reporter.
export async function submitReport(oauthClient, subject, reason, details = '') {
  if (!BACKEND_URL) {
    const err = new Error('Reporting is not configured.')
    err.code = 'not_configured'
    throw err
  }
  await oauthClient?.settled?.() // a launch may still be asking about the session
  const token = oauthClient?.sessionToken
  if (!token) {
    const err = new Error('You must be signed in to report.')
    err.status = 401
    throw err
  }

  const body = {
    subjectType: subject?.type,
    reason,
    subjectUri: subject?.uri || null,
    subjectDid: subject?.did || null,
    subjectCollection: subject?.collection || null,
    details: details ? String(details).slice(0, REPORT_DETAILS_MAX) : null,
  }

  const res = await fetch(`${BACKEND_URL}/moderation/report`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  })
  const data = await res.json().catch(() => ({}))
  if (!res.ok || data?.success === false) {
    const err = new Error(data?.error || `Report failed (${res.status})`)
    err.status = res.status
    if (data?.code) err.code = data.code
    throw err
  }
  return data.report
}
