import { useEffect, useMemo, useState } from 'react'
import Sheet from './mt/Sheet.jsx'
import BackLink from './mt/BackLink.jsx'
import Btn from './mt/Btn.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import SoloHead from './solo/SoloHead.jsx'
import SoloBody from './solo/SoloBody.jsx'
import SoloFoot from './solo/SoloFoot.jsx'
import SheetScreenControls from './SheetScreenControls.jsx'
import { TrackerSettings, configLine, specItems } from './TrackerSettings.jsx'
import { substrateOf } from '../constants/kinds.js'
import { hasConnection } from '../utils/connection.js'
import { soloKind } from '../utils/soloView.js'
import { useTrackers } from '../state/trackerStore.js'
import { useScreen, exitFocus } from '../state/screenStore.js'
import { useWakeLock } from '../hooks/useWakeLock.js'

export { TrackerSettings, configLine, specItems }

/**
 * The SOLO — one track, read and written on one screen (MULTITRACK §G).
 *
 * On a phone it is a sheet (the record permalink in overlay mode); on desktop
 * the same three parts render as a page in `RecordView`. The head reads
 * "‹ Tracks" and "SOLO · <KIND>", with the boxed Settings word at the right
 * (the two screen words instead on a TIME solo, where a clock runs); the
 * body is the substrate's own reading; the foot is the ONE place to write.
 *
 * The last row of every solo is "Settings ›", which swaps the body for
 * `TrackerSettings` behind a "‹ Back" head. Nothing about a track is gated:
 * the settings screen holds every option it has, locks printed as a word with
 * the reason (rule 5).
 */
export default function TrackerDetailSheet({ open, uri, onClose }) {
  const { trackers, entriesByTracker } = useTrackers()
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const entries = tracker ? entriesByTracker[tracker.uri] || [] : []
  const [confirm, setConfirm] = useState(false)
  const [view, setView] = useState('data') // 'data' | 'settings'

  // Keep the screen awake while this sheet is open and keep-awake (or focus) is on.
  const { keepAwake, focus } = useScreen()
  useWakeLock(open && (keepAwake || focus))
  // Leave focus mode when the sheet closes so the chrome comes back.
  useEffect(() => {
    if (!open) exitFocus()
  }, [open])
  useEffect(() => {
    setConfirm(false)
    setView('data')
  }, [uri])

  const settings = view === 'settings'
  const substrate = tracker ? substrateOf(tracker) : null
  const archived = !!tracker?.value?.archivedAt
  const connected = tracker ? hasConnection(tracker) : false

  // The back word names what you are going back TO: the track from its
  // settings, the board from the track (Settings.dc.html).
  const left = useMemo(
    () =>
      settings ? (
        <BackLink onClick={() => setView('data')}>{tracker?.value?.name || 'Track'}</BackLink>
      ) : (
        <BackLink onClick={onClose}>Tracks</BackLink>
      ),
    [settings, onClose, tracker],
  )

  const title = settings ? 'Settings' : `Solo · ${tracker ? soloKind(tracker) : 'Track'}`

  // The head's right slot says the same thing in both presentations of this
  // screen: the boxed Settings word the desktop page prints. The two screen
  // words belong to a running clock, so only a TIME solo carries them — a
  // Run, a Mood or a Garden log has nothing to keep the screen awake for.
  const right =
    !tracker || settings ? null : substrate === 'time' ? (
      <SheetScreenControls />
    ) : (
      <Btn
        variant="line"
        size="s"
        onClick={() => setView('settings')}
        ariaLabel="Open this track's settings"
      >
        Settings
      </Btn>
    )

  const foot =
    tracker && !settings ? (
      <SoloFoot tracker={tracker} entries={entries} onSettings={() => setView('settings')} />
    ) : null

  return (
    <Sheet
      open={open}
      onClose={onClose}
      scrim={false}
      title={title}
      left={left}
      right={right}
      foot={foot}
      scrollResetKey={`${uri || ''}:${view}`}
    >
      {tracker ? (
        settings ? (
          <TrackerSettings
            tracker={tracker}
            entries={entries}
            onClose={onClose}
            confirm={confirm}
            setConfirm={setConfirm}
          />
        ) : (
          <>
            <SoloHead tracker={tracker} entries={entries} />

            {tracker.value?.description ? <p className="mt-copy mt-solo-lede">{tracker.value.description}</p> : null}
            {tracker.value?.source?.uri ? (
              <p className="mt-copy mt-dim mt-solo-lede">
                Copied from {tracker.value.source.handle ? `@${tracker.value.source.handle}` : 'another account'}
              </p>
            ) : null}
            {connected && substrate !== 'number' ? (
              <p className="mt-copy mt-dim mt-solo-lede">Auto-tracked from {tracker.value.connection.collection}.</p>
            ) : null}
            {archived ? (
              <p className="mt-copy mt-dim mt-solo-lede">Archived. Unarchive it in Settings to log again.</p>
            ) : null}

            <SoloBody tracker={tracker} entries={entries} />

            <Section>
              <Group>
                <Row
                  k="Settings"
                  v="Every option this track has"
                  t="›"
                  onClick={() => setView('settings')}
                  ariaLabel="Open this track's settings"
                />
              </Group>
            </Section>
          </>
        )
      ) : null}
    </Sheet>
  )
}
