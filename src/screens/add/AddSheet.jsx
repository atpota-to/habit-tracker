// The sheet behind the tab bar's plus (D-76; spec §6 "The plus", §10.88; no
// artboard): your trackers as tiles, a press on one logging it there and then
// where it needs nothing typed, and what can be started under them. An app
// overlay (app/overlays.js#openAddSheet), so it opens over any page that has
// the tab bar. What a tile does, its order and its words are
// utils/addSheet.js's; this binds them to the store, the clock and the sheets.
//
// A press closes the sheet first and then does its work: what it opens (the
// log sheet, a page) comes over the page and not over this, and a log is
// confirmed by a toast with Undo (hooks/logNow.js).
import { useEffect, useState } from 'react'
import { Icons, ResponsiveSheet, labelAttr } from '../../ui'
import { logNow } from '../../hooks/logNow.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useCanStartGroup } from '../../hooks/useSpaceKind.js'
import { startClockWithToast, stopClockWithToast } from '../../hooks/useTrackerClock.js'
import { useSpaces } from '../../state/spaceStore.js'
import { trackerByUri, useCheckinConfig, useClock, useTrackers } from '../../state/trackerStore.js'
import { ADD_WORDS, addTiles, logsAtOnce, opensSheet, shownTiles, startItems } from '../../utils/addSheet.js'
import { loggableTrackers } from '../../utils/trackerPageLog.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { openFeedbackForm, openInvite, openLibrarySheet, openLogSheet } from '../../app/overlays.js'
import { openCreate, openNewChallenge, openNewGroup, openTracker } from '../../app/nav.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import s from './AddSheet.module.css'

// What can be started that opens a sheet over the page, where the rest are pages.
const SHEETS = new Set(['invite', 'feedback'])

function press(tile) {
  if (logsAtOnce(tile)) return void logNow(tile)
  switch (tile.press) {
    // Starting stops a clock running elsewhere; both say what they logged.
    case 'start':
      return void startClockWithToast(trackerByUri(tile.uri))
    case 'stop':
      return void stopClockWithToast()
    case 'library':
      return void openLibrarySheet(tile.uri)
    case 'open':
      return void openTracker(tile.uri)
    default:
      return void openLogSheet(tile.uri)
  }
}

/** The tile's corner: what a press does at once, or that it is done for today.
    Drawn only: the button's name says it in words, and its word is the
    tracker's name alone ("+1" is the stylesheet's, so it isn't read as part
    of what the button is called, WCAG 2.5.3). */
function Mark({ mark }) {
  if (!mark) return null
  const Icon = Icons[mark.icon]
  const look = mark.text ? s.figure : mark.icon === 'ring' ? s.ring : mark.icon === 'play' ? null : s.solid
  return (
    <span className={[s.mark, look].filter(Boolean).join(' ')} data-mark={mark.text} aria-hidden="true">
      {Icon && <Icon size={mark.icon === 'check' ? 12 : 11} />}
    </span>
  )
}

function Tile({ tile, tracker, onPress }) {
  return (
    <button type="button" className={s.pick} aria-label={tile.label} aria-haspopup={opensSheet(tile) ? 'dialog' : undefined} onClick={onPress}>
      <span className={s.tile} data-label={labelAttr(colorIdOf(tracker))}>
        <TrackerGlyph tracker={tracker} size={28} />
        <Mark mark={tile.mark} />
      </span>
      <span className={s.name}>{tile.name}</span>
    </button>
  )
}

export default function AddSheet({ open, onClose }) {
  const { trackers, entriesByTracker } = useTrackers()
  const { running } = useClock()
  const config = useCheckinConfig()
  const { supported } = useSpaces()
  const own = useCanStartGroup()
  const now = useMinute()
  // The order they were first drawn in, held while the sheet is up and as it goes.
  const [order, setOrder] = useState(null)
  const tiles = addTiles({ trackers, entriesByTracker, config, running, now, order })
  const first = !order && tiles.length > 0
  useEffect(() => {
    if (first) setOrder(tiles.map((t) => t.uri))
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [first])

  const byUri = new Map(trackers.map((t) => [t.uri, t]))
  const more = loggableTrackers(trackers).length > 0
  const go = { tracker: openCreate, challenge: openNewChallenge, group: openNewGroup, invite: () => openInvite(), feedback: () => openFeedbackForm() }
  const then = (fn) => () => {
    onClose()
    fn()
  }
  const starts = startItems({ groups: !!supported, own })
  const start = (
    <ul role="list" className={s.starts} style={{ '--rest': starts.length - 1 }} aria-label={ADD_WORDS.start}>
      {starts.map(({ id, word, label, icon }) => {
        const Icon = Icons[icon]
        return (
          <li key={id}>
            <button type="button" className={s.start} aria-label={label} aria-haspopup={SHEETS.has(id) ? 'dialog' : undefined} onClick={then(go[id])}>
              <Icon size={20} />
              {word}
            </button>
          </li>
        )
      })}
    </ul>
  )
  if (!tiles.length) {
    return (
      <ResponsiveSheet open={open} onClose={onClose} title={ADD_WORDS.start}>
        {start}
      </ResponsiveSheet>
    )
  }
  return (
    <ResponsiveSheet open={open} onClose={onClose} title={ADD_WORDS.title}>
      <ul role="list" className={s.grid} aria-label="Your trackers">
        {shownTiles(tiles, more).map((tile) => (
          <li key={tile.uri}>
            <Tile tile={tile} tracker={byUri.get(tile.uri)} onPress={then(() => press(tile))} />
          </li>
        ))}
        {more && (
          <li>
            <button type="button" className={s.pick} aria-label={ADD_WORDS.moreLabel} aria-haspopup="dialog" onClick={then(() => openLogSheet())}>
              <span className={[s.tile, s.more].join(' ')}>
                <Icons.dots size={24} />
              </span>
              <span className={s.name}>{ADD_WORDS.more}</span>
            </button>
          </li>
        )}
      </ul>
      <h3 className={s.head}>{ADD_WORDS.start}</h3>
      {start}
    </ResponsiveSheet>
  )
}
