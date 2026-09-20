import { Fragment, useRef } from 'react'
import { cx } from '../cx.js'
import Ruler from './Ruler.jsx'
import Track from './Track.jsx'
import Lane from './Lane.jsx'
import Playhead from './Playhead.jsx'
import { ZOOMS, windowFor, nowX as nowXOf } from '../../../utils/timeline.js'

// The playhead tag's width as a fraction of the lanes area — ~62px of the
// ~294px a 390px phone gives. Geometry, not a token: nothing else measures it.
const TAG_SPAN = 0.21
// A ruler label's own width, the same way: ~24px of that 294.
const LABEL_SPAN = 0.08

/**
 * The multitrack — MULTITRACK §B.5, §C, §E.
 *
 * Ruler, one Track per track, one playhead over the lot. Presentational: it is
 * handed `tracks` and `marksByTrack` (from `utils/timeline.js#marksFor`) and
 * calls back; it never reads a store.
 *
 * `size='mini'` is the profile / wizard / feed-inspector multitrack (shorter
 * lanes, no mark labels). Pinching with two pointers steps the zoom — the
 * discoverable path is the dock's zoom words, which call the same `onZoom`.
 *
 * @param {Array}  tracks  [{ uri, name, reading, live, color, scrub?, cols? }]
 * @param {Array}  [groups]  [{ key, label, tracks }] — the same tracks in
 *   folders, each group opening on a 24px caps divider. Pass this INSTEAD of
 *   `tracks`; the divider is part of the block, so the board keeps one ruler,
 *   one playhead and the pinch.
 * @param {object} marksByTrack  { [uri]: Mark[] }
 * @param {Function} [onTapToday]  (uri) => void — a tap in the today column
 *   (a counter steps, a toggle flips: §E.4), distinct from `onTapLane`.
 * @param {number} [groupInset]  how far a folder divider is indented. The
 *   label column and the divider are separate measures: a board may widen its
 *   names without pushing the dividers off the gutter, so this defaults to
 *   the CSS gutter rather than to `labelCol`.
 * @param {'auto'|'long'} [rulerLabelStyle]  'long' dates every column.
 * @param {boolean} [decorative]  draw the marks as a picture: no tab stops,
 *   no press (the landing page's sample week). The lanes forward it.
 */
