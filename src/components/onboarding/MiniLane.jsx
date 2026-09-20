// The 96×32 mini lane an option row carries (New-1-Kind.dc.html): a sample
// week of marks, drawn in grey because no track has been made yet — colour
// names a track, and there is no track here to name.
//
// Presentational and decorative: it is aria-hidden, and its marks are SPANS,
// not the `mt/timeline/Mark` component, because an option row is itself a
// <button> and a button cannot contain one. The classes and the geometry are
// the engine's own (§B.5): `.mt-mark--bar` inside an element carrying
// data-label, which resolves --mt-label once.
//
// Geometry only inline, per §B — no colour, no border, no font.
const BARS = [
  { l: 4, b: 4, w: 14, h: 10 },
  { l: 22, b: 4, w: 14, h: 20 },
  { l: 40, b: 4, w: 14, h: 14 },
  { l: 58, b: 4, w: 14, h: 24 },
  { l: 76, b: 4, w: 14, h: 8 },
]

export default function MiniLane() {
  return (
    <span className="mt-opt-lane" data-label="grey" aria-hidden="true">
      {BARS.map((b) => (
        <span
          key={b.l}
          className="mt-mark mt-mark--bar"
          style={{ left: `${b.l}px`, bottom: `${b.b}px`, width: `${b.w}px`, height: `${b.h}px` }}
        />
      ))}
    </span>
  )
}
