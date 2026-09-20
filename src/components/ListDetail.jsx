import { useEffect, useMemo, useState } from 'react'
import Btn from './mt/Btn.jsx'
import Empty from './mt/Empty.jsx'
import { Section } from './mt/Row.jsx'
import Timeline from './mt/timeline/Timeline.jsx'
import LogDay from './mt/log/LogDay.jsx'
import Line from './mt/log/Line.jsx'
import EntryImages from './EntryImages.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { openLog } from '../state/uiStore.js'
import { marksFor, shiftAnchor, windowFor } from '../utils/timeline.js'
import { groupByDay, hhmm, logItemFor, newestFirst } from '../utils/soloBodyView.js'

/**
 * The list solo's body — MULTITRACK §G ("list: the lane at week zoom (flags) →
 * the entries as Lines grouped by day with the note text and image
 * thumbnails").
 *
 * A journal read in the Log's grammar: one flag per page in the lane above,
 * then the pages themselves as 30px lines under their day heads — the time in
 * the gutter, the words in the middle, the choice word at the right where the
 * list has a vocabulary. Tapping a line opens the Log detail sheet, which is
 * where editing and deleting live; there is no swipe and no per-row trash, so
 * the words that ARE the entry keep the width.
 *
 * The WRITING happens once, in the solo's foot (a Jot, the composer or the
 * vocabulary words) — never here.
 */

const PAGE = 25

export default function ListDetail({ tracker, entries = [] }) {
  const { session } = useAuth() // your own repo: blobs resolve against your PDS
  const now = useMemo(() => new Date(), [])
  const [anchor, setAnchor] = useState(now)
  const [shown, setShown] = useState(PAGE)
  const [selected, setSelected] = useState(null)

  useEffect(() => {
    setShown(PAGE)
    setSelected(null)
    setAnchor(now)
  }, [tracker.uri, now])

  const win = useMemo(() => windowFor('week', anchor, now), [anchor, now])
  const marks = useMemo(() => marksFor(tracker, entries, { zoom: 'week', window: win, now }), [tracker, entries, win, now])
  const tracks = useMemo(
    () => [{ uri: tracker.uri, name: tracker.value?.name || 'Track', color: tracker.value?.color || null }],
    [tracker],
  )
  const marksByTrack = useMemo(() => ({ [tracker.uri]: marks }), [tracker.uri, marks])

  const ordered = useMemo(() => newestFirst(entries), [entries])
  const days = useMemo(() => groupByDay(ordered.slice(0, shown), now), [ordered, shown, now])
  const older = Math.max(0, ordered.length - shown)

  const open = (e) => openLog(logItemFor(tracker, e))

  // §E.3: the playhead carries a reversed NOW tag, and the ruler blanks the
  // labels it lands across. Without the tag the line strikes through a day's
  // own words, so every solo speaks it, whatever the substrate.
  const nowTag = `Now ${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`

  return (
    <>
      <div className="mt-sb-block">
        <Timeline
          className="mt-sb-tl"
          zoom="week"
          window={win}
          now={now}
          tracks={tracks}
          marksByTrack={marksByTrack}
          labelCol={0}
          rulerLabel=""
          selected={selected}
          onSelect={(id, m) => {
            setSelected(id)
            if (m?.entry) open(m.entry)
          }}
          onShift={(d) => setAnchor((a) => shiftAnchor('week', a, d))}
          onToday={() => setAnchor(now)}
          playheadLabel={nowTag}
        />
      </div>

      <Section label="Entries" note={ordered.length ? `${ordered.length} in all` : undefined}>
        {ordered.length === 0 ? (
          <Empty
            title="Nothing written yet"
            copy="Write the first line at the foot of this screen. Every page is saved to your own repo."
          />
        ) : (
          <div className="mt-sb-lines">
            {days.map((d) => (
              <LogDay key={d.date} label={d.label} sub={d.sub} count={d.count > 1 ? `${d.count} entries` : ''}>
                {d.items.map((e) => {
                  const v = e.value || {}
                  // A titled page reads TITLE in 600 and its first words in the
                  // quiet voice, in one cell. The cell is then a node, so the
                  // line is handed the spoken label itself.
                  const words = v.note || v.choice || 'An entry'
                  const cell = v.title ? (
                    <>
                      <span className="mt-sb-strong">{v.title}</span>
                      {v.note ? <span className="mt-dim"> — {v.note}</span> : null}
                    </>
                  ) : (
                    words
                  )
                  const spoken = [hhmm(v.createdAt), v.title, v.note || v.choice, v.backfill ? 'imported' : '']
                    .filter(Boolean)
                    .join(', ')
                  return (
                    <div key={e.rkey}>
                      <Line
                        time={hhmm(v.createdAt)}
                        swatch={tracker.value?.color || null}
                        track={cell}
                        ariaLabel={v.title ? spoken : undefined}
                        entry={v.choice || ''}
                        total={v.backfill ? 'imported' : ''}
                        onPress={() => open(e)}
                      />
                      {v.images?.length ? (
                        <div className="mt-sb-linefoot">
                          <EntryImages did={session?.did} images={v.images} size={72} />
                        </div>
                      ) : null}
                    </div>
                  )
                })}
              </LogDay>
            ))}
            {older > 0 ? (
              <div className="mt-sb-more">
                <Btn variant="text" size="s" onClick={() => setShown((n) => n + PAGE)}>
                  Show older · {older} left
                </Btn>
              </div>
            ) : null}
          </div>
        )}
      </Section>
    </>
  )
}
