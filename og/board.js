// The Board look of a link preview (D-44, docs/OG.md): a card model
// (src/utils/pagePreview.js) as a Satori element tree, 1200×630.
//
// A light page (--canvas). Left, an ink panel says who or what it is: the
// mark and the name at its head, then a face and a name, or a label and a
// title. Right, the record as the app's own board tiles: the tracker's tint,
// its emoji on a white tile, the figure in the display face, the week under
// it in the tracker's mark colour. No status colour, no gradients, no rules;
// the only colours are a tracker's own and the brand mark's.
//
// No JSX (the functions need no compile step) and nothing here reads a
// network: api/og.js gives it the model and, for a face, the picture already
// fetched as a data URL. Satori lays out with flexbox only, and every box
// with more than one child says `display: flex`. A text goes to Satori as
// one block, except one with a word Satori won't start a line with (`SHY`),
// which is laid out word by word (`flow`).
//
// Colours are literals that copy src/ui/tokens.css (hex is banned in src/;
// each names its token), the light values: an image can't follow the
// reader's theme.

import { APP_NAME } from '../src/constants/app.js'
import { customRoles } from '../src/utils/customColor.js'
import { markSvg } from '../src/ui/brandMark.js'
import { projectRoute } from '../src/utils/route.js'

export const el = (type, style, children) => ({ type, props: { style, ...(children !== undefined ? { children } : {}) } })
// An SVG node, whose attributes are its props (el() puts its second argument
// in `style`, which an SVG shape doesn't draw from). Satori writes the
// camelCase names as SVG's (strokeWidth → stroke-width).
export const svgEl = (type, attrs, children) => ({ type, props: { ...attrs, ...(children !== undefined ? { children } : {}) } })

export const WIDTH = 1200
export const HEIGHT = 630

const CANVAS = '#F7F6FA' // --canvas
const INK = '#17161D' // --ink, --checkin
const INK_2 = '#3E3C47' // --ink-2
const WHITE = '#FFFFFF' // --white
const ON_INK_DIM = '#C4C2CF' // --checkin-dim
const CHIP = '#2A2933' // --checkin-chip
const DIM = '#5C5A66' // --dim
const LINE = '#E2E0E8' // --line
const LINE_DASH = '#B9B7C3' // --line-dash
const RING = '#3A3944' // --line (dark): a face's ring on the ink panel
const FACE = '#E9E5FB' // --plum-tint: a face with no picture
const FACE_INK = '#4232A8' // --plum-ink

// The mark's paints (src/ui/brandMark.js), each the token beside it. On the
// ink panel its tile is the dark theme's --checkin, a step up from the ink,
// as the app draws the mark on its own dark surfaces.
const MARK = {
  tile: '#26252E', // --checkin (dark)
  sheet: '#FFFFFF', // --brand-sheet
  paper: '#D5D3DC', // --brand-paper
  paperFar: '#A9A7B3', // --brand-paper-far
  cell: '#E8E8E8', // --brand-cell
  brick: '#C8432B', // --brand-brick
  mustard: '#F2B53A', // --brand-mustard
  moss: '#1F7A50', // --brand-moss
  slate: '#2563C9', // --brand-slate
  plum: '#5B47D6', // --brand-plum
  shadow: '#000000', // --brand-shadow
}

// A label's light roles (--<label>-tint, -ink, -mark, -soft, -mid).
const LABELS = {
  brick: { tint: '#F9E1DB', ink: '#A8361F', mark: '#C8432B', soft: '#EDC4BA', mid: '#E9A99A' },
  slate: { tint: '#E0EAFA', ink: '#1F4C99', mark: '#2563C9', soft: '#C3D5F3', mid: '#9FBCEC' },
  mustard: { tint: '#FCEFCF', ink: '#7A5404', mark: '#A87508', soft: '#F3D998', mid: '#EDC66E' },
  moss: { tint: '#DDEFE5', ink: '#1C5E3D', mark: '#1F7A50', soft: '#A9D3BB', mid: '#8CC4A6' },
  plum: { tint: '#E9E5FB', ink: '#4232A8', mark: '#5B47D6', soft: '#D3CCF4', mid: '#B9AFF2' },
  kraft: { tint: '#EFE7DB', ink: '#6A5233', mark: '#8A6F4A', soft: '#DCCDB6', mid: '#C9B395' },
  grey: { tint: '#EEEEF2', ink: '#4A4954', mark: '#6B6A75', soft: '#D6D5DD', mid: '#BDBCC6' },
}

// A tile that is nobody's tracker (a share link's words, a group's line):
// the page's white with a hairline, its second voice the dim ink.
const PLAIN = { tint: WHITE, ink: DIM, mark: INK_2, soft: LINE, mid: LINE_DASH, edge: LINE }

/**
 * The roles a tile paints with for `color`: a label id's (own keys only), or
 * for a colour of the owner's own (a hex, D-37) the light roles the app
 * derives for it (utils/customColor.js), which hold the labels' contrast
 * rules; 'none' is the plain tile. Anything else is grey.
 */
export function rolesOf(color) {
  if (color === 'none') return PLAIN
  if (typeof color === 'string' && Object.hasOwn(LABELS, color)) return LABELS[color]
  const custom = customRoles(color)?.light
  return custom ? { tint: custom.tint, ink: custom.ink, mark: custom.mark, soft: custom.soft, mid: custom.mid } : LABELS.grey
}

