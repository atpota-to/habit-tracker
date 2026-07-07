import { useMemo } from 'react'
import { Trash2 } from 'lucide-react'
import Sparkline from './Sparkline.jsx'
import SwipeRow from './SwipeRow.jsx'
import DistributionChart from './charts/DistributionChart.jsx'
import { Stat, GoalStatus } from './NumberDetail.jsx'
import { deleteGameSession, restoreEntry } from '../state/trackerStore.js'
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
import { substrateStyle, SUBSTRATE_META } from '../constants/kinds.js'

const RESULT_LABEL = { win: 'Won', loss: 'Lost', draw: 'Drew' }

// The Game (scorecard) detail body: goal status + a record stat band, a win/loss
// distribution, a session-score trend, head-to-head by opponent, and a day-grouped
// list of matches (each a mini scorecard). Modeled on StructuredDetail/TimeDetail.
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

  const scoreSeries = useMemo(() => sessionScoreSeries(finished, scoring, { scale: scoreScale }), [finished, scoring, scoreScale])
  const scorePts = scoreSeries.map((e) => e.value.value)
  const best = scorePts.length
    ? (scoring?.direction === 'low' ? Math.min(...scorePts) : Math.max(...scorePts))
    : null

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

  const gameColor = SUBSTRATE_META.game.color

  return (
    <div className="stack" style={substrateStyle('game')}>
      <GoalStatus status={status} />
      <div className="detail-stats">
        <Stat val={finished.length} label={finished.length === 1 ? 'match' : 'matches'} />
        {versus ? (
          <Stat val={`${wins}–${losses}${draws ? `–${draws}` : ''}`} label="record" />
        ) : (
          <Stat val={best == null ? '—' : formatCompact(best)} label="best" />
        )}
        {versus && winPct != null ? (
          <Stat val={`${winPct}%`} label="win rate" />
        ) : (
          <Stat val={streak} label="day streak" />
        )}
      </div>

      {versus && wl.length > 0 && (
        <div className="ds-charts">
          <div className="ds-chart">
            <div className="small muted">Results</div>
            <DistributionChart data={wl} color={gameColor} />
          </div>
        </div>
      )}

      {scorePts.length >= 2 && (
        <div className="ds-charts">
          <div className="ds-chart">
            <div className="row spread">
              <span className="small muted">Score per match</span>
              {best != null && <span className="small secondary tnum">best {formatNum(best)}</span>}
            </div>
            <Sparkline points={scorePts} height={48} />
          </div>
        </div>
      )}

      {versus && h2h.filter((r) => r.opponent).length > 0 && (
        <div className="stack" style={{ gap: 6 }}>
          <div className="small muted">Head to head</div>
          {h2h
            .filter((r) => r.opponent)
            .map((r) => (
              <div className="row spread" key={r.opponent}>
                <span className="truncate">{r.opponent}</span>
                <span className="tnum secondary small">
                  {r.wins}–{r.losses}{r.draws ? `–${r.draws}` : ''}
                </span>
              </div>
            ))}
        </div>
      )}

      {/* day-grouped match list */}
      {entries.length === 0 ? (
        <div className="muted small" style={{ padding: '18px 0', textAlign: 'center' }}>
          No matches yet. Start one from the bar below.
        </div>
      ) : (
        <div className="lb-timeline">
          {groups.map((g) => (
            <div key={g.date} className="lb-day">
              <div className="lb-day-label">{dayLabel(g.date)}</div>
              {g.items.map((e) => (
                <SwipeRow
                  key={e.rkey}
                  actions={[
                    {
                      icon: <Trash2 size={17} />,
                      label: 'Delete',
                      danger: true,
                      onAction: () => remove(e),
                    },
                  ]}
                >
                  <MatchCard entry={e} scoring={scoring} scoreScale={scoreScale} versus={versus} cricket={cricket} />
                </SwipeRow>
              ))}
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

function MatchCard({ entry, scoring, scoreScale, versus, cricket }) {
  const v = entry.value || {}
  const rounds = v.rounds || []
  const inProgress = !isFinishedMatch(entry)
  const cs = cricket ? cricketState(entry) : null
  const myTotal = cricket ? cs.mine.points : scoring?.key ? gameSessionTotal(entry, scoring, { side: 'mine', scale: scoreScale }) : null
  const oppTotal = cricket ? cs.opp.points : scoring?.key && versus ? gameSessionTotal(entry, scoring, { side: 'opp', scale: scoreScale }) : null
  const fmt = (n) => (n == null ? '—' : formatNum(n))

  return (
    <div className="lb-item">
      <div className="lb-head">
        <span className="lb-time tnum">{v.createdAt ? timeLabel(v.createdAt) : ''}</span>
        <span className="grow" />
        {(cricket || scoring?.key) && (
          <span className="tnum" style={{ marginRight: 8 }}>
            {fmt(myTotal)}{versus ? ` — ${fmt(oppTotal)}` : ''}
          </span>
        )}
        {v.result ? (
          <span className={`chip chip-${v.result}`}>{RESULT_LABEL[v.result] || v.result}</span>
        ) : inProgress ? (
          <span className="tiny muted">in progress</span>
        ) : null}
      </div>
      <div className="tiny muted truncate">
        {v.opponent ? `vs ${v.opponent}` : versus ? 'No opponent' : 'Solo'}
        {rounds.length > 0 ? ` · ${rounds.length} round${rounds.length === 1 ? '' : 's'}` : ''}
      </div>
    </div>
  )
}
