import { useEffect, useMemo, useState } from 'react'
import Empty from './mt/Empty.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Timeline from './mt/timeline/Timeline.jsx'
import LogDay from './mt/log/LogDay.jsx'
import Line from './mt/log/Line.jsx'
import { openScorecard } from '../state/uiStore.js'
import { gameSessionTotal, headToHead, isFinishedMatch } from '../utils/analytics.js'
import { cricketState } from '../utils/cricket.js'
import { formatNum } from '../utils/format.js'
import { marksFor, shiftAnchor, windowFor } from '../utils/timeline.js'
import { groupByDay, hhmm, newestFirst } from '../utils/soloBodyView.js'

/**
 * The game solo's body — MULTITRACK §G ("game: the lane (session blocks) →
 * results list → foot: New match").
 *
 *   the lane at week zoom, one block per match, the result letter as its stub
 *   → the record as rows (played · won–lost–drew · best)
 *   → head to head, when the track is played against someone
 *   → every match as a Log line under its day head: W / L / D or the score
 *
 * Tapping a match opens its scorecard, which is where a match is played,
 * ended and discarded. Starting one is the solo's foot.
 */

const RESULT_WORD = { win: 'Won', loss: 'Lost', draw: 'Drew' }

/**
 * The one match actually in play: the MOST RECENT scorecard with no result yet.
 * The solo's foot resolves "Resume the match" the same way, so the word in the
 * list and the button at the thumb always mean the same match.
 */
export function liveMatchRkey(entries) {
  let best = null
  for (const e of entries || []) {
    if (e.value?.endedAt || e.value?.result) continue
    const key = `${e.value?.date || ''}T${e.value?.createdAt || ''}`
    if (!best || key >= best.key) best = { key, rkey: e.rkey }
  }
  return best?.rkey || null
}