// The app's faces (spec §3.4). A comma list, as CSS writes it (Satori takes
// a string, not an array); api/og.js loads the files under these names.
export const DISPLAY = 'Gabarito, "Gabarito Ext"'
export const TEXT = '"Rethink Sans", "Rethink Sans Ext"'

/* ==========================================================================
   Text
   ========================================================================== */

// Emoji and the marks that join them. A render with `plain` drops them all
// (api/og.js falls back to it when the emoji can't be fetched), so a card
// never fails for want of one.
const PICTO = /[\p{Extended_Pictographic}\p{Regional_Indicator}\u{1F3FB}-\u{1F3FF}\u{FE0F}\u{200D}\u{20E3}]/gu
const strip = (s) => String(s || '').replace(PICTO, '').replace(/\s+/g, ' ').trim()

const EM = 0.5 // these faces average 0.44 to 0.50 of an em a character in words
const WIDEST = 0.9 // a run of W's

const wordsOf = (text) => String(text || '').split(/\s+/).filter(Boolean)

// The lines a text takes at a size, filling lines word by word.
function linesOf(text, size, width) {
  const words = wordsOf(text)
  if (!words.length) return 0
  let lines = 1
  let x = 0
  for (const w of words) {
    const ww = w.length * size * EM
    if (x && x + size * EM + ww > width) {
      lines += 1
      x = ww
    } else {
      x += (x ? size * EM : 0) + ww
    }
    while (x > width) {
      lines += 1
      x -= width
    }
  }
  return lines
}

// The first of `sizes` at which the text takes `max` lines or fewer and its
// longest word fits a line whole; the smallest when none does. A text that
// will be laid out word by word (`flow`, below) is measured as it will be
// drawn, by its face's own widths: say the `family`, and the `tracking` (its
// letter spacing, in ems).
function fit(text, sizes, width, max, { family, tracking = 0 } = {}) {
  const words = wordsOf(text)
  if (family && SHY.test(String(text || ''))) {
    for (const size of sizes) {
      const spacing = tracking * size
      if (words.every((w) => widthOf(w, size, family, spacing) <= width) && rowsOf(words, size, width, family, spacing) <= max) return size
    }
    return sizes[sizes.length - 1]
  }
  const longest = Math.max(0, ...words.map((w) => w.length))
  for (const size of sizes) {
    if (longest * size * EM <= width && linesOf(text, size, width) <= max) return size
  }
  return sizes[sizes.length - 1]
}

// A figure's size: the largest at which it reads on one line, down to
// `floor`; below that it may take a second line (then a third, up to
// `most`) before it gets any smaller.
function fitFigure(value, sizes, width, most, { floor = 60, family, tracking = 0 } = {}) {
  const words = wordsOf(value)
  const flowed = family && SHY.test(String(value || ''))
  const longest = Math.max(0, ...words.map((w) => w.length))
  const fits = (size, lines) =>
    flowed
      ? words.every((w) => widthOf(w, size, family, tracking * size) <= width) && rowsOf(words, size, width, family, tracking * size) <= lines
      : longest * size * EM <= width && linesOf(value, size, width) <= lines
  for (let lines = 1; lines <= most; lines++) {
    for (const size of sizes) {
      if (lines < most && size < floor) break
      if (fits(size, lines)) return size
    }
  }
  return sizes[sizes.length - 1]
}

// Satori (@vercel/og 0.6.8) never starts a line with a word that begins with
// one of these marks: a line that comes to "@alex.bsky.team", "#running" or
// "- and so on" runs on past the edge of its box instead of turning, and a
// bio is full of them. A text with such a word is laid out by `flow`.
// (Nothing unseen in front of the word would do: neither face has a joiner,
// and a character no face has sends Satori to Google for a font. Tying the
// word to the one before it with a no-break space turns a row of handles
// into one word, which then breaks in the middle of a name.)
export const SHY = /\s[,.!?:\-@)>\]}%#]|[^\s\w.][@#>]/

// Each face's own advances for U+0020 to U+007E, in thousandths of an em:
// the latin files' `hmtx`, which scripts/check-link-previews.mjs holds these
// to. Satori measures a word as the sum of its characters', so a word's
// width here is the width the layout turns it on.
export const ADVANCES = {
  display:
    '260 284 419 698 565 799 644 215 352 352 436 670 293 370 286 507 570 371 524 542 596 542 568 506 556 568 286 292 670 670 670 545 865 651 586 691 655 529 511 710 671 265 557 639 493 859 698 734 577 734 593 574 580 660 644 997 682 627 585 340 507 338 670 558 568 513 572 511 572 532 347 574 555 261 269 530 278 837 554 560 572 572 375 457 410 555 526 772 542 566 488 334 258 334 670'
      .split(' ')
      .map(Number),
  text: '248 267 413 837 584 823 702 227 386 386 489 600 204 473 211 406 590 590 590 590 590 590 590 590 590 590 221 245 600 600 600 522 1028 679 613 725 700 563 533 761 689 244 512 607 530 827 701 791 589 796 604 584 571 665 680 982 627 598 547 334 406 334 643 662 250 563 613 557 613 561 321 528 567 233 235 514 221 901 568 593 613 614 353 487 369 567 523 751 485 546 433 444 248 444 600'
    .split(' ')
    .map(Number),
}
const advancesOf = (family) => (family === DISPLAY ? ADVANCES.display : ADVANCES.text)
// Past ASCII, a guess on the wide side: a letter (the faces' Latin-1 letters
// average 0.55 of an em), and anything else: an emoji, which Satori draws an
// em wide, an ideograph, an ellipsis, a dash.
const A_LETTER = 0.7
const NO_WIDTH = /[\p{M}\u{200D}\u{FE0F}\u{20E3}\u{1F3FB}-\u{1F3FF}]/u
const LETTER = /\p{L}/u
const WIDE = /[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Hangul}]/u

