import { useState } from 'react'
import { useLocation } from 'react-router-dom'
import PageFrame from './PageFrame.jsx'
import { Section } from './mt/Row.jsx'
import Words from './mt/Words.jsx'
import Btn from './mt/Btn.jsx'
import Empty from './mt/Empty.jsx'
import Field, { TextArea } from './mt/Field.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useClosePage } from '../hooks/useClosePage.js'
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
// sits in the dock's action row, at the thumb.
//
// The page at /report (uiStore.openReport). The target rides history.state as
// the `hint` (the same shape openModeration takes); opened cold, without one,
// there is nothing to report and the page says so.
export default function ReportSheet() {
  const close = useClosePage('/')
  const { state } = useLocation()
  const target = state?.hint?.target || null
  const { oauthClient } = useAuth()
  const [reason, setReason] = useState(null)
  const [details, setDetails] = useState('')
  const [busy, setBusy] = useState(false)

  const thing = SUBJECT_LABEL[target?.type] || 'content'
  const canSubmit = !!reason && !busy && reportingEnabled && !!target

  const submit = async () => {
    if (!canSubmit) return
    setBusy(true)
    try {
      await submitReport(oauthClient, target, reason, details)
      pushToast('Report sent. Thank you', 'success')
      close()
    } catch (e) {
      setBusy(false)
      pushToast(e?.message || 'Couldn’t send this report', 'error')
    }
  }

  if (!target) {
    return (
      <PageFrame title="Report" onClose={close}>
        <Empty
          title="Nothing to report"
          copy="Report from a profile, a mark, a track or a league — opening it there brings the thing with it."
          action={<Btn onClick={close}>Back</Btn>}
        />
      </PageFrame>
    )
  }

  return (
    <PageFrame
      title={`Report ${thing}`}
      left={
        <button type="button" className="mt-s mt-dim" onClick={close}>
          Cancel
        </button>
      }
      onClose={close}
      foot={
        <>
          {/* The one way out is the bar's Cancel; the action row carries the
              verb and its object, at the thumb. */}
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
    </PageFrame>
  )
}
