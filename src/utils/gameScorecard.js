// A game's scorecard (pure): what a game tracker's page, its foot and its
// settings read (plan P6.6; data-map §2.11, §6.6, §6.7).
//
//   - the round form: one input per round field, for you and (in a match
//     against someone) for them; typed words in, the lexicon's round out
//     (`{ fields: [{ key, value | text | choice }], oppFields? }`, numbers as
//     scaled integers at the field's own precision);
//   - a match as it reads: the totals, its rounds as table rows;
//   - cricket: the grid of 20 down to 15 and the bull, both sides' marks,
//     the turn in progress;
//   - the record: played, won-lost-drew, the share won, the best, head to head;
//   - the opponents named before, most recent first;
//   - what is fixed in a game's settings once matches exist, and why.
//
// The scoring itself stays in utils/analytics.js and utils/cricket.js, the
// record and the end button in utils/game.js. Copy follows spec §7.

import { gameSessionTotal, isFinishedMatch } from './analytics.js'
import { CRICKET_KEYS, MARKS_TO_CLOSE, cricketState, faceValue, markGlyph } from './cricket.js'
import { fromStored, toStored, typedNumber, typedText } from './scale.js'
import { formatNum } from './format.js'
import { serializeFields } from './dataset.js'
import { matchRecord, recordLine, resultModeOf, scoreScale } from './game.js'

/** The words for the three results. */
export const RESULTS = [
  { value: 'win', label: 'Won' },
  { value: 'loss', label: 'Lost' },
  { value: 'draw', label: 'Drew' },
]

/** Who decides a match's result, as a setting: `[{ value, label }]` for a format. */
export function resultModes(format = 'versus') {
  return format === 'solo'
    ? [
        { value: 'manual', label: 'I pick it' },
        { value: 'none', label: 'No result' },
      ]
    : [
        // Short enough for one line in a third of a phone's row (390px).
        { value: 'derived', label: 'The scores' },
        { value: 'manual', label: 'I pick it' },
        { value: 'none', label: 'No result' },
      ]
}

/** Is it played against someone? */
export const isVersus = (tracker) => tracker?.value?.format !== 'solo'
/** Is it a darts cricket scorecard? */
export const isCricket = (tracker) => tracker?.value?.entryMode === 'cricket'

/** The round fields a round asks for (stored shape: `{ key, label, type, unit?, scale? }`). */
export function roundFieldsOf(tracker) {
  return (tracker?.value?.roundFields || []).filter((f) => f && f.key)
}

/** Under a score that isn't a number. */
export const NOT_A_SCORE = `A number, like 12 or ${formatNum(7.5)}`
/** Under Your score, when only theirs is typed. */
export const YOUR_SCORE_TOO = 'Fill in your score too'

const NUMERIC = new Set(['number', 'rating', 'duration', 'toggle'])
const isBlank = (v) => v == null || String(v).trim() === ''

/** A blank round form: `{ mine: { [key]: '' }, opp: { [key]: '' } }`. */
export function blankRound(fields = []) {
  const side = Object.fromEntries((fields || []).map((f) => [f.key, f.type === 'toggle' ? false : '']))
  return { mine: { ...side }, opp: { ...side } }
}

/**
 * Typed words → a number, or null ("12", "7.5", "7,5"). `opts` is the
 * viewer's `locale` and the column's `places` (scale.js#typedText).
 */
export function parseNumber(raw, opts) {
  if (typeof raw === 'number') return Number.isFinite(raw) ? raw : null
  const s = typedText(raw ?? '', opts)
  if (!s || !/^-?\d*\.?\d+$/.test(s)) return null
  const n = Number(s)
  return Number.isFinite(n) ? n : null
}

// How many places a column keeps.
const placesOf = (f) => (f?.type === 'number' || f?.type === 'duration' ? f.scale || 0 : 0)

