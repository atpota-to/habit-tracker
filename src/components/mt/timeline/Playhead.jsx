/**
 * The playhead — MULTITRACK §E.3.
 *
 * A 1px ink line at `x` (a 0..1 fraction of the lanes area) from the ruler to
 * the bottom of the last lane, with a reversed `NOW 14:32` tag right-aligned
 * to it. `inset` is the label column the lanes start after. It does not
 * animate: the screen re-renders it once a minute. Absent when now is outside
 * the window — render nothing rather than pinning it to an edge.
 */
export function Playhead({ x, label = 'NOW', inset = 'var(--mt-labelcol)' }) {
  if (x == null || !Number.isFinite(Number(x))) return null
  const f = Math.max(0, Math.min(1, Number(x)))
  const off = typeof inset === 'number' ? `${inset}px` : inset
  return (
    <div
      className="mt-playhead"
      style={{ left: `calc(${off} + (100% - ${off}) * ${f})` }}
      aria-hidden="true"
    >
      {label ? <span className="mt-playhead-tag">{label}</span> : null}
    </div>
  )
}

export default Playhead
