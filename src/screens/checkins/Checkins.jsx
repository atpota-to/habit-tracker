// Your check-ins (/check-ins; plan P3.9, not drawn): each one as a D16-style
// row (its name, when it asks in words, how many trackers, paused), New
// check-in (until the lexicon's 32), the one privacy line (anyone can look
// the records up, the times stay on this device: D-1, D-2; while this device
// has reminders on, the times also reach this app's server, so the line
// drops that clause: utils/reminders.js#deviceReminds) and Pause
// check-ins with a date. Reached from You and from a tracker's page ("Asked
// in"). Change the order turns the rows into a list you rearrange with Move
// up and Move down (said aloud, focus kept on the button that moved), which
// is the order the record keeps them in, so Trackers groups by it too.
// Everything here writes through the store's offline-first actions. A
// record that couldn't be read says so, never "No check-ins yet".
import { useId, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { pauseCheckins, reorderCheckins, resumeCheckins, useCheckinConfig, useCheckinsKnown, useTrackers } from '../../state/trackerStore.js'
import { deviceSettingsFor, useCheckinDevice } from '../../state/checkinDevice.js'
import { useSync } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { Button, Empty, Field, IconButton, Icons, List, ListRow, Loading, PrivacyNote, Section, SkeletonRow } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { checkinSetupPath } from '../../app/nav.js'
import { useYouBack } from '../../hooks/useYouBack.js'
import { useLoadRetry } from '../../hooks/useLoadRetry.js'
import { useMinute } from '../../hooks/useMinute.js'
import { PRIVACY_LINE_REMINDING, deviceReminds } from '../../utils/reminders.js'
import { MAX_CHECKINS, PRIVACY_LINE, checkinRow, dayAfter, moveIn, movedWords, pauseEndFor, pauseState, untilWords } from '../../utils/checkinSetup.js'
import s from './Checkins.module.css'

/**
 * The check-ins as rows: links to each one's setup, or, while the order is
 * being changed, static rows with Move up and Move down. A move writes the
 * new order at once (reorderCheckins, offline first), keeps focus on the
 * button that made it and says where the row went.
 */
function CheckinRows({ rows, labelledBy, ordering }) {
  const [said, setSaid] = useState('')
  const refs = useRef(new Map())
  const focusAfter = useRef(null)
  // The store writes the new order a moment later, and moving the row's
  // node takes focus off its button: put it back once the row is in its new
  // place.
  useLayoutEffect(() => {
    const f = focusAfter.current
    if (!f || rows.findIndex((x) => x.id === f.id) !== f.index) return
    focusAfter.current = null
    const el = refs.current.get(f.key)
    if (el && document.activeElement !== el) el.focus({ preventScroll: true })
    el?.closest('li')?.scrollIntoView({ block: 'nearest' })
  })
  const move = (r, dir) => {
    const res = moveIn(rows.map((x) => x.id), r.id, dir)
    if (!res) return
    focusAfter.current = { key: `${r.id}|${dir}`, id: r.id, index: res.index }
    reorderCheckins(res.list)
    setSaid(movedWords(r.title, dir, res.index, res.total))
  }
  const setRef = (key) => (el) => (el ? refs.current.set(key, el) : refs.current.delete(key))
  return (
    <>
      <List labelledBy={labelledBy}>
        {rows.map((r, i) => {
          const subtitle = r.paused ? `Paused · ${r.subtitle}` : r.subtitle
          if (!ordering) return <ListRow key={r.id} title={r.title} subtitle={subtitle} href={checkinSetupPath(r.id)} linkAs={Link} />
          const first = i === 0
          const last = i === rows.length - 1
          return (
            <ListRow
              key={r.id}
              title={r.title}
              subtitle={subtitle}
              trailing={
                <span className={s.moves}>
                  <IconButton
                    ref={setRef(`${r.id}|-1`)}
                    className={s.move}
                    label={`Move ${r.title} up`}
                    icon={<Icons.chevronDown size={20} className={s.up} />}
                    aria-disabled={first || undefined}
                    onClick={() => !first && move(r, -1)}
                  />
                  <IconButton
                    ref={setRef(`${r.id}|1`)}
                    className={s.move}
                    label={`Move ${r.title} down`}
                    icon={<Icons.chevronDown size={20} />}
                    aria-disabled={last || undefined}
                    onClick={() => !last && move(r, 1)}
                  />
                </span>
              }
            />
          )
        })}
      </List>
      <p className="sr" role="status" aria-live="polite">
        {said}
      </p>
    </>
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
  const { online } = useSync()
  const deviceSnap = useCheckinDevice()
  const now = useMinute()
  // Reminders (P6.3; hooks/useReminders.js#useAppReminders keeps them in step):
  // with any on, this app's server holds this device's times for them.
  const privacyLine = deviceReminds(deviceSnap) ? PRIVACY_LINE_REMINDING : PRIVACY_LINE
  // Opened from You or from Settings: the back link names the one it goes to.
  const back = useYouBack('you')
  const titleId = useId()
  const listId = useId()
  const [wantOrdering, setOrdering] = useState(false)

  const byUri = useMemo(() => new Map((trackers || []).map((t) => [t.uri, t])), [trackers])
  const rows = useMemo(
    () => (config?.value?.checkins || []).filter((c) => c && typeof c.id === 'string').map((c) => checkinRow(c, deviceSettingsFor(c.id), byUri)),
    // `deviceSnap` is the snapshot deviceSettingsFor reads.
    [config, byUri, deviceSnap], // eslint-disable-line react-hooks/exhaustive-deps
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
        <PrivacyNote kind="public">{privacyLine}</PrivacyNote>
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
          <PrivacyNote kind="public">{privacyLine}</PrivacyNote>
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
      <div className={s.column}>
        <ScreenHeader title="Check-ins" back={back} titleId={titleId} />
        <ScreenBody>{body}</ScreenBody>
      </div>
    </Screen>
  )
}
