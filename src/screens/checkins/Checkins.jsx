// Your check-ins (/check-ins; plan P3.9, not drawn): each one as a D16-style
// row (its name, when it asks in words, how many trackers, paused), New
// check-in (until the lexicon's 32), the one privacy line (a public
// check-in's records are public, the times aren't: D-1, D-2, D-50) and Pause
// check-ins with a date. Reached from You and from a tracker's page ("Asked
// in"). Change the order turns the rows into a list you rearrange with Move
// up and Move down (said aloud, focus kept on the button that moved), which
// is the order the record keeps them in, so Trackers groups by it too.
// Everything here writes through the store's offline-first actions. A
// record that couldn't be read says so, never "No check-ins yet".
import { useId, useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import { pauseCheckins, reorderCheckins, resumeCheckins, useCheckinConfig, useCheckinsKnown, useTrackers } from '../../state/trackerStore.js'
import { deviceSettingsFor, useCheckinDevice } from '../../state/checkinDevice.js'
import { useOnline } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { Button, Empty, Field, Icons, List, ListRow, Loading, PrivacyNote, Section, SkeletonRow, SubColumn } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { checkinSetupPath } from '../../app/nav.js'
import { useYouBack } from '../../hooks/useYouBack.js'
import { useLoadRetry } from '../../hooks/useLoadRetry.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useReader } from '../../hooks/useReader.js'
import { MAX_CHECKINS, PRIVACY_LINE, checkinRow, dayAfter, listPrivacyLine, movedWords, pauseEndFor, pauseState, untilWords } from '../../utils/checkinSetup.js'
import OrderList from '../shared/OrderList.jsx'
import s from './Checkins.module.css'

/**
 * The check-ins as rows: links to each one's setup, or, while the order is
 * being changed, OrderList's (a move writes the new order at once, offline
 * first).
 */
function CheckinRows({ rows, labelledBy, ordering }) {
  const lines = rows.map((r) => ({ ...r, subtitle: r.paused ? `Paused · ${r.subtitle}` : r.subtitle }))
  if (ordering) return <OrderList rows={lines} labelledBy={labelledBy} onMove={(id, dir, ids) => reorderCheckins(ids)} words={movedWords} />
  return (
    <List labelledBy={labelledBy}>
      {lines.map((r) => (
        <ListRow key={r.id} title={r.title} subtitle={r.subtitle} href={checkinSetupPath(r.id)} linkAs={Link} />
      ))}
    </List>
  )
}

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
  const online = useOnline()
  const deviceSnap = useCheckinDevice()
  const now = useMinute()
  // Opened from Settings or Home: the back link names the one it goes to.
  const back = useYouBack('settings')
  const titleId = useId()
  const listId = useId()
  const [wantOrdering, setOrdering] = useState(false)

  const reader = useReader()
  const byUri = useMemo(() => new Map((trackers || []).map((t) => [t.uri, t])), [trackers])
  const rows = useMemo(
    () => (config?.value?.checkins || []).filter((c) => c && typeof c.id === 'string').map((c) => checkinRow(c, deviceSettingsFor(c.id), byUri)),
    // `deviceSnap` is the snapshot deviceSettingsFor reads.
    [config, byUri, deviceSnap, reader], // eslint-disable-line react-hooks/exhaustive-deps
  )
  // Reordering needs two: if a sync leaves one (deleted on another device),
  // the list leaves the mode and New check-in comes back.
  const ordering = wantOrdering && rows.length > 1
  if (wantOrdering && rows.length <= 1) setOrdering(false)
  // Not known: the read is still out, or it failed (a load that came back,
  // or being offline, where none will). Known and null: there are none.
  // Said by its card (the app's toast for a failed first load stands aside
  // while it is up), whose Try again stays, busy, while it loads again.
  const settled = !!settledAt || online === false
  const unloaded = !config && !known && settled
  const loading = !config && !known && !unloaded
  const again = useLoadRetry('checkins', unloaded)
  const line = listPrivacyLine(config?.value?.checkins)
  const newButton = (
    <Button icon={<Icons.plus size={20} />} href={checkinSetupPath('new')} linkAs={Link}>
      New check-in
    </Button>
  )

  let body
  if (unloaded) {
    body = (
      <Empty
        key={again.attempt}
        title="Your check-ins haven’t loaded yet"
        icon={<Icons.alert size={22} />}
        live
        action={
          online === false ? undefined : (
            <Button ref={again.ref} variant="secondary" size="sm" onClick={again.retry} busy={again.busy} busyLabel="Loading">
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
            <CheckinRows rows={rows} labelledBy={listId} ordering={ordering} />
          </div>
          {line && <PrivacyNote kind="public">{line}</PrivacyNote>}
        </div>
        {rows.length >= MAX_CHECKINS && <p className={s.line}>You have {MAX_CHECKINS} check-ins, the most there can be. Delete one to make another.</p>}
        {(rows.length < MAX_CHECKINS || rows.length > 1) && (
          <div className={s.actions}>
            {rows.length < MAX_CHECKINS && !ordering && newButton}
            {rows.length > 1 && (
              <Button variant={ordering ? 'primary' : 'secondary'} onClick={() => setOrdering(!ordering)}>
                {ordering ? 'Done' : 'Change the order'}
              </Button>
            )}
          </div>
        )}
        <PauseAll config={config} now={now} />
      </div>
    )
  }

  return (
    <Screen name="checkins" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader title="Check-ins" back={back} titleId={titleId} />
        <ScreenBody>{body}</ScreenBody>
      </SubColumn>
    </Screen>
  )
}
