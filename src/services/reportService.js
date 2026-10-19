// Community-guideline reporting. Reports are PRIVATE — unlike every other record
// in this app they are NOT written to the user's PDS (world-readable on the
// firehose) but POSTed to the BFF backend, which stores them in a service-role-
// only Supabase table only the app owner can read (see
// backend/api/moderation/report.js + sql/020_moderation.sql).
//
// Mirrors supporterService's use of the BFF: read the same session token the
// OAuth client already holds and send it as a Bearer header.

const BACKEND_URL = (import.meta.env.VITE_BACKEND_URL || '').replace(/\/+$/, '')

// Whether reporting is wired up at all (needs a backend to POST to).
export const reportingEnabled = !!BACKEND_URL

// The reason taxonomy shown in the report sheet. Plain string values (NOT the
// com.atproto.moderation.defs#reason* NSIDs) — these go to our own private queue,
// not a Bluesky labeler. Kept in parity with backend REASONS + sql copy.
export const REPORT_REASONS = [
  { value: 'spam', label: 'Spam', help: 'Unsolicited or repetitive activity' },
  { value: 'harassment', label: 'Harassment', help: 'Targeted or abusive behavior' },
  { value: 'inappropriate', label: 'Inappropriate content', help: "Content that doesn't belong here" },
  { value: 'misleading', label: 'Misleading', help: 'Impersonation, scams, or false claims' },
  { value: 'other', label: 'Something else', help: "A concern that doesn't fit the others" },
]

export const REPORT_DETAILS_MAX = 1000

// The word a report or moderation screen uses for its subject's type, as in
// "Report this tracker". Unknown types read as "content".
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
//   { type:'account', did }                         — report an account
//   { type:'tracker'|'entry'|'challenge', uri, did, collection } — report content
// Throws on failure so the caller can toast.
export async function submitReport(oauthClient, subject, reason, details = '') {
  if (!BACKEND_URL) throw new Error('Reporting is not configured.')
  const token = oauthClient?.sessionToken
  if (!token) throw new Error('You must be signed in to report.')

  const body = {
    subjectType: subject?.type,
    reason,
    subjectUri: subject?.uri || null,
    subjectDid: subject?.did || null,
    subjectCollection: subject?.collection || null,
    details: details ? String(details).slice(0, REPORT_DETAILS_MAX) : null,
    reporterHandle: oauthClient?.session?.handle || null,
  }

  const res = await fetch(`${BACKEND_URL}/moderation/report`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  })
  const data = await res.json().catch(() => ({}))
  if (!res.ok || data?.success === false) {
    throw new Error(data?.error || `Report failed (${res.status})`)
  }
  return data.report
}
