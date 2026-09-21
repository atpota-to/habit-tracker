import { useEffect, useRef, useState } from 'react'
import PageFrame from './PageFrame.jsx'
import Btn from './mt/Btn.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Sw from './mt/Sw.jsx'
import Empty from './mt/Empty.jsx'
import { useClosePage } from '../hooks/useClosePage.js'
import { useTimerConflicts, resolveTimerConflict, trackerByUri } from '../state/trackerStore.js'
import { formatDuration } from '../utils/duration.js'
import { dayLabel, timeLabel } from '../utils/format.js'

/**
 * Two stops, one session — MULTITRACK §H ("Reconcile timer: two candidate
 * sessions as rows; Keep this one buttons"): the page at /timer/reconcile,
 * opened from the double-stop toast and the solo's "Two stops" row.
 *
 * The running clock is a PDS singleton, so stopping it on two devices writes
 * two sessions sharing its exact `startedAt` with two different stop times.
 * The candidates are rows: tap the one you mean, then the dock's primary
 * keeps it and deletes the rest (the irreversible tap sits under the thumb,
 * named with its object). One conflict at a time, read live from the store,
 * so resolving the last one leaves the page; opened with nothing left to
 * resolve, it says so.
 */
export default function ReconcileTimerSheet() {
  const close = useClosePage('/')
  const conflicts = useTimerConflicts()
  const conflict = conflicts[0] || null
  const tracker = conflict ? trackerByUri(conflict.trackerUri) : null
  const [chosen, setChosen] = useState(null)
  const [busy, setBusy] = useState(false)
  // The choice belongs to the conflict on screen: the next one starts unchosen.
  const picked = conflict ? conflict.sessions.find((s) => s.rkey === chosen) || null : null

  const had = useRef(conflicts.length > 0)
  useEffect(() => {
    if (conflicts.length > 0) had.current = true
    else if (had.current) close()
  }, [conflicts.length, close])

  const keep = async () => {
    if (!conflict || !picked || busy) return
    setBusy(true)
    try {
      const drop = conflict.sessions.filter((s) => s.rkey !== picked.rkey).map((s) => s.rkey)
      await resolveTimerConflict(conflict.trackerUri, drop)
      setChosen(null)
      // The effect above leaves the page once the last conflict clears.
    } finally {
      setBusy(false)
    }
  }

  const foot = conflict ? (
    <>
      <span className="mt-meta mt-dim mt-ellipsis">
        {conflicts.length > 1 ? `${conflicts.length - 1} more after this` : 'The other stop is deleted'}
      </span>
      <Btn onClick={keep} disabled={!picked || busy}>
        {picked ? `Keep the ${timeLabel(picked.endedAt)} stop` : 'Keep the chosen stop'}
      </Btn>
    </>
  ) : null

  return (
    <PageFrame title="Which stop time?" back="Back" onClose={close} foot={foot}>
      {conflict ? (
        <>
          <Section label="The session">
            <Group>
              <Row
                k={
                  <span className="mt-flex mt-gap-2">
                    <Sw label={tracker} size="l" />
                    <span className="mt-ellipsis">{tracker?.value?.name || 'A time track'}</span>
                  </span>
                }
                v={`${dayLabel(conflict.startedAt.slice(0, 10))} · started ${timeLabel(conflict.startedAt)}`}
              />
            </Group>
          </Section>

          <p className="mt-copy mt-dim mt-mt-3">
            This session was stopped on two devices. Keep the stop time you mean — the other is deleted.
          </p>

          <Section label="The candidates">
            <Group>
              {conflict.sessions.map((s) => {
                const on = picked?.rkey === s.rkey
                return (
                  <Row
                    key={s.rkey}
                    k={formatDuration(s.seconds)}
                    v={`stopped ${timeLabel(s.endedAt)}`}
                    t={on ? 'Chosen' : 'Choose'}
                    on={on}
                    onClick={() => setChosen(s.rkey)}
                    ariaLabel={`Choose the ${formatDuration(s.seconds)} session that stopped at ${timeLabel(s.endedAt)}`}
                  />
                )
              })}
            </Group>
          </Section>

          {conflicts.length > 1 ? (
            <p className="mt-copy mt-dim mt-mt-3">{conflicts.length - 1} more to resolve after this.</p>
          ) : null}
        </>
      ) : (
        <Empty
          title="Nothing to reconcile"
          copy="Every session has one stop time. If a clock is stopped on two devices, the two stops are offered here."
          action={<Btn onClick={close}>Back</Btn>}
        />
      )}
    </PageFrame>
  )
}
