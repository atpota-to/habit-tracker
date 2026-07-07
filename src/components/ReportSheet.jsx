import { useState, useEffect } from 'react'
import Sheet from './Sheet.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { submitReport, REPORT_REASONS, REPORT_DETAILS_MAX, reportingEnabled } from '../services/reportService.js'
import { pushToast } from '../state/toastStore.js'

const SUBJECT_LABEL = { account: 'account', tracker: 'tracker', entry: 'activity', challenge: 'challenge' }

// Report a subject (account / tracker / activity / challenge). Reports are
// PRIVATE — they POST to the BFF backend, never a public PDS record. Reason
// radiogroup + optional note, mirroring the anisota report modal minus the
// Bluesky-labeler machinery (there's a single destination: the app's moderators).
export default function ReportSheet({ open, target, onClose }) {
  const { oauthClient } = useAuth()
  const [reason, setReason] = useState(null)
  const [details, setDetails] = useState('')
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    if (open) {
      setReason(null)
      setDetails('')
      setBusy(false)
    }
  }, [open, target])

  const thing = SUBJECT_LABEL[target?.type] || 'content'
  const canSubmit = !!reason && !busy && reportingEnabled && !!target

  const submit = async () => {
    if (!canSubmit) return
    setBusy(true)
    try {
      await submitReport(oauthClient, target, reason, details)
      pushToast('Report sent. Thank you', 'success')
      onClose?.()
    } catch (e) {
      setBusy(false)
      pushToast(e?.message || 'Couldn’t send this report', 'error')
    }
  }

  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={`Report ${thing}`}
      footer={
        <>
          <button className="btn" onClick={onClose} disabled={busy}>
            Cancel
          </button>
          <button className="btn btn-primary" onClick={submit} disabled={!canSubmit}>
            {busy ? 'Sending…' : 'Send report'}
          </button>
        </>
      }
    >
      <div className="stack" style={{ gap: 14 }}>
        <p className="tiny muted" style={{ margin: 0 }}>
          Your report is private. It goes only to the app’s moderators, never to the person you’re reporting.
        </p>
        {!reportingEnabled && (
          <p className="tiny muted" style={{ margin: 0 }}>
            Reporting isn’t configured in this build yet.
          </p>
        )}

        <div className="stack" style={{ gap: 6 }} role="radiogroup" aria-label="Reason for report">
          {REPORT_REASONS.map((r) => (
            <button
              key={r.value}
              type="button"
              role="radio"
              aria-checked={reason === r.value}
              className={`opt-card${reason === r.value ? ' selected' : ''}`}
              onClick={() => setReason(r.value)}
            >
              <span className="strong">{r.label}</span>
              <span className="tiny muted">{r.help}</span>
            </button>
          ))}
        </div>

        <div className="field">
          <label>Add a note (optional)</label>
          <textarea
            className="input"
            rows={3}
            value={details}
            onChange={(e) => setDetails(e.target.value.slice(0, REPORT_DETAILS_MAX))}
            placeholder="Anything the moderators should know"
          />
          <div className="tiny muted" style={{ textAlign: 'right' }}>
            {details.length}/{REPORT_DETAILS_MAX}
          </div>
        </div>
      </div>
    </Sheet>
  )
}