function sideValues(fields, values, { locale } = {}) {
  const out = []
  for (const f of fields || []) {
    const raw = values?.[f.key]
    if (f.type === 'toggle') {
      if (raw === true) out.push({ key: f.key, value: 1 })
      continue
    }
    if (isBlank(raw)) continue
    if (f.type === 'text') out.push({ key: f.key, text: String(raw).trim().slice(0, 300) })
    else if (f.type === 'choice') out.push({ key: f.key, choice: String(raw) })
    else {
      const n = parseNumber(raw, { locale, places: placesOf(f) })
      if (n == null) continue
      out.push({ key: f.key, value: toStored(n, placesOf(f)) })
    }
  }
  return out
}

/**
 * The round a form makes, or null when nothing was typed:
 * `{ fields, oppFields? }`. The other side is left out solo, or when empty.
 *
 * @param {Array} fields  roundFieldsOf(tracker)
 * @param {{ mine, opp }} draft
 * @param {{ versus?: boolean, locale?: string }} [opts]  the viewer's locale reads what is typed
 */
export function roundFromDraft(fields = [], draft = {}, { versus = true, locale } = {}) {
  const mine = sideValues(fields, draft.mine, { locale })
  const opp = versus ? sideValues(fields, draft.opp, { locale }) : []
  if (!mine.length && !opp.length) return null
  const round = { fields: mine }
  if (opp.length) round.oppFields = opp
  return round
}

/** A past match's two scores as typed, `{ mine, theirs }`, as its one round; none without yours. */
export function pastRounds(v, { mine, theirs } = {}, { locale } = {}) {
  const key = v?.scoring?.key
  if (!key || isBlank(mine)) return []
  const scale = (v.roundFields || []).find((f) => f.key === key)?.scale || 0
  const score = (typed) => [{ key, value: toStored(typedNumber(typed, { locale, places: scale }) || 0, scale) }]
  return [{ fields: score(mine), ...(isBlank(theirs) ? {} : { oppFields: score(theirs) }) }]
}

/**
 * What each of a past match's two scores needs before it can be saved, as the
 * words under its field, `{ mine, theirs }`, '' where nothing: one no record
 * can hold (not a number, or too large), and yours when only theirs is typed,
 * since their score alone is no round (pastRounds).
 */
export function pastErrors(v, { mine, theirs } = {}, { locale } = {}) {
  const key = v?.scoring?.key
  if (!key) return { mine: '', theirs: '' }
  const scale = (v.roundFields || []).find((f) => f.key === key)?.scale || 0
  const why = (typed) => (isBlank(typed) || Number.isSafeInteger(toStored(typedNumber(typed, { locale, places: scale }), scale)) ? '' : NOT_A_SCORE)
  return { mine: isBlank(mine) && !isBlank(theirs) ? YOUR_SCORE_TOO : why(mine), theirs: why(theirs) }
}

/** Which typed values are not numbers (keys), per side: `{ mine: [], opp: [] }`. */
export function roundErrors(fields = [], draft = {}, { versus = true, locale } = {}) {
  const bad = (vals) => (fields || []).filter((f) => NUMERIC.has(f.type) && f.type !== 'toggle' && !isBlank(vals?.[f.key]) && parseNumber(vals[f.key], { locale, places: placesOf(f) }) == null).map((f) => f.key)
  return { mine: bad(draft.mine), opp: versus ? bad(draft.opp) : [] }
}

function sideDraft(fields, bag) {
  const out = {}
  for (const f of fields || []) {
    const fv = (bag || []).find((x) => x?.key === f.key)
    if (f.type === 'toggle') out[f.key] = !!fv && Number(fv.value) >= 1
    else if (!fv) out[f.key] = ''
    else if (f.type === 'text') out[f.key] = fv.text || ''
    else if (f.type === 'choice') out[f.key] = fv.choice || ''
    else out[f.key] = fv.value == null ? '' : String(fromStored(Number(fv.value) || 0, f.type === 'number' || f.type === 'duration' ? f.scale || 0 : 0))
  }
  return out
}

