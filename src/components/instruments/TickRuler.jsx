import { clamp } from '../../utils/grain.js'

// RETIRED SHAPE, GRAIN BODY. The Observatory's tick-marked, glowing ruler is
// gone; a reading against a target is now a 1u progress row — an accent-wash
// fill on paper with a 2px accent NOTCH at the target. (A derived value and a
// target notch are exactly the two things the accent is for.)
//
// New code should use `grain/Progress.jsx` (which also prints the derived
// percentage) or `grain/Bars.jsx`; this keeps `{ percent, target }` working for
// call sites that only want the bar.
export default function TickRuler({ percent = 0, target = null }) {
  const width = clamp(Number(percent) || 0, 0, 100)
  const notch = target == null ? null : clamp(Number(target) || 0, 0, 100)
  return (
    <div className="g-u g-u--bare g-u--flush g-progress" aria-hidden="true">
      <span className="g-fill" style={{ width: `${width}%` }} />
      {notch != null && <span className="g-mark" style={{ left: `${notch}%` }} />}
    </div>
  )
}
