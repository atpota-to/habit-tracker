// Do it again (D-65): a challenge that has ended, started once more with the
// same setup, from its page's foot. A new record of your own, whoever made the
// last one: its name and dates are asked for (as long again, whole weeks or
// months where those are what count), the rest is carried over, and who it is
// for is said. Taking part counts it with the tracker that counted the last
// one where it still can, else another of yours that can, else a new one.
//
// It is written through the store's offline-first actions, and its page opens,
// where Invite is.
import { useEffect, useMemo, useRef, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { Button, Checkbox, Field, PrivacyNote, ResponsiveSheet } from '../../ui'
import { challengePath } from '../../app/nav.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { substrateOf } from '../../constants/kinds.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useMinute } from '../../hooks/useMinute.js'
import { createChallenge, joinChallenge, joinChallengeByClone, spaceOf, useTrackers } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { againDates, againFields, againProblem, againTracker, againWho } from '../../utils/challengeAgain.js'
import { whatWords } from '../../utils/groups.js'
import { trackersFullWords } from '../../utils/limits.js'
import { splitAtUri } from '../../utils/permalinks.js'
import s from './Challenge.module.css'

export default function AgainSheet({ open, onClose, challenge, tracker = null }) {
  const navigate = useNavigate()
  const now = useMinute()
  const { session } = useAuth()
  const { trackers, room } = useTrackers()
  const v = challenge.value || {}
  const space = spaceOf(challenge) || null
  const myDid = session?.did || null
  const [name, setName] = useState('')
  const [dates, setDates] = useState({ start: '', end: '' })
  const [takePart, setTakePart] = useState(true)
  const [tried, setTried] = useState(false)
  const [busy, setBusy] = useState(false)
  const refs = { name: useRef(null), start: useRef(null), end: useRef(null) }
  useEffect(() => {
    if (!open) return
    setName(v.name || '')
    setDates(againDates(v, now))
    setTakePart(true)
    setTried(false)
    setBusy(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open])

  const counts = useMemo(() => againTracker(challenge, trackers, { spaceOf, last: tracker }), [challenge, trackers, tracker])
  // None of yours can count it, and there is no room for a new one (D-43).
  const full = !counts && room.trackers === 0 ? trackersFullWords(room) : ''
  const problem = againProblem(v, { name, ...dates, now })
  const errorOf = (field) => (tried && problem?.field === field ? problem.message : undefined)
  const setDate = (key) => (e) => setDates((d) => ({ ...d, [key]: e.target.value }))

  const start = async (e) => {
    e?.preventDefault?.()
    if (busy) return
    if (problem) {
      setTried(true)
      refs[problem.field]?.current?.focus()
      return
    }
    setBusy(true)
    try {
      const made = await createChallenge(againFields(v, { name, ...dates, space: !!space, myDid, makerDid: splitAtUri(challenge.uri)?.did || null }), { space })
      if (!made) return
      const displayName = session?.displayName || undefined
      if (takePart && !full) {
        if (counts) await joinChallenge({ challengeUri: made.uri, trackerUri: counts.uri, substrate: substrateOf(counts), joinedVia: 'bind', displayName })
        else await joinChallengeByClone(made, displayName)
      }
      pushToast(`${made.value.name} is ready.`)
      onClose?.()
      navigate(challengePath(made.uri))
    } finally {
      setBusy(false)
    }
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Do it again"
      description={`${whatWords(v)}, set up the same way. ${againWho(v, { space: !!space, myDid })}`}
      showClose={false}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full onClick={start} busy={busy} busyLabel="Starting">
            Start it
          </Button>
        </>
      }
    >
      <form className={s.sheetBody} onSubmit={start} noValidate>
        <Field ref={refs.name} label="Name" value={name} maxLength={200} onChange={(e) => setName(e.target.value)} error={errorOf('name')} />
        <div className={s.dates}>
          <Field ref={refs.start} label="Starts" type="date" value={dates.start} onChange={setDate('start')} error={errorOf('start')} />
          <Field ref={refs.end} label="Ends" type="date" value={dates.end} min={dates.start || undefined} onChange={setDate('end')} error={errorOf('end')} />
        </div>
        <Checkbox
          label={counts ? `Take part with ${counts.value?.name || 'your tracker'}` : 'Take part with a new tracker for it'}
          description={full || undefined}
          checked={takePart && !full}
          disabled={!!full}
          onChange={(e) => setTakePart(e.target.checked)}
        />
        <PrivacyNote kind={space ? 'space' : 'public'} notEncrypted={space ? SPACE_COPY.notEncrypted : undefined}>
          {space ? 'Only members can open a group.' : 'The challenge, its board and who joined are public.'}
        </PrivacyNote>
      </form>
    </ResponsiveSheet>
  )
}