/** A stored round back into the form (to edit it). */
export function roundToDraft(fields = [], round) {
  return { mine: sideDraft(fields, round?.fields), opp: sideDraft(fields, round?.oppFields) }
}

/** One side of a round in words: "24", "Hole 3 · 4 strokes", or '' (nothing on that side). */
export function sideWords(fields = [], bag) {
  const parts = []
  for (const f of fields || []) {
    const fv = (bag || []).find((x) => x?.key === f.key)
    if (!fv) continue
    let v
    if (f.type === 'text') v = fv.text
    else if (f.type === 'choice') v = fv.choice
    else if (f.type === 'toggle') v = Number(fv.value) >= 1 ? f.label : ''
    else v = formatNum(fromStored(Number(fv.value) || 0, f.type === 'number' || f.type === 'duration' ? f.scale || 0 : 0))
    if (v == null || v === '') continue
    parts.push((fields || []).length === 1 || f.type === 'toggle' ? `${v}${f.unit && fields.length === 1 ? ` ${f.unit}` : ''}` : `${f.label} ${v}`)
  }
  return parts.join(' · ')
}

/**
 * A match's rounds as table rows, in play order: `[{ index, n, mine, opp }]`
 * (`n` from 1). A cricket turn reads its marks ("20 ╱╱ · Bull ╱").
 */
export function roundRows(tracker, session) {
  const fields = roundFieldsOf(tracker)
  const cricket = isCricket(tracker)
  const words = (bag) => (cricket ? cricketTurnWords(bag) : sideWords(fields, bag))
  return [...(session?.value?.rounds || [])]
    .sort((a, b) => (a?.index ?? 0) - (b?.index ?? 0))
    .map((r, i) => ({ index: r?.index ?? i, n: i + 1, mine: words(r?.fields), opp: words(r?.oppFields), round: r }))
}

/**
 * A match's totals: `{ mine, opp, mineText, oppText, line }` (real numbers;
 * null where there is nothing to add up). `line` reads "112 to 98", "112", or ''.
 */
export function matchTotals(tracker, session) {
  const v = tracker?.value || {}
  const versus = isVersus(tracker)
  let mine = null
  let opp = null
  if (isCricket(tracker)) {
    const cs = cricketState(session)
    mine = cs.mine.points
    opp = cs.opp.points
  } else if (v.scoring?.key || v.scoring?.aggregation === 'count') {
    const scale = scoreScale(tracker)
    mine = gameSessionTotal(session, v.scoring, { side: 'mine', scale })
    opp = versus ? gameSessionTotal(session, v.scoring, { side: 'opp', scale }) : null
  }
  const mineText = mine == null ? '' : formatNum(mine)
  const oppText = opp == null ? '' : formatNum(opp)
  const line = mineText && versus && oppText ? `${mineText} to ${oppText}` : mineText
  return { mine, opp, mineText, oppText, line }
}

/** What a score is counted in, for a total's unit: the scored field's unit, its name, or "points". */
export function totalUnit(tracker) {
  if (isCricket(tracker)) return 'points'
  const v = tracker?.value || {}
  if (v.scoring?.aggregation === 'count') return 'rounds'
  const f = (v.roundFields || []).find((x) => x.key === v.scoring?.key)
  return f?.unit || (f?.label ? String(f.label).toLowerCase() : 'points')
}

/* ------------------------------------------------------------------ cricket */

const CRICKET_LABEL = (key) => (key === 'bull' ? 'Bull' : String(faceValue(key)))

/** A cricket turn's marks in words: "20 ╱╱ · Bull ╱" ('' for an empty turn). */
export function cricketTurnWords(bag) {
  return (bag || [])
    .filter((fv) => CRICKET_KEYS.includes(fv?.key) && Number(fv.value) > 0)
    .map((fv) => `${CRICKET_LABEL(fv.key)} ×${Math.floor(Number(fv.value))}`)
    .join(' · ')
}