/** A word's width at a size, as Satori measures it: each character's advance and the spacing after it. */
export function widthOf(word, size, family, spacing = 0) {
  const table = advancesOf(family)
  let w = 0
  for (const ch of String(word)) {
    const c = ch.codePointAt(0)
    if (c >= 0x20 && c <= 0x7e) w += (table[c - 0x20] / 1000) * size + spacing
    else if (!NO_WIDTH.test(ch)) w += (LETTER.test(ch) && !WIDE.test(ch) ? A_LETTER : 1) * size + spacing
  }
  return w
}

// The rows `flow` lays words out in: every word but the last with a space
// after it, a row turning when the next word and its space don't fit, and a
// word too long for a row broken over as many as it takes.
function rowsOf(words, size, width, family, spacing) {
  const gap = size * (advancesOf(family)[0] / 1000) + spacing
  let rows = 0
  let x = 0
  words.forEach((word, i) => {
    const w = widthOf(word, size, family, spacing)
    const outer = Math.min(w, width) + (i < words.length - 1 ? gap : 0)
    if (!x || x + outer > width) {
      rows += Math.max(1, Math.ceil(w / width))
      x = outer
    } else {
      x += outer
    }
  })
  return rows
}

// The words kept when a text is cut to `lines` lines, the last one ending in
// an ellipsis in place of what it ended with.
function cut(words, lines, rows) {
  if (rows(words) <= lines) return words
  const ended = (n) => [...words.slice(0, n - 1), `${words[n - 1].replace(/[,.;:!?\-]+$/, '')}…`]
  let n = words.length - 1
  while (n > 1 && rows(ended(n)) > lines) n -= 1
  return ended(Math.max(1, n))
}

// A text as its words side by side, turned by the layout and not by Satori's
// own line breaking, so any word may start a line. Should a width here be
// short of the real one (a letter wider than the guess), the lines past
// `lines` are clipped.
function flow(said, style, { lines, width }) {
  const { fontSize, lineHeight = 1.2, letterSpacing = 0, maxWidth, ...rest } = style
  const family = style.fontFamily
  const words = cut(wordsOf(said), lines, (list) => rowsOf(list, fontSize, width, family, letterSpacing))
  const gap = fontSize * (advancesOf(family)[0] / 1000) + letterSpacing
  return el(
    'div',
    { display: 'flex', flexWrap: 'wrap', alignContent: 'flex-start', maxWidth: maxWidth || width, maxHeight: Math.ceil(fontSize * lineHeight * lines), overflow: 'hidden', fontSize, lineHeight, letterSpacing, ...rest },
    words.map((w, i) => el('div', { marginRight: i < words.length - 1 ? gap : 0, maxWidth: width, ...(widthOf(w, fontSize, family, letterSpacing) > width ? { wordBreak: 'break-word' } : {}) }, w)),
  )
}

// A block of text that takes at most `lines` lines and ends with an
// ellipsis. A word that could be too long for a line at the widest glyphs
// breaks. Never balanced: Satori (@vercel/og 0.6.8) never returns from a
// block that balances and breaks words at once.
function text(children, style, { lines = 1, width = 0 } = {}) {
  const said = String(children ?? '')
  const box = width || (typeof style.maxWidth === 'number' ? style.maxWidth : 0)
  if (box && SHY.test(said)) return flow(said, style, { lines, width: box })
  const breaks = width && wordsOf(said).some((w) => w.length * style.fontSize * WIDEST > width)
  return el('div', { display: 'block', lineClamp: lines, ...(breaks ? { wordBreak: 'break-word' } : {}), ...style }, said)
}

/* ==========================================================================
   The mark, a face, an emoji
   ========================================================================== */

const MARK_SRC = `data:image/svg+xml;base64,${btoa(markSvg(MARK, { tile: 'rounded' }))}`
const img = (src, size, style = {}) => ({ type: 'img', props: { src, width: size, height: size, style: { width: size, height: size, ...style } } })

function lockup() {
  return el('div', { display: 'flex', alignItems: 'center' }, [
    img(MARK_SRC, 56),
    el('div', { fontFamily: DISPLAY, fontWeight: 800, fontSize: 32, color: WHITE, marginLeft: 16 }, APP_NAME),
  ])
}

