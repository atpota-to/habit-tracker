// The 96×32 mini lane an option row carries (New-1-Kind.dc.html): a sample of
// the MARK this option would draw, in grey — colour names a track, and there
// is no track here to name.
//
// The artboard gives one mark set per shape (bars, ticks, yes/no squares,
// rating steps, clips, note flags, choice flags, dataset rows, a project
// region with diamonds), and this file carries those geometries verbatim.
// Pass `kind` to pick one; the default is the artboard's bar set.
//
// Presentational and decorative: it is aria-hidden, and its marks are SPANS,
// not the `mt/timeline/Mark` component, because an option row is itself a
// <button> and a button cannot contain one. The classes are the engine's own
// (§B.5) inside an element carrying data-label, which resolves --mt-label
// once. Geometry only inline, per §B — no colour, no font, no border.

// left, bottom, width, height — the artboard's own numbers.
const m = (l, b, w, h, cls, tint) => ({ l, b, w, h, cls, tint })

const BARS = [
  m(4, 4, 14, 10, 'mt-mark--bar'),
  m(22, 4, 14, 20, 'mt-mark--bar'),
  m(40, 4, 14, 14, 'mt-mark--bar'),
  m(58, 4, 14, 24, 'mt-mark--bar'),
  m(76, 4, 14, 8, 'mt-mark--bar'),
]

const TICKS = [
  ...[0, 1, 2, 3, 4].map((k) => m(6 + k * 8, 10, 3, 12, 'mt-mark--tick')),
  ...[5, 6, 7].map((k) => m(6 + k * 8, 10, 3, 12, 'mt-mark--tick mt-mark--ghost')),
]

const YESNO = [
  m(4, 11, 10, 10, 'mt-mark--yes'),
  m(22, 11, 10, 10, 'mt-mark--yes'),
  m(40, 11, 10, 10, 'mt-mark--no'),
  m(58, 11, 10, 10, 'mt-mark--yes'),
  m(76, 11, 10, 10, 'mt-mark--yes'),
]

const STEPS = [
  m(4, 12, 14, 3, 'mt-mark--step'),
  m(22, 20, 14, 3, 'mt-mark--step'),
  m(40, 8, 14, 3, 'mt-mark--step'),
  m(58, 16, 14, 3, 'mt-mark--step'),
  m(76, 24, 14, 3, 'mt-mark--step'),
]

const CLIPS = [
  m(4, 10, 22, 12, 'mt-mark--clip'),
  m(30, 10, 34, 12, 'mt-mark--clip', 0.7),
  m(68, 10, 16, 12, 'mt-mark--clip', 0.45),
]

// A flag is a 2px stem with a stub at its head; the engine's .mt-mark--flag
// draws the stem 5px into a 12px hit box, so the box sits 5px left of it.
const NOTES = [
  m(9, 6, 12, 22, 'mt-mark--flag'),
  m(14, 22, 8, 6, 'mt-mark--bar'),
  m(47, 6, 12, 22, 'mt-mark--flag'),
  m(52, 22, 8, 6, 'mt-mark--bar'),
]

const CHOICE = [
  m(9, 6, 12, 22, 'mt-mark--flag'),
  m(14, 20, 8, 8, 'mt-mark--no'),
  m(47, 6, 12, 22, 'mt-mark--flag'),
  m(52, 20, 8, 8, 'mt-mark--no'),
]

const ROWS = [
  m(4, 6, 88, 5, 'mt-mark--row'),
  m(4, 14, 88, 5, 'mt-mark--row'),
  m(4, 22, 88, 5, 'mt-mark--row'),
]

const GAME = [
  m(4, 5, 22, 22, 'mt-mark--game'),
  m(34, 5, 28, 22, 'mt-mark--game'),
  m(70, 5, 22, 22, 'mt-mark--game'),
]

const PROJECT = [
  m(0, 13, 96, 6, 'mt-mark--region-plan'),
  m(0, 13, 44, 6, 'mt-mark--region'),
  m(22, 10, 11, 11, 'mt-mark--diamond'),
  m(70, 10, 11, 11, 'mt-mark--diamond-plan'),
]

const SHAPES = {
  bars: BARS,
  ticks: TICKS,
  yesno: YESNO,
  steps: STEPS,
  clips: CLIPS,
  notes: NOTES,
  choice: CHOICE,
  rows: ROWS,
  game: GAME,
  project: PROJECT,
}

/**
 * The shape a preset would draw in a lane. `substrate` + `inputMethod` are the
 * two axes the data model already carries, so no new vocabulary is invented.
 */
export function shapeOf(preset) {
  if (!preset) return 'bars'
  const s = preset.substrate
  if (s === 'time') return 'clips'
  if (s === 'dataset') return 'rows'
  if (s === 'game') return 'game'
  if (s === 'project') return 'project'
  if (s === 'list') return preset.inputMethod === 'choice' ? 'choice' : 'notes'
  if (preset.inputMethod === 'toggle') return 'yesno'
  if (preset.inputMethod === 'counter') return 'ticks'
  if (preset.inputMethod === 'rating') return 'steps'
  return 'bars'
}

export default function MiniLane({ kind = 'bars' }) {
  const marks = SHAPES[kind] || BARS
  return (
    <span className="mt-opt-lane" data-label="grey" aria-hidden="true">
      {marks.map((b, i) => (
        <span
          key={i}
          className={`mt-mark ${b.cls}`}
          style={{
            left: `${b.l}px`,
            bottom: `${b.b}px`,
            width: `${b.w}px`,
            height: `${b.h}px`,
            ...(b.tint ? { '--mt-tint': b.tint } : null),
          }}
        />
      ))}
    </span>
  )
}
