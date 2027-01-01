// The splash's markup (spec §10.5 "Loading", §3.5 "Motion"): the mark with
// the app's name under it and a line for words, drawn so the mark's parts
// can move: the sheets fan out from the foot, the E's days are ticked one
// after another, and a wave then runs through them for as long as the wait
// lasts (splash.css; nothing moves under reduced motion).
//
// A string, not a component, because it is needed before React is: Vite
// writes it into index.html (vite.config.js#bootSplash), so a slow first
// load paints it while the app's code is still on its way, and the app then
// takes that same node over rather than drawing a second one, so the motion
// never starts again under the eye (app/splash.js, which also makes the node
// where a page came without it). The drawing is brandMark.js's, as every
// form of the mark is; only the motion's hooks are added here:
//
//   --px, --py   the point the sheets turn about (MARK_PIVOT), on the svg
//   --turn       how far a sheet is turned, on its group
//   --n          a day's place in the E, reading order (0 on), on its rect
//
// Pure: it imports the drawing and nothing else. Decorative (aria-hidden):
// the page under it says what is happening to a screen reader.
import { MARK_CELL, MARK_CELLS, MARK_PIVOT, MARK_SHADOW, MARK_SHADOW_REGION, MARK_SHEET, MARK_SHEETS, MARK_SIZE, sheetTurn, stackTransform } from './brandMark.js'

export const SPLASH_ID = 'boot-splash'
export const SPLASH_WORDS_ID = 'boot-splash-words'

const esc = (v) => String(v).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;')

/** How many days the E has: the wave's length (splash.css reads --days). */
export const SPLASH_DAYS = MARK_CELLS.filter((c) => c.paint !== 'cell').length

/**
 * The mark alone, its parts hooked for motion: an <svg> string.
 * `id` names its shadow filter (unique where two share a page).
 */
export function splashMarkSvg({ id = SPLASH_ID } = {}) {
  const { x, y, width, height, rx } = MARK_SHEET
  const r = MARK_SHADOW_REGION
  const shadow = `${id}-shadow`
  const front = MARK_SHEETS[MARK_SHEETS.length - 1]
  const sheet = (paint, turn) => `<rect class="splash__turn splash__${paint}" x="${x}" y="${y}" width="${width}" height="${height}" rx="${rx}" transform="${sheetTurn(turn)}"/>`
  const cell = (c, cls, extra = '') => `<rect class="${cls}" x="${c.x}" y="${c.y}" width="${MARK_CELL.size}" height="${MARK_CELL.size}" rx="${MARK_CELL.rx}"${extra}/>`
  const out = [
    `<svg viewBox="0 0 ${MARK_SIZE} ${MARK_SIZE}" focusable="false" style="--px:${MARK_PIVOT[0]}px;--py:${MARK_PIVOT[1]}px;--days:${SPLASH_DAYS}">`,
    `<defs><filter id="${shadow}" x="${r.x}" y="${r.y}" width="${r.width}" height="${r.height}" filterUnits="userSpaceOnUse"><feDropShadow class="splash__shadow" dx="${MARK_SHADOW.dx}" dy="${MARK_SHADOW.dy}" stdDeviation="${MARK_SHADOW.blur}"/></filter></defs>`,
    `<g transform="${stackTransform()}">`,
  ]
  MARK_SHEETS.forEach(({ paint, turn }, i) => {
    // As BrandMark draws it: the shadow's group isn't turned, so every
    // shadow falls the same way, and the sheet is drawn again over it.
    out.push(`<g class="splash__sheet" style="--turn:${turn}deg;--k:${i}"><g filter="url(#${shadow})">${sheet(paint, turn)}</g>${sheet(paint, turn)}</g>`)
  })
  out.push(`<g class="splash__turn splash__cells" style="--turn:${front.turn}deg;--k:${MARK_SHEETS.length - 1}" transform="${sheetTurn(front.turn)}">`)
  let n = 0
  for (const c of MARK_CELLS) {
    // Every cell is there, empty; a day of the E is drawn over its own.
    out.push(cell(c, 'splash__cell'))
    if (c.paint !== 'cell') out.push(cell(c, `splash__day splash__${c.paint}`, ` style="--n:${n++}"`))
  }
  out.push('</g>', '</g>', '</svg>')
  return out.join('')
}

/**
 * The splash: the mark on its tile, `name` under it, and the words' line
 * (empty: app/splash.js writes "Updating the app" there). Hidden until the
 * stylesheet shows it (html[data-splash]), so a page whose styles are still
 * loading never draws it bare.
 *
 * `carried` is what the line says, before any code can write there, on a
 * page that took over from one already saying it (html[data-splash=
 * "carried"]: the build an update reloaded into), so the words don't blink
 * across the reload; app/splash.js drops it with its first words. `words`
 * is the line written in from the start (the gallery's).
 */
export function splashHtml({ name = '', words = '', carried = '', id = SPLASH_ID, wordsId = SPLASH_WORDS_ID } = {}) {
  return [
    `<div id="${id}" class="splash" aria-hidden="true" hidden>`,
    '<div class="splash__in">',
    `<div class="splash__tile">${splashMarkSvg({ id })}</div>`,
    `<p class="splash__name">${esc(name)}</p>`,
    `<p class="splash__words" id="${wordsId}"${carried ? ` data-carried="${esc(carried)}"` : ''}>${esc(words)}</p>`,
    '</div>',
    '</div>',
  ].join('')
}