// A face: the account's own picture (a data URL api/og.js fetched), else its
// initials on a tint. `square` for a group.
function face({ src = null, initials = '?', size = 92, square = false }) {
  const radius = square ? Math.round(size * 0.26) : size / 2
  const ring = { border: `4px solid ${RING}`, borderRadius: radius }
  if (src) return img(src, size, { ...ring, objectFit: 'cover' })
  return el(
    'div',
    { display: 'flex', alignItems: 'center', justifyContent: 'center', width: size, height: size, ...ring, background: FACE, color: FACE_INK, fontFamily: DISPLAY, fontWeight: 800, fontSize: Math.round(size * 0.36) },
    initials,
  )
}

// A tracker's emoji on its white tile, as every screen draws a tracker's
// mark on a tint (D-37). Nothing in a plain render, or with no emoji.
function emojiTile(emoji, size, ctx) {
  if (!emoji || ctx.plain) return null
  return el(
    'div',
    { display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0, width: size, height: size, borderRadius: Math.round(size * 0.27), background: WHITE, fontSize: Math.round(size * 0.58), lineHeight: 1 },
    emoji,
  )
}

/* ==========================================================================
   The panel
   ========================================================================== */

const PANEL = { left: 36, top: 36, width: 440, height: 558, pad: 40 }
const PANEL_TEXT = PANEL.width - PANEL.pad * 2

function panel(p, ctx) {
  const say = (s) => (ctx.plain ? strip(s) : String(s || ''))
  const body = []
  if (p.headline) {
    const words = say(p.headline)
    const size = fit(words, [48, 42, 36], PANEL_TEXT, 5, { family: DISPLAY, tracking: -0.02 })
    body.push(text(words, { fontFamily: DISPLAY, fontWeight: 800, fontSize: size, lineHeight: 1.08, letterSpacing: -0.02 * size, color: WHITE }, { lines: 5, width: PANEL_TEXT }))
  } else {
    if (p.person) body.push(el('div', { display: 'flex', marginBottom: 22 }, [face({ src: ctx.avatar, initials: p.person.initials })]))
    if (p.group) body.push(el('div', { display: 'flex', marginBottom: 22 }, [face({ initials: p.group.initials, square: true })]))
    if (p.eyebrow) body.push(text(say(p.eyebrow), { fontFamily: TEXT, fontWeight: 500, fontSize: 26, lineHeight: 1.2, color: ON_INK_DIM, marginBottom: 8 }, { width: PANEL_TEXT }))
    const title = say(p.title) || APP_NAME
    // A handle is one long word: it gets smaller before it breaks.
    const size = fit(title, [48, 42, 36, 30, 26, 22], PANEL_TEXT, 3, { family: DISPLAY, tracking: -0.02 })
    body.push(text(title, { fontFamily: DISPLAY, fontWeight: 800, fontSize: size, lineHeight: 1.08, letterSpacing: -0.02 * size, color: WHITE }, { lines: 3, width: PANEL_TEXT }))
    if (p.sub) body.push(text(say(p.sub), { fontFamily: TEXT, fontWeight: 500, fontSize: 26, lineHeight: 1.25, color: ON_INK_DIM, marginTop: 10 }, { lines: 2, width: PANEL_TEXT }))
    if (p.sub2) body.push(text(say(p.sub2), { fontFamily: TEXT, fontWeight: 500, fontSize: 24, lineHeight: 1.25, color: ON_INK_DIM, marginTop: 4 }, { lines: 2, width: PANEL_TEXT }))
    if (p.chip) {
      body.push(
        el('div', { display: 'flex', marginTop: 18 }, [
          el('div', { display: 'flex', padding: '8px 16px', borderRadius: 999, background: CHIP, color: WHITE, fontFamily: TEXT, fontWeight: 500, fontSize: 21 }, say(p.chip)),
        ]),
      )
    }
  }
  return el(
    'div',
    {
      position: 'absolute', left: PANEL.left, top: PANEL.top, width: PANEL.width, height: PANEL.height,
      display: 'flex', flexDirection: 'column', justifyContent: 'space-between',
      padding: PANEL.pad, borderRadius: 34, background: INK,
    },
    [lockup(), el('div', { display: 'flex', flexDirection: 'column' }, body)],
  )
}

/* ==========================================================================
   Charts
   ========================================================================== */

// The week as bars: a day with nothing is a low stub, today still to log a
// dashed outline (`pending`), a day still to come nothing. `labels` adds the
// day letters under them.
function bars(chart, r, { width, height, gap, radius, labels = false }) {
  const values = chart.values || []
  const max = Math.max(0, ...values.map((v) => Number(v) || 0))
  const col = Math.floor((width - gap * (values.length - 1)) / Math.max(1, values.length))
  const stub = Math.max(6, Math.round(height * 0.06))
  const cols = values.map((v, i) => {
    const n = Number(v) || 0
    const today = i === chart.today
    let bar
    if (n > 0 && max > 0) bar = el('div', { width: col, height: Math.max(stub * 2, Math.round((n / max) * height)), borderRadius: radius, background: r.mark })
    else if (today && chart.pending) bar = el('div', { width: col, height: Math.round(height * 0.42), borderRadius: radius, border: `3px dashed ${r.mark}` })
    else bar = el('div', { width: col, height: stub, borderRadius: stub / 2, background: r.soft })
    const kids = [el('div', { display: 'flex', alignItems: 'flex-end', height }, [bar])]
    if (labels && chart.labels) {
      kids.push(el('div', { display: 'flex', justifyContent: 'center', width: col, marginTop: 10, fontFamily: TEXT, fontWeight: 500, fontSize: 20, color: today ? r.ink : r.mid }, chart.labels[i] || ''))
    }
    return el('div', { display: 'flex', flexDirection: 'column', alignItems: 'center', marginLeft: i ? gap : 0 }, kids)
  })
  return el('div', { display: 'flex', alignItems: 'flex-end', width }, cols)
}

