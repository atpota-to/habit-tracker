// Your check-ins (/check-ins; plan P3.9, not drawn): each one as a D16-style
// row (its name, when it asks in words, how many trackers, paused), New
// check-in (until the lexicon's 32), the one privacy line (anyone can look
// the records up, the times stay on this device: D-1, D-2) and Pause
// check-ins with a date. Reached from You and from a tracker's page ("Asked
// in"). Everything here writes through the store's offline-first actions. A
// record that couldn't be read says so, never "No check-ins yet".
import { useId, useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import { pauseCheckins, refresh, resumeCheckins, useCheckinConfig, useCheckinsKnown, useTrackers } from '../../state/trackerStore.js'
import { deviceSettingsFor, useCheckinDevice } from '../../state/checkinDevice.js'
import { useSync } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { Button, Empty, Field, Icons, List, ListRow, Loading, PrivacyNote, Section, SkeletonRow } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { YOU_PATH, checkinSetupPath, useBack } from '../../app/nav.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useReminderSync } from '../../hooks/useReminders.js'
import { MAX_CHECKINS, PRIVACY_LINE, checkinRow, dayAfter, pauseEndFor, pauseState, untilWords } from '../../utils/checkinSetup.js'
import s from './Checkins.module.css'

function PauseAll({ config, now }) {
  const { paused, until } = pauseState(config, now)
  const [day, setDay] = useState(() => dayAfter(now, 7))
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const min = dayAfter(now, 1)

  const pause = async () => {
    const end = pauseEndFor(day)
    if (!end || day < min) {
      setError('Pick a day after today.')
      return
    }
    setError('')
    setBusy(true)
    try {
      const res = await pauseCheckins(end)
      if (res?.ok) pushToast(`Check-ins are paused until ${untilWords(end, now)}.`)
    } finally {
      setBusy(false)
    }
  }
  const resume = async () => {
    setBusy(true)
    try {
      await resumeCheckins()
      pushToast('Check-ins are back on.')
    } finally {
      setBusy(false)
    }
  }

  return (
    <Section title="Pause check-ins" className={s.panel}>
      {paused ? (
        <div className={s.tight}>
          <p className={s.line}>All of them are paused until {untilWords(until, now)}.</p>
          <div className={s.actions}>
            <Button variant="secondary" size="sm" onClick={resume} busy={busy} busyLabel="Resuming">
              Resume now
            </Button>
          </div>
        </div>
      ) : (
        <div className={s.pauseRow}>
          <Field
            className={s.pauseDate}
            type="date"
            label="Until"
            value={day}
            min={min}
            onChange={(e) => {
              setDay(e.target.value)
              setError('')
            }}
            error={error || undefined}
            hint="They come back that day. Paused days don’t count against a streak."
          />
          <Button className={s.pauseGo} variant="secondary" onClick={pause} busy={busy} busyLabel="Pausing">
            Pause all
          </Button>
        </div>
      )}
    </Section>
  )
}

export default function Checkins() {
  const config = useCheckinConfig()
  const known = useCheckinsKnown()
  const { trackers, settledAt } = useTrackers()
  const { online } = useSync()
  const [retrying, setRetrying] = useState(false)
  const deviceSnap = useCheckinDevice()
  const now = useMinute()
  // Reminders (P6.3): re-send what changed for the check-ins this device reminds about.
  useReminderSync({ checkins: config?.value?.checkins, known, deviceSnap })
  const back = useBack(YOU_PATH, 'You')
  const titleId = useId()
  const listId = useId()

  const byUri = useMemo(() => new Map((trackers || []).map((t) => [t.uri, t])), [trackers])
  const rows = useMemo(
    () => (config?.value?.checkins || []).filter((c) => c && typeof c.id === 'string').map((c) => checkinRow(c, deviceSettingsFor(c.id), byUri)),
    // `deviceSnap` is the snapshot deviceSettingsFor reads.
    [config, byUri, deviceSnap], // eslint-disable-line react-hooks/exhaustive-deps
  )
  // Not known: the read is still out, or it failed (a load that came back,
  // or being offline, where none will). Known and null: there are none.
  const settled = !!settledAt || online === false
  const unloaded = !config && !known && settled && !retrying
  const loading = !config && !known && !unloaded
  const retry = async () => {
    setRetrying(true)
    try {
      await refresh()
    } finally {
      setRetrying(false)
    }
  }
  const newButton = (
    <Button icon={<Icons.plus size={20} />} href={checkinSetupPath('new')} linkAs={Link}>
      New check-in
    </Button>
  )

  let body
  if (unloaded) {
    body = (
      <Empty
        title="Your check-ins haven’t loaded yet"
        icon={<Icons.alert size={22} />}
        live
        action={
          online === false ? undefined : (
            <Button variant="secondary" size="sm" onClick={retry}>
              Try again
            </Button>
          )
        }
      >
        {online === false ? 'You’re offline, so this device can’t read them yet.' : 'This device couldn’t read them just now.'}
      </Empty>
    )
  } else if (loading) {
    body = (
      <Loading label="Loading your check-ins">
        <SkeletonRow />
        <SkeletonRow />
      </Loading>
    )
  } else if (!rows.length) {
    body = (
      <div className={s.stack}>
        <Empty title="No check-ins yet" icon={<Icons.calendar size={22} />} action={newButton}>
          A check-in asks about a few trackers, one card at a time. Without one, you log everything from Trackers.
        </Empty>
        <PrivacyNote kind="public">{PRIVACY_LINE}</PrivacyNote>
      </div>
    )
  } else {
    body = (
      <div className={s.stack}>
        <div className={s.tight}>
          <h2 id={listId} className="sr">
            Your check-ins
          </h2>
          <div className={`${s.panel} ${s.list}`}>
            <List labelledBy={listId}>
              {rows.map((r) => (
                <ListRow key={r.id} title={r.title} subtitle={r.paused ? `Paused · ${r.subtitle}` : r.subtitle} href={checkinSetupPath(r.id)} linkAs={Link} />
              ))}
            </List>
          </div>
          <PrivacyNote kind="public">{PRIVACY_LINE}</PrivacyNote>
        </div>
        {rows.length >= MAX_CHECKINS ? (
          <p className={s.line}>You have {MAX_CHECKINS} check-ins, the most there can be. Delete one to make another.</p>
        ) : (
          <div className={s.actions}>{newButton}</div>
        )}
        <PauseAll config={config} now={now} />
      </div>
    )
  }

  return (
    <Screen name="checkins" labelledBy={titleId}>
      <div className={s.column}>
        <ScreenHeader title="Check-ins" back={back} titleId={titleId} />
        <ScreenBody>{body}</ScreenBody>
      </div>
    </Screen>
  )
}