/** How many marks, in words: "No marks", "1 mark", "Closed". */
export function marksWords(n) {
  const c = Math.max(0, Math.floor(Number(n) || 0))
  if (c >= MARKS_TO_CLOSE) return 'Closed'
  if (!c) return 'No marks'
  return `${c} ${c === 1 ? 'mark' : 'marks'}`
}

/**
 * The cricket grid: `{ rows: [{ key, label, mine, opp, pending }], mine, opp }`
 * where each side is `{ marks, glyph, closed, words }` for that target and
 * `pending` is this turn's marks on it for the thrower. `mine`/`opp` at the
 * top carry the points and how many targets each has closed.
 *
 * @param {object} session  the match entry
 * @param {{ [key]: number }} pending  the turn in progress (useCricketTurn)
 * @param {'mine'|'opp'} thrower
 */
export function cricketGrid(session, pending = {}, thrower = 'mine') {
  const cs = cricketState(session)
  const side = (s, key) => {
    const marks = s.marks[key] || 0
    return { marks, glyph: markGlyph(marks), closed: marks >= MARKS_TO_CLOSE, words: marksWords(marks) }
  }
  const other = thrower === 'mine' ? cs.opp : cs.mine
  const rows = CRICKET_KEYS.map((key) => ({
    key,
    label: CRICKET_LABEL(key),
    mine: side(cs.mine, key),
    opp: side(cs.opp, key),
    pending: Math.max(0, Math.floor(Number(pending?.[key]) || 0)),
    // Marks past the third score only while the other side is still open on it.
    scores: (other.marks[key] || 0) < MARKS_TO_CLOSE,
  }))
  return {
    rows,
    mine: { points: cs.mine.points, closed: cs.mine.closedCount, allClosed: cs.mine.allClosed },
    opp: { points: cs.opp.points, closed: cs.opp.closedCount, allClosed: cs.opp.allClosed },
  }
}

/** The turn in progress in words, for the commit button: "Score 20 ×2 and Bull ×1". */
export function pendingWords(pending = {}) {
  const parts = CRICKET_KEYS.filter((k) => Number(pending?.[k]) > 0).map((k) => `${CRICKET_LABEL(k)} ×${Math.floor(Number(pending[k]))}`)
  if (!parts.length) return ''
  return parts.length === 1 ? parts[0] : `${parts.slice(0, -1).join(', ')} and ${parts[parts.length - 1]}`
}

/* ------------------------------------------------------------------ record */

/**
 * The Record section's rows: `[{ label, value }]` over finished matches only
 * (a match in play is not "played" yet): Played, Won, lost, drew, Won (%),
 * Best. Empty when nothing is finished.
 */
export function recordRows(tracker, entries = []) {
  const finished = (entries || []).filter(isFinishedMatch)
  if (!finished.length) return []
  const r = matchRecord(tracker, finished)
  const rows = [{ label: 'Played', value: String(finished.length) }]
  if (r.wins + r.losses + r.draws > 0) {
    rows.push({ label: r.draws ? 'Won, lost, drew' : 'Won, lost', value: recordLine(r.wins, r.losses, r.draws) })
    if (r.winPct != null) rows.push({ label: 'Won', value: `${r.winPct}%` })
  }
  if (r.bestText) rows.push({ label: tracker?.value?.scoring?.direction === 'low' ? 'Best (lowest)' : 'Best', value: r.bestText })
  return rows
}

/** Head to head: `[{ label: 'vs Ada', value: '1–1' }]`, most played first (opponents with a name). */
export function headToHeadRows(tracker, entries = []) {
  const finished = (entries || []).filter(isFinishedMatch)
  return matchRecord(tracker, finished).headToHead.map((h) => ({
    label: `vs ${h.opponent}`,
    value: recordLine(h.wins, h.losses, h.draws),
    games: h.games,
  }))
}

/** The opponents named before, most recent first, each once (at most `limit`). */
export function recentOpponents(entries = [], limit = 4) {
  const sorted = [...(entries || [])].sort((a, b) => String(b?.value?.startedAt || b?.value?.createdAt || '').localeCompare(String(a?.value?.startedAt || a?.value?.createdAt || '')))
  const out = []
  for (const e of sorted) {
    const o = String(e?.value?.opponent || '').trim()
    if (o && !out.some((x) => x.toLowerCase() === o.toLowerCase())) out.push(o)
    if (out.length >= limit) break
  }
  return out
}