// Day boxes (a yes or no's week) and a project's steps.
function boxes(chart, r, { width, gap, max = 0 }) {
  const days = chart.days || []
  const per = Math.max(1, days.length)
  const size = Math.min(max || 999, Math.floor((width - gap * (per - 1)) / per))
  const radius = Math.round(size * 0.26)
  return el(
    'div',
    { display: 'flex', width },
    days.map((d, i) => {
      const base = { width: size, height: size, borderRadius: radius, marginLeft: i ? gap : 0 }
      if (d === 'done') return el('div', { ...base, background: r.mark })
      if (d === 'pending') return el('div', { ...base, border: `3px dashed ${r.mark}` })
      if (d === 'future') return el('div', { ...base, border: `3px solid ${r.soft}` })
      return el('div', { ...base, background: r.soft })
    }),
  )
}

// A rating's week as a line through the days that have one.
function line(chart, r, { width, height }) {
  const values = chart.values || []
  const min = Number(chart.min)
  const max = Number(chart.max)
  const span = max > min ? max - min : 1
  const pad = 10
  const step = values.length > 1 ? (width - pad * 2) / (values.length - 1) : 0
  const pts = values
    .map((v, i) => (v == null ? null : { x: pad + i * step, y: pad + (1 - Math.max(0, Math.min(1, (Number(v) - min) / span))) * (height - pad * 2) }))
    .filter(Boolean)
  if (!pts.length) return el('div', { display: 'flex', width, height })
  const d = pts.map((p, i) => `${i ? 'L' : 'M'}${p.x.toFixed(1)} ${p.y.toFixed(1)}`).join(' ')
  return svgEl('svg', { width, height, viewBox: `0 0 ${width} ${height}` }, [
    ...(pts.length > 1 ? [svgEl('path', { d, fill: 'none', stroke: r.mark, strokeWidth: 5, strokeLinecap: 'round', strokeLinejoin: 'round' })] : []),
    ...pts.map((p) => svgEl('circle', { cx: p.x, cy: p.y, r: 7, fill: r.mark })),
  ])
}

// A count toward a day's target as a ring.
function ring(chart, r, { size }) {
  const stroke = Math.round(size * 0.14)
  const rad = (size - stroke) / 2
  const around = 2 * Math.PI * rad
  const part = Math.max(0, Math.min(1, (Number(chart.value) || 0) / (Number(chart.max) || 1)))
  const c = size / 2
  return svgEl('svg', { width: size, height: size, viewBox: `0 0 ${size} ${size}` }, [
    svgEl('circle', { cx: c, cy: c, r: rad, fill: 'none', stroke: r.soft, strokeWidth: stroke }),
    svgEl('circle', { cx: c, cy: c, r: rad, fill: 'none', stroke: r.mark, strokeWidth: stroke, strokeLinecap: 'round', strokeDasharray: `${(around * part).toFixed(1)} ${around.toFixed(1)}`, transform: `rotate(-90 ${c} ${c})` }),
  ])
}

function chartOf(chart, r, box) {
  if (!chart) return null
  if (chart.kind === 'bars') return bars(chart, r, box)
  if (chart.kind === 'boxes' || chart.kind === 'steps') return boxes(chart, r, { width: box.width, gap: box.gap, max: box.boxMax })
  if (chart.kind === 'line') return line(chart, r, { width: box.width, height: box.height })
  if (chart.kind === 'ring') return ring(chart, r, { size: box.ring })
  return null
}

/* ==========================================================================
   A workout's route
   ========================================================================== */

// The line's stroke and its marks (the start a ring, the end a dot, as the
// app's RouteLine draws them: they differ by shape, never colour), and the
// pad that keeps the ring inside the box.
const ROUTE_STROKE = 8
const ROUTE_RING = 11
const ROUTE_DOT = 9
const ROUTE_PAD = ROUTE_RING + ROUTE_STROKE / 2 + 2

/**
 * A route drawn in a `size` box: the line (no fill, round caps and joins),
 * the end a dot and the start a ring over it, in `stroke`; `ground` fills
 * the ring. No map, no tiles, no names. null when the points don't project
 * (every point in one place).
 */
export function routeArt(points, { size, stroke, ground }) {
  const g = projectRoute(points, { width: size, height: size, pad: ROUTE_PAD })
  if (!g || !g.d) return null
  return svgEl('svg', { width: size, height: size, viewBox: g.viewBox }, [
    svgEl('path', { d: g.d, fill: 'none', stroke, strokeWidth: ROUTE_STROKE, strokeLinecap: 'round', strokeLinejoin: 'round' }),
    svgEl('circle', { cx: g.end.x, cy: g.end.y, r: ROUTE_DOT, fill: stroke }),
    svgEl('circle', { cx: g.start.x, cy: g.start.y, r: ROUTE_RING, fill: ground, stroke, strokeWidth: ROUTE_STROKE * 0.75 }),
  ])
}

