// The app's mark (D-42): a sheet set down at a tilt on two sheets of paper,
// its filled cells an E in five tracker colours, on the check-in's tile.
// The drawing is brandMark.js, shared with the icons, the share card and the
// kit in brand/; this draws it with the --brand-* tokens.
//
//   size   the tile's side in px (34: the sidebar and the sign-in pages)
//
// Decorative: it always sits beside the app's name, so it has no name of its
// own (aria-hidden). The tile is --checkin with the ring every solid gets in
// dark, so there it is the lifted grey, not a hole in the page.
import { useId } from 'react'
import { MARK_CELL, MARK_CELLS, MARK_SHADOW, MARK_SHADOW_REGION, MARK_SHEET, MARK_SHEETS, MARK_SIZE, sheetTurn, stackTransform } from './brandMark.js'
import s from './BrandMark.module.css'

const FRONT = MARK_SHEETS[MARK_SHEETS.length - 1]

export default function BrandMark({ size = 34, className }) {
  // Two marks can share a page (the sidebar's and a screen's), so the shadow
  // filter's id is this one's own. No colons: it is read inside url().
  const shadow = `mark-shadow-${useId().replace(/:/g, '')}`
  return (
    <span className={[s.mark, className].filter(Boolean).join(' ')} style={{ '--mark-size': `${size}px` }} aria-hidden="true">
      <svg viewBox={`0 0 ${MARK_SIZE} ${MARK_SIZE}`} focusable="false">
        <defs>
          <filter id={shadow} {...MARK_SHADOW_REGION} filterUnits="userSpaceOnUse">
            <feDropShadow className={s.shadow} dx={MARK_SHADOW.dx} dy={MARK_SHADOW.dy} stdDeviation={MARK_SHADOW.blur} />
          </filter>
        </defs>
        <g transform={stackTransform()}>
          {MARK_SHEETS.map(({ paint, turn }) => (
            // The filter sits on a group that isn't turned, so every shadow
            // falls the same way; the sheet is drawn again over it.
            <g key={paint}>
              <g filter={`url(#${shadow})`}>
                <rect {...MARK_SHEET} className={s[paint]} transform={sheetTurn(turn)} />
              </g>
              <rect {...MARK_SHEET} className={s[paint]} transform={sheetTurn(turn)} />
            </g>
          ))}
          <g transform={sheetTurn(FRONT.turn)}>
            {MARK_CELLS.map((cell) => (
              <rect key={`${cell.x}-${cell.y}`} x={cell.x} y={cell.y} width={MARK_CELL.size} height={MARK_CELL.size} rx={MARK_CELL.rx} className={s[cell.paint]} />
            ))}
          </g>
        </g>
      </svg>
    </span>
  )
}
