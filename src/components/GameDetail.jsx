import { useMemo } from 'react'
import { Trash2 } from 'lucide-react'
import SwipeRow from './SwipeRow.jsx'
import { GoalStatus, StatRows } from './NumberDetail.jsx'
import Row, { Group } from './grain/Row.jsx'
import Badge from './grain/Badge.jsx'
import Section from './grain/Section.jsx'
import Distribution from './grain/Distribution.jsx'
import { Spark } from './grain/Bars.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { deleteGameSession, restoreEntry } from '../state/trackerStore.js'
import { openScorecard } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { deriveGoalStatus } from '../utils/goals.js'
import {
  gameSessionTotal,
  winLossRecord,
  headToHead,
  sessionScoreSeries,
  isFinishedMatch,
  dailyItemCounts,
} from '../utils/analytics.js'
import { cricketState } from '../utils/cricket.js'
import { habitStreak } from '../utils/metrics.js'
import { formatNum, formatCompact, dayLabel, timeLabel } from '../utils/format.js'

const RESULT_LABEL = { win: 'Won', loss: 'Lost', draw: 'Drew' }

// The one match that is actually in play: the MOST RECENT scorecard with no
// result yet. The detail sheet's "Resume match…" footer resolves it the same
// way, so the badge in the list and the button at the thumb always mean the
// same match — six abandoned cards, one of them twelve days old, all read
// "LIVE" when "no result yet" was mistaken for "happening now".
export function liveMatchRkey(entries) {
  let best = null
  for (const e of entries || []) {
    if (e.value?.endedAt || e.value?.result) continue
    const key = `${e.value?.date || ''}T${e.value?.createdAt || ''}`
    if (!best || key >= best.key) best = { key, rkey: e.rkey }
  }
  return best?.rkey || null
}