export function Timeline({
  zoom = 'week',
  anchor,
  now = new Date(),
  window: win,
  tracks = [],
  groups = null,
  marksByTrack = {},
  onSelect,
  selected = null,
  onZoom,
  onShift,
  onToday,
  onOpenTrack,
  onTapLane,
  onTapToday,
  onScrub,
  labelCol,
  groupInset,
  size = 'full',
  rulerLabels = true,
  rulerLabel = 'Track',
  rulerLabelStyle = 'auto',
  playheadLabel,
  decorative = false,
  className,
}) {
  const w = win || windowFor(zoom, anchor || now, now)
  const n = w.cols.length || 1
  const x = nowXOf(w, now)
  const todayCol = w.cols.findIndex((c) => c.today)
  // The playhead's NOW tag hangs over the ruler. The ruler drops the label of
  // the column it lands in — the tag IS that column's label — never the other
  // way round (§C.1). The tag hangs to the LEFT of the line (Playhead flips
  // it right only near the left edge), so early in a day it covers the column
  // BEFORE today and later in the day today's own.
  const tag = playheadLabel ?? (size === 'mini' ? '' : 'NOW')
  // The tag's own box, as a fraction of the lanes area: roughly 62px of a
  // phone's ~294px. It hangs to the LEFT of the line, except near the left
  // edge where Playhead flips it right. A ruler label is left-aligned in its
  // cell, so a label is hidden when its CELL STARTS inside that box — which
  // is the pair of columns the tag lands across on a phone week, and the one
  // column it fits inside elsewhere.
  const tagLo = !tag || x == null ? null : x < 0.2 ? x : Math.max(0, x - TAG_SPAN)
  const tagHi = tagLo == null ? null : x < 0.2 ? Math.min(1, x + TAG_SPAN) : x
  // A label is LEFT-aligned in its cell and has WIDTH (~24px of the ~294px
  // lanes area), so a label whose cell starts just BEFORE the tag still runs
  // under it — the day ruler's "09:00" printing its glyph bottoms below the
  // black box. The blank range therefore opens one label-width early, and
  // that one rule covers the tag hanging left and flipped right alike.
  const tagFrom = tagLo == null ? -1 : Math.max(0, Math.ceil((tagLo - LABEL_SPAN) * n))
  const tagTo = tagLo == null ? -1 : Math.min(n - 1, Math.ceil(tagHi * n) - 1)
  const col = labelCol == null ? null : Number(labelCol)
  const inset = groupInset == null ? null : Number(groupInset)
  const pinch = useRef(null)

  function onPointerDown(e) {
    if (!onZoom) return
    const p = pinch.current || (pinch.current = new Map())
    p.set(e.pointerId, e.clientX)
    if (p.size === 2) {
      const [a, b] = [...p.values()]
      pinch.current.start = Math.abs(a - b)
    }
  }
  function onPointerMove(e) {
    const p = pinch.current
    if (!onZoom || !p || p.size !== 2 || !p.start) return
    p.set(e.pointerId, e.clientX)
    const [a, b] = [...p.values()]
    const d = Math.abs(a - b)
    const i = ZOOMS.indexOf(zoom)
    if (d > p.start * 1.5 && i > 0) {
      p.start = d
      onZoom(ZOOMS[i - 1])
    } else if (d < p.start * 0.66 && i < ZOOMS.length - 1) {
      p.start = d
      onZoom(ZOOMS[i + 1])
    }
  }
  function onPointerUp(e) {
    const p = pinch.current
    if (!p) return
    p.delete(e.pointerId)
    if (p.size < 2) p.start = null
  }

  return (
    <div
      className={cx('mt-tl', size === 'mini' && 'mt-tl--mini', className)}
      style={col != null ? { '--mt-labelcol': `${col}px` } : undefined}
      onPointerDown={onZoom ? onPointerDown : undefined}
      onPointerMove={onZoom ? onPointerMove : undefined}
      onPointerUp={onZoom ? onPointerUp : undefined}
      onPointerCancel={onZoom ? onPointerUp : undefined}
    >
      {rulerLabels ? (
        <Ruler
          zoom={w.zoom}
          window={w}
          now={now}
          labelCol={col}
          label={rulerLabel}
          labels={rulerLabelStyle}
          tagFrom={tagFrom}
          tagTo={tagTo}
          onShift={onShift}
          onToday={onToday}
        />
      ) : null}

      {(groups || [{ key: '_', label: null, tracks }]).map((g) => (
        <Fragment key={g.key ?? g.label ?? '_'}>
          {g.label ? (
            <div className="mt-tl-group" style={inset != null ? { paddingLeft: `${inset}px` } : undefined}>
              {g.label}
            </div>
          ) : null}
          {(g.tracks || []).map((t) => (
            <Track
              key={t.uri}
              label={t.name}
              reading={t.reading}
              live={t.live}
              color={t.color}
              labelCol={col}
              onOpen={onOpenTrack ? () => onOpenTrack(t.uri) : undefined}
            >
              <Lane
                marks={marksByTrack[t.uri] || []}
                color={t.color}
                cols={n}
                todayCol={todayCol}
                selected={selected}
                onSelect={onSelect}
                onTap={onTapLane ? () => onTapLane(t.uri) : undefined}
                onTapToday={onTapToday && t.tapToday ? () => onTapToday(t.uri) : undefined}
                onScrub={t.scrub && onScrub ? (v) => onScrub(t.uri, v) : undefined}
                scrub={t.scrub}
                decorative={decorative}
                ariaLabel={t.scrub ? `Log ${t.name} for today — drag or use the arrow keys` : undefined}
              />
            </Track>
          ))}
        </Fragment>
      ))}

      <Playhead x={x} label={tag} inset={col ?? 'var(--mt-labelcol)'} />
    </div>
  )
}

export default Timeline
