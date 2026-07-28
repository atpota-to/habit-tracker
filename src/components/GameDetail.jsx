import { useMemo } from 'react'
import { Trash2 } from 'lucide-react'
import SwipeRow from './SwipeRow.jsx'
import { GoalStatus, StatRows } from './NumberDetail.jsx'
import Row, { Group } from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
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

// The Game (scorecard) detail body in Grain: a record stat band, a win/loss
// distribution, a score-per-match spark, head-to-head rows, and a day-grouped run
// of MATCH ROWS — tap one to open its scorecard, or delete it with undo (swipe
// left for the fast path, the trailing button for the explicit one).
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
  const streak = habitStreak(dailyItemCounts(finished), 'daily', 1)

  const groups = useMemo(() => {
    const rows = [...entries].reverse()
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
      <StatRows
        items={[
          { label: finished.length === 1 ? 'match' : 'matches', val: finished.length },
          versus
            ? { label: 'record', val: `${wins}–${losses}${draws ? `–${draws}` : ''}` }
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
        <EmptyState label="No matches yet">Start one below — every scorecard stays in your own PDS.</EmptyState>
      ) : (
        <Section label="Matches">
          {groups.map((g) => (
            <div key={g.date}>
              <div className="g-u g-u--top">
                <div className="g-row">
                  <span className="g-label">{dayLabel(g.date)}</span>
                  <span className="g-count">{g.items.length}</span>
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

function MatchRow({ tracker, entry, scoring, scoreScale, versus, cricket, onRemove }) {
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

  const sub = [
    v.opponent ? `vs ${v.opponent}` : versus ? 'No opponent' : 'Solo',
    rounds.length > 0 ? `${rounds.length} round${rounds.length === 1 ? '' : 's'}` : null,
    v.createdAt ? timeLabel(v.createdAt) : null,
  ]
    .filter(Boolean)
    .join(' · ')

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
        <div className="g-row g-row--pe">
          <span className="g-k g-k--stack g-trunc">
            <b>{v.result ? RESULT_LABEL[v.result] || v.result : inProgress ? 'In progress' : 'Match'}</b>
            <span className="g-sub g-trunc">{sub}</span>
          </span>
          {score && <span className="g-v g-v--ac">{score}</span>}
          {inProgress && <Badge>live</Badge>}
          <Btn
            iconOnly
            size="sm"
            variant="quiet"
            icon={<Trash2 size={15} />}
            ariaLabel="Delete match"
            onClick={(e) => {
              e.stopPropagation()
              onRemove()
            }}
          />
        </div>
      </div>
    </SwipeRow>
  )
}
