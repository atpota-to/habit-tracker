// Standard darts Cricket scoring engine — pure, offline, device-independent.
//
// A Cricket match is a game session (…entry, trackerKind 'game', entryMode
// 'cricket') whose `rounds[]` are TURNS in index order. Each turn belongs to one
// side: the thrower's marks ride `round.fields` (`[{key:'n20', value:2}, …]` = mark
// counts added that turn), the opponent's turn uses `round.oppFields`. Which array
// is populated encodes the side; order encodes turn sequence.
//
// Rules implemented (standard Cricket):
//   - Targets are 20,19,18,17,16,15 and Bull (25). Three marks CLOSE a number.
//   - Marks beyond the 3rd on a number score points equal to the number's face
//     value (Bull = 25) — but ONLY while the OPPONENT has not also closed it.
//   - A side wins when it has closed ALL numbers AND its points ≥ the opponent's.
// Per-turn granularity is score-exact: an opponent can't close mid-your-turn.

// Target columns, high→low display order; Bull last. Owned here (the engine is the
// source of truth); gamePresets imports these to seed the roundFields.
export const CRICKET_TARGETS = [20, 19, 18, 17, 16, 15]
export const CRICKET_KEYS = [...CRICKET_TARGETS.map((n) => `n${n}`), 'bull']

export const MARKS_TO_CLOSE = 3

// Face value of a target key ('n20' → 20, 'bull' → 25).
export function faceValue(key) {
  if (key === 'bull') return 25
  const n = Number(String(key).replace(/^n/, ''))
  return Number.isFinite(n) ? n : 0
}

const blankSide = () => ({
  marks: Object.fromEntries(CRICKET_KEYS.map((k) => [k, 0])),
  points: 0,
})

const isClosed = (side, key) => (side.marks[key] || 0) >= MARKS_TO_CLOSE

// Apply one turn's marks for `side`, scoring overflow against `other`'s closed set.
function applyTurn(side, other, fieldValues) {
  for (const fv of fieldValues || []) {
    const key = fv?.key
    if (key == null || !(key in side.marks)) continue
    const m = Math.max(0, Math.floor(Number(fv.value) || 0))
    if (!m) continue
    const current = side.marks[key]
    const toClose = Math.min(m, MARKS_TO_CLOSE - current)
    side.marks[key] = current + Math.max(0, toClose)
    const overflow = m - Math.max(0, toClose)
    if (overflow > 0 && !isClosed(other, key)) {
      side.points += overflow * faceValue(key)
    }
  }
}

// Fold a session's rounds (in index order) into both sides' Cricket state.
export function cricketState(session) {
  const rounds = session?.value?.rounds || session?.rounds || []
  const mine = blankSide()
  const opp = blankSide()
  // Rounds are appended in play order; sort by index defensively.
  const ordered = [...rounds].sort((a, b) => (a?.index ?? 0) - (b?.index ?? 0))
  for (const r of ordered) {
    if (Array.isArray(r?.fields) && r.fields.length) applyTurn(mine, opp, r.fields)
    if (Array.isArray(r?.oppFields) && r.oppFields.length) applyTurn(opp, mine, r.oppFields)
  }
  const decorate = (s) => {
    const closedCount = CRICKET_KEYS.filter((k) => s.marks[k] >= MARKS_TO_CLOSE).length
    return { ...s, closedCount, allClosed: closedCount === CRICKET_KEYS.length }
  }
  return { mine: decorate(mine), opp: decorate(opp), keys: CRICKET_KEYS }
}

// Has either side satisfied the win condition (all closed + points lead)? Used to
// prompt ending the match.
export function cricketDecided(session) {
  const { mine, opp } = cricketState(session)
  return (mine.allClosed && mine.points >= opp.points) || (opp.allClosed && opp.points >= mine.points)
}

// Derive the outcome for the logged player ('win' | 'loss' | 'draw' | null).
// Uses the standard win condition; if neither side has legally won (an early
// call), falls back to the points leader. null only for an empty match.
export function deriveCricketResult(session) {
  const { mine, opp } = cricketState(session)
  const anyPlay =
    mine.closedCount || opp.closedCount || mine.points || opp.points
  if (!anyPlay) return null

  const mineWins = mine.allClosed && mine.points >= opp.points
  const oppWins = opp.allClosed && opp.points >= mine.points
  if (mineWins && !oppWins) return 'win'
  if (oppWins && !mineWins) return 'loss'
  if (mineWins && oppWins) {
    if (mine.points > opp.points) return 'win'
    if (opp.points > mine.points) return 'loss'
    return 'draw'
  }
  // Neither legally won (game called early) → points leader takes it.
  if (mine.points > opp.points) return 'win'
  if (opp.points > mine.points) return 'loss'
  return 'draw'
}

// Render a mark count as its Cricket glyph: 1 = ╱, 2 = ✕, 3+ = ⊘ (closed).
export function markGlyph(count) {
  const c = Math.max(0, Math.floor(Number(count) || 0))
  if (c <= 0) return ''
  if (c === 1) return '╱'
  if (c === 2) return '✕'
  return '⊘'
}
