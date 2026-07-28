import { useState, useEffect } from 'react'
import Sheet from './Sheet.jsx'
import Section from './grain/Section.jsx'
import OptionList from './grain/OptionList.jsx'
import { TextField } from './grain/Field.jsx'
import Btn from './grain/Btn.jsx'
import Banner from './grain/Banner.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { submitReport, REPORT_REASONS, REPORT_DETAILS_MAX, reportingEnabled } from '../services/reportService.js'
import { pushToast } from '../state/toastStore.js'

const SUBJECT_LABEL = { account: 'account', tracker: 'tracker', entry: 'activity', challenge: 'challenge' }

const REASON_OPTIONS = REPORT_REASONS.map((r) => ({ value: r.value, label: r.label, sub: r.help }))

// Report a subject (account / tracker / activity / challenge). Reports are
// PRIVATE — they POST to the BFF backend, never a public PDS record. A run of
// reason rows plus an optional note; the send control lives in the footer, at
// the thumb.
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
          <Btn onClick={onClose} disabled={busy}>
            Cancel
          </Btn>
          <Btn variant="primary" block onClick={submit} disabled={!canSubmit} loading={busy}>
            {busy ? 'Sending…' : 'Send report'}
          </Btn>
        </>
      }
    >
      <p className="g-lede g-mt-3">
        Your report is private. It goes only to the app’s moderators, never to the person you’re reporting.
      </p>

      {!reportingEnabled && (
        <Banner className="g-mt-3">Reporting isn’t configured in this build yet.</Banner>
      )}

      <Section label="Reason">
        <OptionList value={reason} onChange={setReason} options={REASON_OPTIONS} ariaLabel="Reason for report" />
      </Section>

      <Section label="Note">
        <TextField
          value={details}
          onChange={(v) => setDetails(v.slice(0, REPORT_DETAILS_MAX))}
          multiline
          rows={3}
          maxLength={REPORT_DETAILS_MAX}
          placeholder="Anything the moderators should know"
          hint={`${details.length}/${REPORT_DETAILS_MAX}`}
        />
      </Section>
    </Sheet>
  )
}