/**
 * What a match's sheet shows for a stored value (its result, who it was
 * against) that changed under it, as a corrected round changes the winner: the
 * new one, unless you had changed yours.
 */
export const followStored = (shown, was, stored) => (shown === was ? stored : shown)

/** "vs Sam", "Solo" or "" for a match's head line. */
export function matchHead(tracker, session) {
  const opp = String(session?.value?.opponent || '').trim()
  if (opp) return `vs ${opp}`
  return isVersus(tracker) ? 'Against someone' : 'Solo'
}

/** The other side's name in a table head: the opponent's, else "Them". */
export function oppName(session) {
  return String(session?.value?.opponent || '').trim() || 'Them'
}

/* ---------------------------------------------------------------- settings */

/**
 * What a game's settings can still change once matches exist, and why the
 * rest is fixed (spec §7, "fixed once you log"): `{ count, format, cricket,
 * words }`. The format and a cricket scorecard are fixed by the first match
 * (past matches were played that way); a stored score column keeps its type
 * and precision; the scored column, who wins and who decides the result stay
 * open (past results stay as they were recorded).
 */
export function gameLocks(tracker, count = 0) {
  const n = Math.max(0, Number(count) || 0)
  const on = n > 0
  return {
    count: n,
    format: on,
    cricket: on && isCricket(tracker),
    words: on ? `Fixed once you play: ${n} ${n === 1 ? 'match is' : 'matches are'} scored this way.` : '',
  }
}

/** The numeric round fields a score can be added up from: `[{ value: key, label }]`. */
export function scoreFieldOptions(rows = []) {
  return serializeFields(rows)
    .filter((f) => ['number', 'rating', 'duration'].includes(f.type))
    .map((f) => ({ value: f.key, label: f.label }))
}

/** The result mode a draft shows: the stored one, else the default for its format. */
export function draftResultMode(config = {}) {
  const fmt = config.format === 'solo' ? 'solo' : 'versus'
  const valid = resultModes(fmt).map((m) => m.value)
  const mode = config.resultMode || resultModeOf({ value: { format: fmt } })
  return valid.includes(mode) ? mode : valid[0]
}

/* ------------------------------------------------------------ round undo */

const roundBody = (r) => {
  const out = { fields: (r?.fields || []).filter((f) => f && f.key != null) }
  const opp = (r?.oppFields || []).filter((f) => f && f.key != null)
  if (opp.length) out.oppFields = opp
  return out
}
const sameRound = (a, b) => JSON.stringify(roundBody(a)) === JSON.stringify(roundBody(b))

/**
 * The writes that put a deleted round back at `index` in a match whose
 * rounds are now `current` (rounds added since are kept after it): the store
 * edits rounds in place and appends at the end, so this is the in-place edits
 * from `index` on, then the appends. `[{ op: 'edit', index, round } |
 * { op: 'add', round }]`; empty when there is nothing to restore.
 *
 * @param {Array} current  the match's rounds now (in index order)
 * @param {object} removed  the round that was deleted
 * @param {number} index  where it was
 */
export function restoreRoundOps(current = [], removed, index) {
  if (!removed) return []
  const now = [...(current || [])].sort((a, b) => (a?.index ?? 0) - (b?.index ?? 0))
  const at = Math.max(0, Math.min(now.length, Number.isFinite(index) ? index : now.length))
  const target = [...now.slice(0, at), removed, ...now.slice(at)]
  const ops = []
  for (let k = 0; k < target.length; k++) {
    if (k < now.length) {
      if (!sameRound(now[k], target[k])) ops.push({ op: 'edit', index: k, round: roundBody(target[k]) })
    } else ops.push({ op: 'add', round: roundBody(target[k]) })
  }
  return ops
}
