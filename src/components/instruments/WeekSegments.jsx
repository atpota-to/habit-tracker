// A row of day segments — the micro-gauge for streaks/consistency on
// instrument tiles and feed cards. `cells` is an array of 0..1 intensities
// (0 = missed, 1 = kept, in-between = partial); index order is oldest→today.
export default function WeekSegments({ cells = [] }) {
  return (
    <div className="instr-seg" aria-hidden="true">
      {cells.map((v, i) => (
        <i key={i} className={v >= 1 ? 'f' : v > 0 ? 'p' : ''} />
      ))}
    </div>
  )
}