/* ==========================================================================
   Tiles
   ========================================================================== */

const AREA = { left: 490, top: 36, width: 674, height: 558, gap: 14 }
const ROUTE_BOX = 236

// One tile of several: its mark and name, the figure, a note or its latest
// words, and the week at its foot.
function smallTile(t, { width, height }, ctx) {
  const r = rolesOf(t.color)
  const say = (s) => (ctx.plain ? strip(s) : String(s || ''))
  const pad = 24
  const inner = width - pad * 2
  const mark = emojiTile(t.emoji, 44, ctx)
  const head = el('div', { display: 'flex', alignItems: 'center' }, [
    ...(mark ? [mark] : []),
    text(say(t.title), { fontFamily: DISPLAY, fontWeight: 800, fontSize: 26, lineHeight: 1.15, color: INK, marginLeft: mark ? 12 : 0, maxWidth: inner - (mark ? 56 : 0) }),
  ])
  const body = []
  if (t.value) {
    const size = fit(t.value, [56, 46, 38], inner * 0.62, 1)
    body.push(
      el('div', { display: 'flex', alignItems: 'baseline', marginTop: 12 }, [
        el('div', { fontFamily: DISPLAY, fontWeight: 800, fontSize: size, lineHeight: 1.04, letterSpacing: -0.03 * size, color: INK }, say(t.value)),
        ...(t.unit ? [text(say(t.unit), { fontFamily: TEXT, fontWeight: 500, fontSize: 22, color: r.ink, marginLeft: 8, maxWidth: inner * 0.5 })] : []),
      ]),
    )
    if (t.note) body.push(text(say(t.note), { fontFamily: TEXT, fontWeight: 500, fontSize: 20, lineHeight: 1.2, color: r.ink, marginTop: 2 }, { width: inner }))
  } else if (t.quote || t.note) {
    body.push(text(say(t.quote ? `“${t.quote}”` : t.note), { fontFamily: TEXT, fontWeight: 500, fontSize: 22, lineHeight: 1.3, color: INK_2, marginTop: 14 }, { lines: t.chart ? 3 : 5, width: inner }))
  }
  const ringed = t.chart?.kind === 'ring'
  const chart = chartOf(t.chart, r, { width: inner, height: 64, gap: 8, radius: 8, boxMax: 34, ring: 78 })
  return el(
    'div',
    { display: 'flex', flexDirection: 'column', justifyContent: 'space-between', width, height, padding: pad, borderRadius: 28, background: r.tint },
    [
      el('div', { display: 'flex', flexDirection: 'column' }, [head, ...body]),
      ...(chart ? [el('div', { display: 'flex', justifyContent: ringed ? 'flex-end' : 'flex-start' }, [chart])] : []),
    ],
  )
}

// Whether the big tile draws no week (so its words go to its foot).
const chartless = (t, ctx) => !!ctx.art || !t.chart