export default function GameDetail({ tracker, entries = [] }) {
  const now = useMemo(() => new Date(), [])
  const [anchor, setAnchor] = useState(now)
  const [selected, setSelected] = useState(null)
  useEffect(() => {
    setSelected(null)
    setAnchor(now)
  }, [tracker.uri, now])

  const v = tracker.value || {}
  const scoring = v.scoring || null
  const versus = v.format !== 'solo'
  const cricket = v.entryMode === 'cricket'
  const roundFields = v.roundFields || []
  const scoreScale = useMemo(() => {
    // `count` is a plain round count (scale 0); otherwise the field's own scale.
    if (!scoring?.key || scoring.aggregation === 'count') return 0
    return roundFields.find((f) => f.key === scoring.key)?.scale || 0
  }, [scoring, roundFields])

  /* ---- the lane ----------------------------------------------------------- */

  const win = useMemo(() => windowFor('week', anchor, now), [anchor, now])
  const marks = useMemo(() => marksFor(tracker, entries, { zoom: 'week', window: win, now }), [tracker, entries, win, now])
  const tracks = useMemo(
    () => [{ uri: tracker.uri, name: v.name || 'Track', color: v.color || null }],
    [tracker.uri, v.name, v.color],
  )
  const marksByTrack = useMemo(() => ({ [tracker.uri]: marks }), [tracker.uri, marks])

  /* ---- the record ---------------------------------------------------------- */

  const finished = useMemo(() => entries.filter(isFinishedMatch), [entries])
  const wins = finished.filter((e) => e.value?.result === 'win').length
  const losses = finished.filter((e) => e.value?.result === 'loss').length
  const draws = finished.filter((e) => e.value?.result === 'draw').length
  const decisive = wins + losses
  const winPct = decisive ? Math.round((wins / decisive) * 100) : null
  const unfinished = entries.length - finished.length

  const totals = useMemo(() => {
    if (!scoring?.key) return []
    return finished
      .map((e) => gameSessionTotal(e, scoring, { side: 'mine', scale: scoreScale }))
      .filter((n) => Number.isFinite(n))
  }, [finished, scoring, scoreScale])
  const best = totals.length ? (scoring?.direction === 'low' ? Math.min(...totals) : Math.max(...totals)) : null
  // A reading carries its unit (§I). The scored column names it: its own unit
  // when it has one, else the column's name ("121 points").
  const scoreWord = (() => {
    const f = roundFields.find((x) => x.key === scoring?.key)
    if (scoring?.aggregation === 'count') return 'rounds'
    return f?.unit || (f?.label ? String(f.label).toLowerCase() : '')
  })()

  const h2h = useMemo(() => headToHead(finished).filter((r) => r.opponent), [finished])

  /* ---- the results list ---------------------------------------------------- */

  const liveRkey = liveMatchRkey(entries)
  const ordered = useMemo(() => newestFirst(entries), [entries])
  const days = useMemo(() => groupByDay(ordered, now), [ordered, now])

  const readingOf = (e) => {
    const ev = e.value || {}
    if (ev.result) return RESULT_WORD[ev.result] || ev.result
    const cs = cricket ? cricketState(e) : null
    const mine = cs ? cs.mine.points : scoring?.key ? gameSessionTotal(e, scoring, { side: 'mine', scale: scoreScale }) : null
    const opp = cs ? cs.opp.points : scoring?.key && versus ? gameSessionTotal(e, scoring, { side: 'opp', scale: scoreScale }) : null
    if (mine == null) return e.rkey === liveRkey ? 'Playing' : 'Unfinished'
    return `${formatNum(mine)}${versus && opp != null ? ` — ${formatNum(opp)}` : ''}`
  }


  // §E.3: the playhead carries a reversed NOW tag, and the ruler blanks the
  // labels it lands across. Without it the line strikes through a day's words.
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
            if (m?.entry) openScorecard(tracker.uri, m.entry.rkey)
          }}
          onShift={(d) => setAnchor((a) => shiftAnchor('week', a, d))}
          onToday={() => setAnchor(now)}
          playheadLabel={nowTag}
        />
      </div>

      {entries.length ? (
        <Section label="Record" note="all time">
          <Group>
            <Row k="Played" v={`${entries.length} ${entries.length === 1 ? 'match' : 'matches'}`} t={unfinished ? `${unfinished} unfinished` : undefined} />
            {versus && (decisive || draws) ? (
              <Row k="Won–lost" v={`${wins}–${losses}${draws ? `–${draws}` : ''}`} t={winPct != null ? `${winPct}% won` : undefined} />
            ) : null}
            {best != null ? <Row k="Best" v={`${formatNum(best)}${scoreWord ? ` ${scoreWord}` : ''}`} /> : null}
          </Group>
        </Section>
      ) : null}

      {versus && h2h.length ? (
        <Section label="Head to head">
          <Group>
            {h2h.map((r) => (
              <Row key={r.opponent} k={r.opponent} v={`${r.wins}–${r.losses}${r.draws ? `–${r.draws}` : ''}`} />
            ))}
          </Group>
        </Section>
      ) : null}

      <Section label="Results" note={entries.length ? `${entries.length} in all` : undefined}>
        {entries.length === 0 ? (
          <Empty
            title="No matches yet"
            copy="Start one at the foot of this screen. Every scorecard is saved to your own repo."
          />
        ) : (
          <div className="mt-sb-lines">
            {days.map((d) => (
              <LogDay key={d.date} label={d.label} sub={d.sub} count={d.count > 1 ? `${d.count} matches` : ''}>
                {d.items.map((e) => {
                  const ev = e.value || {}
                  const rounds = (ev.rounds || []).length
                  const who = [
                    ev.opponent ? `vs ${ev.opponent}` : versus ? null : 'Solo',
                    rounds ? `${rounds} ${rounds === 1 ? 'round' : 'rounds'}` : null,
                  ]
                    .filter(Boolean)
                    .join(' · ')
                  return (
                    <Line
                      key={e.rkey}
                      time={hhmm(ev.createdAt || ev.startedAt)}
                      swatch={v.color || null}
                      track={who || 'A match'}
                      entry={readingOf(e)}
                      live={e.rkey === liveRkey}
                      onPress={() => openScorecard(tracker.uri, e.rkey)}
                    />
                  )
                })}
              </LogDay>
            ))}
          </div>
        )}
      </Section>
    </>
  )
}