// The Game (scorecard) detail body in Grain: a record stat band, a win/loss
// distribution, a score-per-match spark, head-to-head rows, and a day-grouped
// run of MATCH ROWS — the whole row opens its scorecard, which is where editing
// and discarding live; a left-swipe is the fast delete, with undo.
export default function GameDetail({ tracker, entries }) {
  const v = tracker.value || {}
  const scoring = v.scoring || null
  const versus = v.format !== 'solo'
  const cricket = v.entryMode === 'cricket'
  const roundFields = v.roundFields || []
  const scoreScale = useMemo(() => {
    // count aggregation is a plain round count (scale 0); else the field's scale.
    if (!scoring?.key || scoring.aggregation === 'count') return 0
    return roundFields.find((f) => f.key === scoring.key)?.scale || 0
  }, [scoring, roundFields])

  const status = deriveGoalStatus(tracker, entries)
  const finished = useMemo(() => entries.filter(isFinishedMatch), [entries])

  const wins = finished.filter((e) => e.value?.result === 'win').length
  const losses = finished.filter((e) => e.value?.result === 'loss').length
  const draws = finished.filter((e) => e.value?.result === 'draw').length
  const decisive = wins + losses
  const winPct = decisive ? Math.round((wins / decisive) * 100) : null

  const scoreSeries = useMemo(
    () => sessionScoreSeries(finished, scoring, { scale: scoreScale }),
    [finished, scoring, scoreScale],
  )
  const scorePts = scoreSeries.map((e) => e.value.value)
  const best = scorePts.length ? (scoring?.direction === 'low' ? Math.min(...scorePts) : Math.max(...scorePts)) : null

  const wl = useMemo(() => winLossRecord(finished), [finished])
  const h2h = useMemo(() => headToHead(finished), [finished])
  // A day you played is a day you played, finished or not — this is the same
  // number the sheet head prints as "streak n", which counted ALL entries while
  // this counted only finished ones, so a head reading "streak 1" sat 200px
  // above a row reading "day streak 0".
  const streak = habitStreak(dailyItemCounts(entries), 'daily', 1)
  const unfinished = entries.length - finished.length
  const liveRkey = liveMatchRkey(entries)

  const groups = useMemo(() => {
    // Newest first, sorted rather than assumed (the stored order varies by
    // substrate, and a reversed array made List read oldest-first).
    const rows = [...entries].sort((a, b) => {
      const d = String(b.value?.date || '').localeCompare(String(a.value?.date || ''))
      return d !== 0 ? d : String(b.value?.createdAt || '').localeCompare(String(a.value?.createdAt || ''))
    })
    const out = []
    const byDate = {}
    for (const e of rows) {
      const d = e.value?.date
      if (!d) continue
      if (!byDate[d]) {
        byDate[d] = { date: d, items: [] }
        out.push(byDate[d])
      }
      byDate[d].items.push(e)
    }
    return out
  }, [entries])

  const remove = async (entry) => {
    await deleteGameSession(tracker, entry)
    pushToast('Match deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, entry) })
  }

  const opponents = h2h.filter((r) => r.opponent)

  return (
    <div className="g-stack">
      <GoalStatus status={status} />
      {/* These rows count the SAME records the list below renders. "matches 0"
          over a list of six matches was `finished` being reported under a label
          that reads as "how many did I play". */}
      <StatRows
        items={[
          { label: entries.length === 1 ? 'match' : 'matches', val: entries.length },
          unfinished > 0 ? { label: 'unfinished', val: unfinished } : null,
          // No record row until a match has finished — a bare em-dash is a row
          // that exists only to say it has nothing to say. The fourth slot's
          // day-streak fallback always carries a true value.
          versus
            ? decisive || draws
              ? { label: 'record', val: `${wins}–${losses}${draws ? `–${draws}` : ''}` }
              : null
            : { label: 'best', val: best == null ? '—' : formatCompact(best), tone: 'accent' },
          versus && winPct != null
            ? { label: 'win rate', val: `${winPct}%`, tone: 'accent' }
            : { label: 'day streak', val: streak },
        ]}
      />

      {versus && wl.length > 0 && (
        <Section label="Results">
          <Distribution
            items={wl.map((r) => ({ key: r.label, label: RESULT_LABEL[r.label] || r.label, value: r.count }))}
          />
        </Section>
      )}

      {scorePts.length >= 2 && (
        <Section label="Score per match">
          <Group>
            <Row units={1} label="Best" value={best == null ? '—' : formatNum(best)} tone="accent" />
          </Group>
          <Spark data={scorePts.map((n, i) => ({ key: i, value: n }))} ariaLabel="Score per match" />
        </Section>
      )}

      {versus && opponents.length > 0 && (
        <Section label="Head to head">
          <Group>
            {opponents.map((r) => (
              <Row
                key={r.opponent}
                units={1}
                label={r.opponent}
                value={`${r.wins}–${r.losses}${r.draws ? `–${r.draws}` : ''}`}
              />
            ))}
          </Group>
        </Section>
      )}

      {entries.length === 0 ? (
        <EmptyState bare>No matches yet. Start one below — every scorecard stays in your own PDS.</EmptyState>
      ) : (
        <Section label="Matches">
          {groups.map((g) => (
            <div key={g.date}>
              <div className="g-u g-u--top">
                <div className="g-row">
                  <span className="g-label">{dayLabel(g.date)}</span>
                  {/* A count of 1 says nothing the single row beneath doesn't. */}
                  {g.items.length > 1 && <span className="g-count">{g.items.length}</span>}
                </div>
              </div>
              {g.items.map((e) => (
                <MatchRow
                  key={e.rkey}
                  tracker={tracker}
                  entry={e}
                  scoring={scoring}
                  scoreScale={scoreScale}
                  versus={versus}
                  cricket={cricket}
                  live={e.rkey === liveRkey}
                  onRemove={() => remove(e)}
                />
              ))}
            </div>
          ))}
        </Section>
      )}
    </div>
  )
}

function MatchRow({ tracker, entry, scoring, scoreScale, versus, cricket, live, onRemove }) {
  const v = entry.value || {}
  const rounds = v.rounds || []
  const inProgress = !isFinishedMatch(entry)
  const cs = cricket ? cricketState(entry) : null
  const myTotal = cricket
    ? cs.mine.points
    : scoring?.key
      ? gameSessionTotal(entry, scoring, { side: 'mine', scale: scoreScale })
      : null
  const oppTotal = cricket
    ? cs.opp.points
    : scoring?.key && versus
      ? gameSessionTotal(entry, scoring, { side: 'opp', scale: scoreScale })
      : null
  const fmt = (n) => (n == null ? '—' : formatNum(n))
  const score = cricket || scoring?.key ? `${fmt(myTotal)}${versus ? ` — ${fmt(oppTotal)}` : ''}` : null

  // An absent opponent is silence, not a clause — the round count and time
  // beside it are the real readings. "Solo" stays for solo-format games,
  // where it is the format, not an absence.
  const sub = [
    v.opponent ? `vs ${v.opponent}` : versus ? null : 'Solo',
    rounds.length > 0 ? `${rounds.length} round${rounds.length === 1 ? '' : 's'}` : null,
    v.createdAt ? timeLabel(v.createdAt) : null,
  ]
    .filter(Boolean)
    .join(' · ')

  // "In progress" is only honest for the one match you can resume. Every other
  // scoreless card is simply unfinished.
  const title = v.result ? RESULT_LABEL[v.result] || v.result : live ? 'In progress' : inProgress ? 'Unfinished' : 'Match'

  const open = () => openScorecard(tracker.uri, entry.rkey)

  return (
    <SwipeRow actions={[{ icon: <Trash2 size={16} />, label: 'Delete', danger: true, onAction: onRemove }]}>
      <div
        className="g-u2 g-u--press"
        role="button"
        tabIndex={0}
        onClick={open}
        onKeyDown={(e) => {
          if (e.target !== e.currentTarget) return
          if (e.key !== 'Enter' && e.key !== ' ') return
          e.preventDefault()
          open()
        }}
        aria-label={`Open scorecard${v.opponent ? ` vs ${v.opponent}` : ''}`}
      >
        <div className="g-row">
          <span className="g-k g-k--stack g-trunc">
            <b>{title}</b>
            <span className="g-sub g-trunc">{sub}</span>
          </span>
          {score && <span className="g-v g-v--ac">{score}</span>}
          {/* A running match is a LIVE value, so the badge reads in the accent. */}
          {live && <Badge tone="accent">live</Badge>}
        </div>
      </div>
    </SwipeRow>
  )
}
