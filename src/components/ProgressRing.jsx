import Progress from './grain/Progress.jsx'

// Progress toward a target. `value` is 0..1.
//
// GRAIN: circles are banned — a retired shape kept at this path for its call
// sites, reimplemented over the `Progress` primitive: a 1u row whose fill IS the
// bar and whose percentage reads in the accent (it is derived). What used to sit
// inside the ring (`children`) becomes the row's label. `size`, `stroke` and
// `color` are accepted for compatibility and ignored.
export default function ProgressRing({ value = 0, size, stroke, color, children, label, className }) {
  const pct = Math.max(0, Math.min(1, Number(value) || 0)) * 100
  return <Progress value={pct} max={100} label={children ?? label} className={className} />
}
