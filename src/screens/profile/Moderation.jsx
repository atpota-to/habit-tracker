// Block and report, from a profile's More menu and a feed card's (D15, DD5;
// data-map §2.15, §3.10, §6.10). The full moderation surfaces (who can like
// and reply, the blocked list's own page, reporting a tracker or a
// challenge) are P6.12; this is the part a person's page needs now.
//
//   const mod = useModeration()
//   items: [{ label: 'Block', onSelect: () => mod.block(person) }, …]
//   {mod.dialogs}
//
// - Block asks first (it also unfollows, and they aren't told), writes
//   through the offline-first store (`blockUser`) and offers Undo, which
//   puts the follow back too when there was one.
// - Report takes an account, a check-in (an entry) or a tracker (Discover).
// - Report is private: it goes to the app's backend, never to a public
//   record, and the person isn't told (services/reportService). It needs a
//   connection and says so offline; without a backend the menu leaves it out
//   (`canReport`).
import { useState } from 'react'
import { Button, ChoiceCard, ChoiceGroup, PrivacyNote, ResponsiveSheet, TextArea } from '../../ui'
import { blockUser, followUser, isFollowing, unblockUser } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useSync } from '../../state/syncStore.js'
import { useAuth } from '../../hooks/useAuth.js'
import { REPORT_DETAILS_MAX, REPORT_REASONS, reportingEnabled, submitReport } from '../../services/reportService.js'
import s from './Profile.module.css'

/** "@miraokafor.bsky.social", else their name, else "this account" (never a placeholder name). */
export function whoWords(person) {
  if (person?.handle) return `@${String(person.handle).replace(/^@/, '')}`
  return person?.name || 'this account'
}

/** Block someone, and Undo that also restores a follow the block dropped. */
export function blockWithUndo(person) {
  const did = person?.did
  if (!did) return
  const wasFollowing = isFollowing(did)
  const done = blockUser(did)
  pushToast(`Blocked ${whoWords(person)}`, 'info', 5000, {
    label: 'Undo',
    onAction: async () => {
      // The block writes, then drops the follow: let it finish first, so
      // the follow put back here is the last word.
      await done?.catch?.(() => {})
      await unblockUser(did)
      if (wasFollowing) await followUser(did)
    },
  })
}

export const canReport = reportingEnabled

function BlockDialog({ open, person, onClose }) {
  const who = whoWords(person)
  const confirm = () => {
    onClose()
    blockWithUndo(person)
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={`Block ${who}?`}
      description="You won’t see each other’s check-ins, likes or replies here, and you’ll stop following them. They aren’t told."
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full onClick={confirm}>
            Block
          </Button>
        </>
      }
    />
  )
}

export function ReportDialog({ open, target, onClose }) {
  const { oauthClient } = useAuth()
  const { online } = useSync()
  const [reason, setReason] = useState('')
  const [details, setDetails] = useState('')
  const [busy, setBusy] = useState(false)
  const offline = online === false
  const what = target.type === 'entry' ? 'this check-in' : target.type === 'tracker' ? `“${target.trackerName || 'this tracker'}”` : whoWords(target)
  const send = async () => {
    if (busy || offline) return
    if (!reason) {
      pushToast('Choose a reason first', 'info', 3000)
      return
    }
    setBusy(true)
    try {
      const subject =
        target.type === 'entry' || target.type === 'tracker'
          ? { type: target.type, uri: target.uri, did: target.did, collection: target.collection }
          : { type: 'account', did: target.did }
      await submitReport(oauthClient, subject, reason, details.trim())
      onClose()
      pushToast('Report sent. Thank you.', 'success', 3500)
    } catch {
      pushToast('Couldn’t send the report. Try again.', 'error', 4000)
    } finally {
      setBusy(false)
    }
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={`Report ${what}`}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full busy={busy} busyLabel="Sending" disabled={offline} onClick={send}>
            Send report
          </Button>
        </>
      }
    >
      <div className={s.dialogBody}>
        <ChoiceGroup legend="What’s wrong?" value={reason} onChange={setReason}>
          {REPORT_REASONS.map((r) => (
            <ChoiceCard key={r.value} value={r.value} title={r.label} description={r.help} />
          ))}
        </ChoiceGroup>
        <TextArea label="Anything else" note="Optional" rows={3} maxLength={REPORT_DETAILS_MAX} value={details} onChange={(e) => setDetails(e.target.value)} />
        <PrivacyNote kind="off-profile">
          {offline ? 'Reporting needs a connection. Try again when you’re back online.' : 'Reports go to the app’s moderators, not to a public record. They aren’t told who reported them.'}
        </PrivacyNote>
      </div>
    </ResponsiveSheet>
  )
}

/** Block and report for any screen that shows a person. */
export function useModeration() {
  // The last one asked for stays mounted after it closes, so the sheet can
  // play its exit and hand focus back to the menu that opened it.
  const [state, setState] = useState({ kind: null, target: null, open: false, n: 0 })
  const close = () => setState((x) => ({ ...x, open: false }))
  const show = (kind, target) => setState((x) => ({ kind, target, open: true, n: x.n + 1 }))
  return {
    block: (person) => person?.did && show('block', person),
    report: (target) => target?.did && show('report', target),
    dialogs:
      state.kind === 'block' ? (
        <BlockDialog key={state.n} open={state.open} person={state.target} onClose={close} />
      ) : state.kind === 'report' ? (
        <ReportDialog key={state.n} open={state.open} target={state.target} onClose={close} />
      ) : null,
  }
}

export default useModeration
