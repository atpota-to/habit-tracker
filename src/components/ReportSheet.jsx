import { useState, useEffect } from 'react'
import Sheet from './mt/Sheet.jsx'
import { Section } from './mt/Row.jsx'
import Words from './mt/Words.jsx'
import Btn from './mt/Btn.jsx'
import Field, { TextArea } from './mt/Field.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { submitReport, REPORT_REASONS, REPORT_DETAILS_MAX, reportingEnabled } from '../services/reportService.js'
import { pushToast } from '../state/toastStore.js'

const SUBJECT_LABEL = {
  account: 'account',
  tracker: 'track',
  entry: 'mark',
  challenge: 'league',
}

const REASON_WORDS = REPORT_REASONS.map((r) => ({
  id: r.value,
  label: r.label,
}))
const REASON_HELP = Object.fromEntries(REPORT_REASONS.map((r) => [r.value, r.help]))

// Report a subject (account / track / mark / league). Reports are PRIVATE:
// they POST to the BFF backend, never a public PDS record.
//
// MULTITRACK: the taxonomy is a wrapping row of words with the chosen one
// underlined (§C.5 — an enum is never a select), the chosen reason's help
// sentence under it, then one note box. The send verb carries its object and
// sits in the foot, at the thumb.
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
      scrim={false}
      left={
        <button type="button" className="mt-s mt-dim" onClick={onClose}>
          Cancel
        </button>
      }
      foot={
        <>
          {/* The one way out is the head's Cancel; the foot carries the verb
              and its object, at the thumb. */}
          <span />
          <Btn onClick={submit} disabled={!canSubmit}>
            {busy ? 'Sending…' : 'Send report'}
          </Btn>
        </>
      }
    >
      <p className="mt-copy mt-dim mt-mt-3">
        Your report is private. It goes only to this app’s moderators, never to the person you’re reporting.
      </p>

      {!reportingEnabled ? (
        <p className="mt-copy mt-neg mt-mt-2" role="alert">
          Reporting isn’t configured in this build yet.
        </p>
      ) : null}

      <Section label="Reason">
        <Words value={reason} onChange={setReason} options={REASON_WORDS} ariaLabel="Reason for report" />
        {reason ? <div className="mt-note">{REASON_HELP[reason]}</div> : null}
      </Section>

      <Section label="Note">
        <Field k="What happened" note={`${details.length}/${REPORT_DETAILS_MAX}`} top>
          <TextArea
            value={details}
            onChange={(v) => setDetails(v.slice(0, REPORT_DETAILS_MAX))}
            rows={4}
            maxLength={REPORT_DETAILS_MAX}
            placeholder="Anything the moderators should know"
          />
        </Field>
      </Section>
    </Sheet>
  )
}
