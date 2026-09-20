import { cx } from '../cx.js'
import { labelOf } from '../../../utils/labels.js'
import Sw from '../Sw.jsx'

/**
 * One track row: the name column and its lane — MULTITRACK §B.5, §G.
 *
 * The label column carries a 10px tape swatch, the name in narrow caps and
 * one dim reading ("14.2 of 20 km"), plus the live line ("0:42 ●") while a
 * clock runs on this track. Tapping the label opens the solo view.
 */
export function Track({ label, reading, live, color = null, onOpen, labelCol, children, className }) {
  const lab = labelOf(color) || 'grey'
  const head = (
    <>
      <span className="mt-track-name">
        <Sw label={lab} />
        <span className="mt-ellipsis">{label}</span>
      </span>
      {reading ? <span className="mt-track-read">{reading}</span> : null}
      {live ? (
        <span className="mt-track-live">
          {live}
          <span className="mt-dot" aria-hidden="true" />
        </span>
      ) : null}
    </>
  )

  return (
    <div
      className={cx('mt-track', className)}
      data-label={lab}
      style={labelCol != null ? { gridTemplateColumns: `${labelCol}px 1fr` } : undefined}
    >
      {onOpen ? (
        <button type="button" className="mt-track-label" onClick={onOpen} aria-label={`Open ${label}`}>
          {head}
        </button>
      ) : (
        <div className="mt-track-label">{head}</div>
      )}
      {children}
    </div>
  )
}

export default Track