// The one tile of a tracker's, an entry's, a piece of feedback's or a share
// link's card, drawn large: its mark and name, the figure, a caption or its
// words, then the week, or a workout's route beside them. `foot`: a last line
// under the words, which then leave it room.
function bigTile(t, ctx) {
  const r = rolesOf(t.color)
  const say = (s) => (ctx.plain ? strip(s) : String(s || ''))
  const pad = 44
  const full = AREA.width - pad * 2
  const art = ctx.art ? ctx.art({ size: ROUTE_BOX, stroke: r.mark, ground: r.tint }) : null
  const inner = art ? full - ROUTE_BOX - 28 : full
  const mark = emojiTile(t.emoji, 72, ctx)
  const title = say(t.title)
  const head =
    mark || title || t.meta
      ? el('div', { display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: chartless(t, ctx) ? 0 : 22 }, [
          el('div', { display: 'flex', alignItems: 'center' }, [
            ...(mark ? [mark] : []),
            ...(title ? [text(title, { fontFamily: DISPLAY, fontWeight: 800, fontSize: fit(title, [48, 40, 34], full * 0.6, 1, { family: DISPLAY }), lineHeight: 1.1, color: INK, marginLeft: mark ? 18 : 0, maxWidth: full * (t.meta ? 0.6 : 0.85) })] : []),
          ]),
          ...(t.meta ? [el('div', { display: 'flex', flexShrink: 0, fontFamily: TEXT, fontWeight: 500, fontSize: 26, color: r.ink, marginLeft: 16 }, say(t.meta))] : []),
        ])
      : null
  const body = []
  if (t.value) {
    const value = say(t.value)
    // Beside a route the line is short: a workout's row may take three.
    const most = art ? 3 : 2
    const size = fitFigure(value, [150, 120, 96, 76, 60, 48, 40], inner, most, { family: DISPLAY, tracking: -0.03 })
    const unitSize = Math.max(30, Math.round(size * 0.32))
    body.push(
      el('div', { display: 'flex', flexWrap: 'wrap', alignItems: 'baseline', columnGap: 14 }, [
        text(value, { fontFamily: DISPLAY, fontWeight: 800, fontSize: size, lineHeight: 1.02, letterSpacing: -0.03 * size, color: INK, maxWidth: inner }, { lines: most, width: inner }),
        ...(t.unit ? [text(say(t.unit), { fontFamily: DISPLAY, fontWeight: 800, fontSize: unitSize, lineHeight: 1.1, color: r.ink, maxWidth: inner })] : []),
      ]),
    )
  }
  if (t.caption) body.push(text(say(t.caption), { fontFamily: TEXT, fontWeight: 500, fontSize: 28, lineHeight: 1.25, color: r.ink, marginTop: 10 }, { lines: 2, width: inner }))
  if (t.quote) {
    // Someone's own words: under a figure a quiet line or three, alone the tile's reading.
    const said = `“${say(t.quote)}”`
    const size = t.value ? 30 : fit(said, [46, 40, 34, 30], inner, 6, { family: TEXT })
    body.push(text(said, { fontFamily: TEXT, fontWeight: 500, fontSize: size, lineHeight: 1.3, color: t.value ? INK_2 : INK, marginTop: t.value ? 14 : 0 }, { lines: t.value ? 3 : 6, width: inner }))
  }
  if (t.words) {
    const words = say(t.words)
    const most = t.foot ? 4 : 5
    const size = fit(words, [56, 46, 38, 32], inner, most, { family: DISPLAY, tracking: -0.02 })
    body.push(text(words, { fontFamily: DISPLAY, fontWeight: 800, fontSize: size, lineHeight: 1.12, letterSpacing: -0.02 * size, color: INK }, { lines: most, width: inner }))
    // Over a foot, what the words leave of the tile is the line's under them.
    const under = t.foot ? Math.max(2, Math.min(4, 6 - linesOf(words, size, inner))) : 2
    if (t.sub) body.push(text(say(t.sub), { fontFamily: TEXT, fontWeight: 500, fontSize: 28, lineHeight: 1.25, color: r.ink, marginTop: 12 }, { lines: under, width: inner }))
  }
  if (t.foot) body.push(text(say(t.foot), { fontFamily: DISPLAY, fontWeight: 800, fontSize: 28, lineHeight: 1.2, color: INK, marginTop: 20 }, { width: inner }))
  const chart = art ? null : chartOf(t.chart, r, { width: full, height: 132, gap: 14, radius: 14, labels: true, boxMax: 72, ring: 150 })
  const words = el('div', { display: 'flex', flexDirection: 'column', width: inner }, body)
  // With the week under it, the words sit under the head; with none, at the
  // tile's foot, as the panel's do.
  const blocks = chart
    ? [el('div', { display: 'flex', flexDirection: 'column' }, [...(head ? [head] : []), words]), el('div', { display: 'flex' }, [chart])]
    : [...(head ? [head] : []), words]
  return el(
    'div',
    {
      display: 'flex', flexDirection: 'column', justifyContent: blocks.length > 1 ? 'space-between' : 'flex-end',
      width: AREA.width, height: AREA.height, padding: pad, borderRadius: 34, background: r.tint, position: 'relative',
      ...(r.edge ? { border: `2px solid ${r.edge}` } : {}),
    },
    [
      ...blocks,
      ...(art ? [el('div', { position: 'absolute', right: pad, bottom: pad, display: 'flex', width: ROUTE_BOX, height: ROUTE_BOX }, [art])] : []),
    ],
  )
}

// A challenge's board: the top of its standings, each a rank, a face's
// initials, a name, the figure, and its share of the leader's as a bar.
function standingsTile(card, ctx) {
  const r = rolesOf(card.color)
  const say = (s) => (ctx.plain ? strip(s) : String(s || ''))
  const pad = 44
  const rows = (card.standings || []).map((row, i) =>
    el('div', { display: 'flex', flexDirection: 'column', marginTop: i ? 20 : 0 }, [
      el('div', { display: 'flex', alignItems: 'center' }, [
        el('div', { display: 'flex', width: 34, fontFamily: DISPLAY, fontWeight: 800, fontSize: 26, color: r.ink }, String(row.rank)),
        el('div', { display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0, width: 44, height: 44, borderRadius: 22, background: WHITE, color: INK_2, fontFamily: DISPLAY, fontWeight: 800, fontSize: 17 }, row.initials),
        el('div', { display: 'flex', flexGrow: 1, marginLeft: 14 }, [text(say(row.name), { fontFamily: TEXT, fontWeight: 500, fontSize: 28, color: INK, maxWidth: 330 })]),
        el('div', { display: 'flex', flexShrink: 0, fontFamily: DISPLAY, fontWeight: 800, fontSize: 28, color: INK }, row.value || ''),
      ]),
      el('div', { display: 'flex', marginTop: 10, marginLeft: 34, height: 8, borderRadius: 4, background: r.soft }, [
        el('div', { width: `${Math.round((row.fraction == null ? 0 : row.fraction) * 100)}%`, height: 8, borderRadius: 4, background: r.mark }),
      ]),
    ]),
  )
  const mark = emojiTile('🏆', 64, ctx)
  return el(
    'div',
    { display: 'flex', flexDirection: 'column', justifyContent: 'space-between', width: AREA.width, height: AREA.height, padding: pad, borderRadius: 34, background: r.tint },
    [
      el('div', { display: 'flex', alignItems: 'center' }, [
        ...(mark ? [mark] : []),
        el('div', { fontFamily: DISPLAY, fontWeight: 800, fontSize: 42, color: INK, marginLeft: mark ? 18 : 0 }, 'Standings'),
      ]),
      el('div', { display: 'flex', flexDirection: 'column' }, rows),
    ],
  )
}

