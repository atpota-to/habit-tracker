// Games (pure): the match in play, a game tracker's record (won, lost, drew,
// best), how one match reads, and how the scorecard's end button reads.
//
// Salvaged from the legacy `components/GameDetail.jsx` and
// `GameScorecardSheet.jsx`. The scoring itself stays in `utils/analytics.js`
// (`gameSessionTotal`, `deriveGameResult`, `headToHead`, `isFinishedMatch`)
// and `utils/cricket.js`. Copy follows spec §7 (a score reads "121–98", no
// em dash).

import { gameSessionTotal, deriveGameResult, headToHead, isFinishedMatch } from './analytics.js'
import { cricketState, deriveCricketResult } from './cricket.js'
import { formatNum } from './format.js'

/** A finished match's result in words: Won, Lost, Drew. */
export const RESULT_WORD = { win: 'Won', loss: 'Lost', draw: 'Drew' }

/**
 * The one match in play: the most recent scorecard with no result and no
 * end. Its rkey, or null. "Resume the match" means this one everywhere.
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

/** The decimals a game's score is read at: 0 for a round count, else the scored field's own. */
export function scoreScale(tracker) {
  const v = tracker?.value || {}
  const scoring = v.scoring || null
  if (!scoring?.key || scoring.aggregation === 'count') return 0
  return (v.roundFields || []).find((f) => f.key === scoring.key)?.scale || 0
}

// Has a match a score: a column to add up, or its rounds counted (which needs none)?
const isScored = (scoring) => !!scoring?.key || scoring?.aggregation === 'count'

/** How a match's result is decided: the tracker's own mode, else derived for a versus game, none for solo. */
export function resultModeOf(tracker) {
  const v = tracker?.value || {}
  return v.resultMode || (v.format !== 'solo' ? 'derived' : 'none')
}

/** The unit a best score is read in: "rounds" for a count, else the scored field's unit or its name. */
export function scoreWord(tracker) {
  const v = tracker?.value || {}
  const scoring = v.scoring || null
  if (scoring?.aggregation === 'count') return 'rounds'
  const f = (v.roundFields || []).find((x) => x.key === scoring?.key)
  return f?.unit || (f?.label ? String(f.label).toLowerCase() : '')
}

/**
 * A game tracker's all-time record over its finished matches:
 * `{ played, unfinished, wins, losses, draws, decisive, winPct, best, bestText,
 *    headToHead: [{ opponent, wins, losses, draws }] }`. `winPct` is wins
 * over decisive matches (null when none); `best` respects the scoring
 * direction (low for golf).
 */
export function matchRecord(tracker, entries = []) {
  const v = tracker?.value || {}
  const scoring = v.scoring || null
  const scale = scoreScale(tracker)
  const finished = (entries || []).filter(isFinishedMatch)
  const wins = finished.filter((e) => e.value?.result === 'win').length
  const losses = finished.filter((e) => e.value?.result === 'loss').length
  const draws = finished.filter((e) => e.value?.result === 'draw').length
  const decisive = wins + losses
  const totals = isScored(scoring)
    ? finished.map((e) => gameSessionTotal(e, scoring, { side: 'mine', scale })).filter((n) => Number.isFinite(n))
    : []
  const best = totals.length ? (scoring?.direction === 'low' ? Math.min(...totals) : Math.max(...totals)) : null
  const word = scoreWord(tracker)
  return {
    played: (entries || []).length,
    unfinished: (entries || []).length - finished.length,
    wins,
    losses,
    draws,
    decisive,
    winPct: decisive ? Math.round((wins / decisive) * 100) : null,
    best,
    bestText: best == null ? '' : `${formatNum(best)}${word ? ` ${word}` : ''}`,
    headToHead: headToHead(finished).filter((r) => r.opponent),
  }
}

/** "3–1–2": won, lost and (when any) drew. */
export function recordLine(wins, losses, draws = 0) {
  return `${wins}–${losses}${draws ? `–${draws}` : ''}`
}

/**
 * One match as it reads in a list: its result ("Won"), else the score so far
 * ("121–98", "121" solo), the match in play tagged as such ("In play ·
 * 73–73", or "In play" before a score), else "Unfinished".
 *
 * @param {{ liveRkey?: string|null }} [opts]
 */
export function matchReading(tracker, entry, { liveRkey = null } = {}) {
  const ev = entry?.value || {}
  if (ev.result) return RESULT_WORD[ev.result] || ev.result
  const live = !!entry?.rkey && entry.rkey === liveRkey
  const v = tracker?.value || {}
  const scoring = v.scoring || null
  const versus = v.format !== 'solo'
  const scale = scoreScale(tracker)
  const cs = v.entryMode === 'cricket' ? cricketState(entry) : null
  const mine = cs ? cs.mine.points : isScored(scoring) ? gameSessionTotal(entry, scoring, { side: 'mine', scale }) : null
  const opp = cs ? cs.opp.points : isScored(scoring) && versus ? gameSessionTotal(entry, scoring, { side: 'opp', scale }) : null
  if (mine == null) return live ? 'In play' : 'Unfinished'
  const score = `${formatNum(mine)}${versus && opp != null ? `–${formatNum(opp)}` : ''}`
  return live ? `In play · ${score}` : score
}

/** The data-map's name for `matchReading`. */
export const readingOf = matchReading

/** Who and how long, for a match's line: "vs Sam · 3 rounds" (cricket counts turns), "Solo", or ''. */
export function matchWho(tracker, entry) {
  const ev = entry?.value || {}
  const versus = tracker?.value?.format !== 'solo'
  const rounds = (ev.rounds || []).length
  const [one, many] = tracker?.value?.entryMode === 'cricket' ? ['turn', 'turns'] : ['round', 'rounds']
  return [ev.opponent ? `vs ${ev.opponent}` : versus ? null : 'Solo', rounds ? `${rounds} ${rounds === 1 ? one : many}` : null]
    .filter(Boolean)
    .join(' · ')
}

/** The result a started match would end on by itself ('win' | 'loss' | 'draw'), or null. */
export function derivedResult(tracker, session) {
  if (!session) return null
  const v = tracker?.value || {}
  if (v.entryMode === 'cricket') return deriveCricketResult(session)
  if (v.format !== 'solo' && v.scoring?.key) return deriveGameResult(session, v.scoring, { scale: scoreScale(tracker) })
  return null
}

// "End as a win": the button names the result it will record, as a phrase.
const END_WORD = { win: 'a win', loss: 'a loss', draw: 'a draw' }

/**
 * The scorecard's end button: `{ label, disabled, result }`. A manual result
 * needs a pick first; a derived one says what it will record ("End as a
 * win", "End as a draw").
 *
 * @param {'manual'|'derived'|'none'} resultMode
 * @param {string|null} picked  the result chosen by hand
 * @param {string|null} derived  `derivedResult(...)`
 */
export function endButton(resultMode, picked, derived) {
  if (resultMode === 'manual') {
    return picked
      ? { label: `End as ${END_WORD[picked] || picked}`, disabled: false, result: picked }
      : { label: 'Pick a result', disabled: true, result: null }
  }
  if (resultMode === 'derived' && derived) return { label: `End as ${END_WORD[derived] || derived}`, disabled: false, result: undefined }
  return { label: 'End the match', disabled: false, result: undefined }
}
