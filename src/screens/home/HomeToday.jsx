// Home's "today" blocks (D1, D1b; spec §6 for the states not drawn):
//   SoFarToday      what was logged today, with times (D1)
//   TodayTrackers   no check-in due, or none at all (D-15): today's trackers,
//                   each logged in one tap (TrackerRow + hooks/useOneTap)
//   NewWeek         Mondays: this week so far against last week (D1b)
//   LastNight       before noon: last night's check-in, to its summary (D1b)
import { useCallback, useRef } from 'react'
import { Link } from 'react-router-dom'
import { List, ListRow, PrivacyNote, RowIcon, Section, TrackerRow } from '../../ui'
import { useOneTap } from '../../hooks/useOneTap.js'
import { usePartsState, useTrackers } from '../../state/trackerStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { dayKey } from '../../utils/checkin.js'
import { isSpaceUri } from '../../utils/spaceUri.js'
import { spaceSentence, steadySplit, trackerSubtitle } from '../../utils/homeModel.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { checkinDonePath, trackerPath } from '../../app/nav.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { rowActionFor } from '../shared/rowAction.jsx'
import s from './Home.module.css'

/** "So far today": the rows D1 draws, a 32px icon, the name and "Done · 7:12 AM". */
export function SoFarToday({ items, title = 'So far today', className }) {
  if (!items.length) return null
  return (
    <Section title={title} className={className}>
      <List>
        {items.map((it) => (
          <ListRow
            key={it.uri}
            title={it.name}
            value={it.value}
            leading={<RowIcon size={32} color={it.color} icon={<TrackerGlyph emoji={it.emoji} size={18} />} />}
          />
        ))}
      </List>
    </Section>
  )
}

/** Mondays (D1b): "Run · 0 of 20 km · last week 20.0". */
export function NewWeek({ items, className }) {
  return <SoFarToday items={items} title="A new week" className={className} />
}

/** Before noon (D1b): last night's check-in, opening its summary. */
export function LastNight({ item, className }) {
  if (!item) return null
  return (
    <ListRow
      as="div"
      variant="card"
      className={className}
      title={item.title}
      subtitle={item.subtitle}
      href={checkinDonePath(item.id)}
      state={item.rkey ? { rkey: item.rkey } : undefined}
      linkAs={Link}
    />
  )
}

/**
 * One tracker with its one-tap action (D4's row, shared/rowAction.jsx, as
 * Trackers draws it): toggle, +1, Rate, Note or Log, Start or Stop. A
 * project's Open is the row's own link again (ui/TrackerRow: one stop for
 * the keyboard, the row).
 */
function TodayRow({ tracker, now, where, onPress, offProfile }) {
  const { trackers, entriesByTracker } = useTrackers()
  const partsState = usePartsState()
  const tap = useOneTap(tracker)
  const entries = entriesByTracker?.[tracker.uri] || []
  const name = tracker.value?.name || 'Untitled'
  const subtitle = trackerSubtitle(tracker, entries, now, { trackers, entriesByTracker, partsState }, { offProfile })
  // Pressing pins the row where it is for the rest of the visit.
  const pin = () => onPress?.(tracker.uri, where)

  const action = rowActionFor(tracker, tap, { before: pin })
  return (
    <TrackerRow
      color={colorIdOf(tracker)}
      icon={<TrackerGlyph tracker={tracker} size={20} />}
      name={name}
      subtitle={subtitle}
      href={trackerPath(tracker.uri)}
      linkAs={Link}
      action={action}
    />
  )
}

/**
 * Where each row sits for this visit: a row that was pressed stays in the
 * list it was in until Home is opened again or the day changes, so a log or
 * an Undo never moves it from under the finger (or the keyboard's focus).
 */
function usePins(now) {
  const day = dayKey(now)
  const ref = useRef({ day, pins: new Map() })
  if (ref.current.day !== day) ref.current = { day, pins: new Map() }
  const pin = useCallback((uri, where) => {
    const { pins } = ref.current
    if (!pins.has(uri)) pins.set(uri, where)
  }, [])
  return [ref.current.pins, pin]
}

const inSpace = (t) => isSpaceUri(t?.uri) || !!t?.space

/**
 * Today's trackers, each logged in one tap: what is still to log today, then
 * what has been. `headingLevel` 2 on a page, 3 inside a Card. `offProfile`
 * false drops "off your profile" from the rows where the screen already says
 * it (the desktop ledger's footnote). A tracker in a space says so, and the
 * not-encrypted sentence follows the list once (spec 2.4, 7).
 */
export function TodayTrackers({ today, now, headingLevel = 2, offProfile = true, sectionClassName, titles = ['Still to log today', 'Logged today'] }) {
  const [pins, pin] = usePins(now)
  const { todo, done } = steadySplit(today, pins)
  const spaced = [...todo, ...done].filter(inSpace).map((t) => t.value?.name || 'Untitled')
  const row = (t, where) => <TodayRow key={t.uri} tracker={t} now={now} where={where} onPress={pin} offProfile={offProfile} />
  return (
    <>
      {todo.length > 0 && (
        <Section title={titles[0]} headingLevel={headingLevel} className={sectionClassName}>
          <ul role="list">{todo.map((t) => row(t, 'todo'))}</ul>
        </Section>
      )}
      {done.length > 0 && (
        <Section title={titles[1]} headingLevel={headingLevel} className={sectionClassName}>
          <ul role="list">{done.map((t) => row(t, 'done'))}</ul>
        </Section>
      )}
      {spaced.length > 0 && (
        <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.spaceNote}>
          {spaceSentence(spaced)}
        </PrivacyNote>
      )}
    </>
  )
}