// The top of the feedback board (D-61): a row each, how many voted beside
// what it says, its kind and what a moderator said of it under that. A count
// that couldn't be read leaves the arrow alone.
function feedbackTile(card, ctx) {
  const r = PLAIN
  const say = (s) => (ctx.plain ? strip(s) : String(s || ''))
  const pad = 40
  const chip = 72
  const width = AREA.width - pad * 2 - chip - 22
  const arrow = svgEl('svg', { width: 22, height: 14, viewBox: '0 0 22 14' }, [svgEl('path', { d: 'M3 11l8-8 8 8', fill: 'none', stroke: r.mark, strokeWidth: 3, strokeLinecap: 'round', strokeLinejoin: 'round' })])
  const rows = (card.feedback || []).map((row) =>
    el('div', { display: 'flex', alignItems: 'flex-start' }, [
      el('div', { display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', flexShrink: 0, width: chip, height: chip, borderRadius: 20, background: CANVAS }, [
        arrow,
        ...(row.votes == null ? [] : [el('div', { fontFamily: DISPLAY, fontWeight: 800, fontSize: 24, lineHeight: 1.1, color: INK, marginTop: 4 }, String(row.votes))]),
      ]),
      el('div', { display: 'flex', flexDirection: 'column', marginLeft: 22 }, [
        text(say(row.title), { fontFamily: DISPLAY, fontWeight: 800, fontSize: 30, lineHeight: 1.14, letterSpacing: -0.3, color: INK, maxWidth: width }, { lines: 2, width }),
        ...(row.line ? [text(say(row.line), { fontFamily: TEXT, fontWeight: 500, fontSize: 22, lineHeight: 1.25, color: r.ink, marginTop: 4, maxWidth: width }, { width })] : []),
      ]),
    ]),
  )
  return el(
    'div',
    {
      display: 'flex', flexDirection: 'column', justifyContent: rows.length > 2 ? 'space-between' : 'flex-end', rowGap: 28,
      width: AREA.width, height: AREA.height, padding: pad, borderRadius: 34, background: r.tint, border: `2px solid ${r.edge}`,
    },
    rows,
  )
}

// A tile of words alone: a bio, a challenge's rule with no board to show, a
// group's line.
function wordsTile(words, color, ctx) {
  return bigTile({ color: color || 'none', emoji: words.emoji || '', title: '', value: '', unit: '', words: words.text, sub: words.sub || '', chart: null }, { ...ctx, art: null })
}

/* ==========================================================================
   The card
   ========================================================================== */

// Up to four tiles in the area right of the panel: one fills it, two stack,
// three are two over one, four a grid.
function tileGrid(tiles, ctx) {
  const n = tiles.length
  if (n === 1) return [bigTile({ ...tiles[0], meta: tiles[0].meta || '' }, ctx)]
  const half = Math.floor((AREA.width - AREA.gap) / 2)
  const rowH = Math.floor((AREA.height - AREA.gap) / 2)
  const row = (items, wide) =>
    el(
      'div',
      { display: 'flex' },
      items.map((t, i) => el('div', { display: 'flex', marginLeft: i ? AREA.gap : 0 }, [smallTile(t, { width: wide ? AREA.width : half, height: rowH }, ctx)])),
    )
  if (n === 2) return [row([tiles[0]], true), el('div', { display: 'flex', marginTop: AREA.gap }, [row([tiles[1]], true)])]
  if (n === 3) return [row(tiles.slice(0, 2), false), el('div', { display: 'flex', marginTop: AREA.gap }, [row([tiles[2]], true)])]
  return [row(tiles.slice(0, 2), false), el('div', { display: 'flex', marginTop: AREA.gap }, [row(tiles.slice(2, 4), false)])]
}

/**
 * A card model as its Satori tree.
 *
 * @param {object} card   pagePreview.js's model
 * @param {object} [ctx]  `avatar`: the panel's face as a data URL (or null,
 *                        for initials); `art(box)`: a route's drawing for
 *                        the big tile (routeArt bound to its points), or
 *                        null; `plain`: draw no emoji at all
 */
export function drawCard(card, { avatar = null, art = null, plain = false } = {}) {
  const ctx = { avatar, art, plain }
  let right
  if (card.layout === 'standings') right = [standingsTile(card, ctx)]
  else if (card.layout === 'feedback') right = [feedbackTile(card, ctx)]
  else if (card.layout === 'words') right = [wordsTile(card.words || { text: '' }, card.color, ctx)]
  else if (card.layout === 'one') right = [bigTile(card.tiles[0], ctx)]
  else right = tileGrid(card.tiles || [], { ...ctx, art: null })
  return el('div', { position: 'relative', display: 'flex', width: '100%', height: '100%', background: CANVAS, fontFamily: TEXT }, [
    panel(card.panel || {}, ctx),
    el('div', { position: 'absolute', left: AREA.left, top: AREA.top, width: AREA.width, height: AREA.height, display: 'flex', flexDirection: 'column' }, right),
  ])
}
