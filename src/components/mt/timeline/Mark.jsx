import { cx } from '../cx.js'
import { tintFor } from '../../../utils/labels.js'

/**
 * One mark in a lane — MULTITRACK §B.5, §E.2.
 *
 * A mark arrives from `utils/timeline.js#marksFor` in FRACTIONS (x across the
 * lane, y down it) and knows nothing about pixels. This is where the pixels
 * are: the per-kind inset the artboards draw, the fixed sizes (a 3px tick, a
 * 5px dataset row, a 14px diamond) and the record dot on a live clip.
 *
 * Colour is inherited: the lane carries `data-label` and the palette resolves
 * it to `--mt-label` once (20-timeline.css), so nothing here names a colour.
 * A time category's tint rides `--mt-tint` — an opacity number derived from
 * the category's order, not a colour.
 *
 * Every mark is a real <button> with an aria-label that reads
 * "Track, day, figure", so the lane is keyboard-reachable mark by mark.
 */

const PCT = (n) => `${(Math.max(0, Math.min(1, Number(n) || 0)) * 100).toFixed(4)}%`

// The inset each kind takes inside its column (px), straight off the artboards.
const INSET = { bar: 6, clip: 3, row: 6, step: 4, game: 3, region: 0, 'region-plan': 0 }

function spanStyle(m, inset) {
  const w = Math.max(0, (m.x1 ?? m.x0) - m.x0)
  if (!inset) return { left: PCT(m.x0), width: PCT(w) }
  return { left: `calc(${PCT(m.x0)} + ${inset}px)`, width: `calc(${PCT(w)} - ${inset * 2}px)` }
}

function vertStyle(m) {
  if (m.y0 == null) return {}
  if (m.y1 == null) return { top: PCT(m.y0) }
  return { top: PCT(m.y0), height: PCT(Math.max(0, m.y1 - m.y0)) }
}

export function Mark({ m, color = null, selected = false, onSelect, tabIndex, vfill = true }) {
  if (!m) return null
  const kind = m.kind
  const style = {}
  let inner = null

  if (kind === 'bar' || kind === 'clip' || kind === 'region' || kind === 'region-plan' || kind === 'step' || kind === 'game') {
    // `vfill={false}`: the row owns the mark's height, not the mark (a clip in
    // a 34px day row is 16px, 28px on today — 20-timeline.css). Without it the
    // inline top/height computed from the lane's fractions would win.
    Object.assign(style, spanStyle(m, INSET[kind] ?? 0), vfill ? vertStyle(m) : {})
  }

  if ((kind === 'bar' || kind === 'step') && m.label != null && m.label !== '') {
    inner = <span className="mt-mark-label">{m.label}</span>
  }

  if (kind === 'clip' && m.live) {
    inner = <span className="mt-dot" aria-hidden="true" />
  }

  if (kind === 'game') {
    style.width = `calc(16px + ${Math.max(0, Number(m.count) || 0) * 6}px)`
    style.maxWidth = `calc(${PCT(Math.max(0, (m.x1 ?? m.x0) - m.x0))} - 6px)`
    // The result letter sits beside the block, and in the LAST column there is
    // nothing to its right but the lane's clip — so there it reverses to the
    // block's left, the way a flag's stub does (§E.2 stubEnd).
    const atEnd = (m.x1 ?? m.x0) >= 0.999
    if (m.stub) {
      inner = <span className={cx('mt-mark-label', atEnd && 'mt-mark-label--end')}>{m.stub}</span>
    }
  }

  if (kind === 'tick') {
    // 3×14px per unit from the column's left, 4.6px apart (max 12 drawn).
    Object.assign(style, {
      left: `calc(${PCT(m.x0)} + 4px + ${(Number(m.index) || 0) * 4.6}px)`,
      top: PCT(m.y0 ?? 0),
    })
    if (m.stub) inner = <span className="mt-mark--flag-stub">{m.stub}</span>
  }

  if (kind === 'yes' || kind === 'no') {
    const half = Math.max(0, ((m.x1 ?? m.x0) - m.x0) / 2)
    Object.assign(style, { left: `calc(${PCT(m.x0)} + ${PCT(half)} - 5px)`, top: PCT(m.y0 ?? 0) })
  }

  if (kind === 'flag') {
    Object.assign(style, { left: `calc(${PCT(m.x0)} - 6px)` }, vfill ? vertStyle(m) : {})
    // `stubEnd` (set by marksFor near the lane's right edge) lays the words
    // out to the LEFT of the stem, so the lane's clip cannot cut them
    // mid-word.
    inner = m.stub ? (
      <span className={cx('mt-mark--flag-stub', m.stubEnd && 'mt-mark--flag-stub-end')}>{m.stub}</span>
    ) : null
  }

  if (kind === 'row') {
    Object.assign(style, spanStyle(m, INSET.row), {
      top: `calc(${PCT(m.y0 ?? 0)} + ${(Number(m.index) || 0) * 9}px)`,
    })
    // Two stubs live on a row: the overflow count ("+3"), which sits under
    // the stack, and the first row's own words (§E.2), which sit BESIDE it —
    // reversed to its left when `stubEnd`, exactly as a flag's are.
    if (m.stub) {
      inner = (
        <span
          className={cx(
            'mt-mark-label',
            m.stubBeside && 'mt-mark-label--beside',
            m.stubBeside && m.stubEnd && 'mt-mark-label--end',
          )}
        >
          {m.stub}
        </span>
      )
    }
  }

  if (kind === 'diamond' || kind === 'diamond-plan') {
    // The 14px box is centred on its date, so a milestone on the lane's first
    // or last day would hang 7px past the edge and be cut in half — and with
    // it the name, which `labelEnd` right-aligns to the box. Clamping the box
    // inside the lane keeps both whole.
    Object.assign(style, {
      left: `max(0px, min(calc(${PCT(m.x0)} - 7px), calc(100% - 14px)))`,
      top: PCT(m.y0 ?? 0),
    })
    // The rotated square is the button's own ::before, so the label stays level.
    inner = m.label ? (
      <span
        className={cx('mt-mark-label', m.labelEnd && 'mt-mark-label--end')}
        data-above={m.above ? '' : undefined}
      >
        {m.label}
      </span>
    ) : null
  }

  if (m.tint != null) style['--mt-tint'] = tintFor(color, m.tint)

  return (
    <button
      type="button"
      className={cx(
        'mt-mark',
        `mt-mark--${kind}`,
        m.ghost && 'mt-mark--ghost',
        m.live && 'mt-mark--live',
        m.backfill && 'mt-mark--backfill',
        selected && 'mt-mark--sel',
      )}
      style={style}
      aria-label={m.aria || m.label || 'mark'}
      aria-pressed={onSelect ? selected : undefined}
      tabIndex={tabIndex}
      onClick={onSelect ? () => onSelect(m.id, m) : undefined}
    >
      {inner}
    </button>
  )
}

export default Mark
