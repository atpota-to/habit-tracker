// Dynamic Open Graph card image (1200×630 PNG), rendered at the edge with
// @vercel/og (Satori). Used as the Bluesky embed thumbnail (fetched + uploaded
// as a blob by the client) and as the og:image on /s share landing pages.
//
// This is a Vercel Edge Function on the FRONTEND project (the app's own origin,
// where shared links point). It's independent of the Vite build. No JSX: the
// element tree is built with a small helper so the file needs no compile step
// beyond what Vercel does for edge functions.
//
// The look is Concept D's light page (docs/design/spec.md §3): white ground,
// ink type, --dim for what is secondary, the display face for the title and
// the figure. The only thing that isn't ink or grey is the brand mark (the
// ink tile with the white dot and its halo, src/screens/auth/Brand.jsx); a
// tracker's colour and any status stay off the card. No gradients, no rules.
// An image can't follow the reader's theme, so it is the light one, the
// page D0a and the landing are drawn on.
//
// Query params: kind (challenge|log|goal|record|streak|referral|profile|invite),
// title, subtitle, value, unit, handle. `value` and `unit` arrive as display
// text already in the sharer's units (D-25); the card converts nothing.
// `hue` is still accepted from older links and ignored. All optional; the
// card degrades to sensible defaults. If anything throws, we return a 500 and
// callers fall back (no thumb / plain link).

import { ImageResponse } from '@vercel/og'
import { APP_NAME, APP_TAGLINE } from '../src/constants/app.js'

export const config = { runtime: 'edge' }

const el = (type, style, children) => ({ type, props: { style, ...(children !== undefined ? { children } : {}) } })

const KIND = {
  challenge: 'Challenge',
  invite: 'Invitation',
  log: 'Progress',
  goal: 'Goal reached',
  record: 'Personal record',
  streak: 'Streak',
  // A referral's title already says "Join @handle on …", so its label is the
  // kind of card, as an invite's is, not a second "join".
  referral: 'Invitation',
  profile: 'Profile',
}

// Light values from src/ui/tokens.css (hex is banned in src/; this copies it).
const PAGE = '#FFFFFF' // --page
const INK = '#17161D' // --ink
const DIM = '#5C5A66' // --dim
const TILE = '#17161D' // --checkin, the mark's tile
const DOT = '#FFFFFF' // --checkin-on, the mark's dot
const HALO = 'rgba(255, 255, 255, 0.22)' // --checkin-on at 22%, the dot's halo

// The app's faces (spec §3.4): Gabarito 800 for the title, the figure and the
// wordmark; Rethink Sans 500 for the rest. From the @fontsource packages as
// woff, which Satori reads (it can't read woff2). Each URL is a literal
// relative to this file, the pattern Vercel's docs give for an edge
// function's font and the one @vercel/og uses for its own fallback font, so
// the bundler packs the files with the function. Satori keeps one file per
// name and weight, so the latin-ext files (the accents latin lacks: Ł, ź, ą)
// go in under names of their own and each face lists both, latin first;
// Satori picks per glyph down the list, and fetches what neither has (emoji,
// other scripts) itself.
const FONT_FILES = [
  { name: 'Gabarito', weight: 800, url: new URL('../node_modules/@fontsource/gabarito/files/gabarito-latin-800-normal.woff', import.meta.url) },
  { name: 'Gabarito Ext', weight: 800, url: new URL('../node_modules/@fontsource/gabarito/files/gabarito-latin-ext-800-normal.woff', import.meta.url) },
  { name: 'Rethink Sans', weight: 500, url: new URL('../node_modules/@fontsource/rethink-sans/files/rethink-sans-latin-500-normal.woff', import.meta.url) },
  { name: 'Rethink Sans Ext', weight: 500, url: new URL('../node_modules/@fontsource/rethink-sans/files/rethink-sans-latin-ext-500-normal.woff', import.meta.url) },
]

// Loaded once per instance. If a file can't be read the card still renders,
// in @vercel/og's bundled sans, and the next request tries again.
let fontsLoading = null
function loadFonts() {
  if (!fontsLoading) {
    fontsLoading = Promise.all(
      FONT_FILES.map(async ({ name, weight, url }) => {
        const res = await fetch(url)
        if (!res.ok) throw new Error(`font ${res.status}`)
        return { name, weight, style: 'normal', data: await res.arrayBuffer() }
      }),
    ).catch(() => {
      fontsLoading = null
      return null
    })
  }
  return fontsLoading
}

// A comma list, as CSS writes it (Satori takes a string, not an array).
const DISPLAY = 'Gabarito, "Gabarito Ext"'
const TEXT = '"Rethink Sans", "Rethink Sans Ext"'

// At most n characters, cut at the last space before the limit when there is
// one in its second half (so a figure never ends mid-word), else mid-word.
const clamp = (s, n) => {
  const v = String(s || '')
  if (v.length <= n) return v
  const head = v.slice(0, n - 1)
  const space = head.lastIndexOf(' ')
  return `${(space > n / 2 ? head.slice(0, space) : head).trimEnd()}…`
}

// The brand mark at 56px: D0a's 30px tile scaled (corner radius and dot a
// third of the side, the halo's outer radius 1.6 times the dot's).
function mark() {
  return el('div', {
    display: 'flex', alignItems: 'center', justifyContent: 'center',
    width: 56, height: 56, borderRadius: 18.67, background: TILE,
  }, [
    el('div', {
      display: 'flex', alignItems: 'center', justifyContent: 'center',
      width: 29.87, height: 29.87, borderRadius: 15, background: HALO,
    }, [el('div', { width: 18.67, height: 18.67, borderRadius: 9.34, background: DOT })]),
  ])
}

// Fitting the body. The card is 1200×630 with 72px sides and 64/72px top and
// bottom padding; under the top row (56px) and a 38px gap that leaves the
// body 400px. Each block's lines are estimated by filling lines word by word
// at half an em a character (these faces average 0.44 to 0.50 in words), and
// the first set of sizes whose blocks fit is drawn: the title steps down
// first, then the subtitle gives up its second line, and the figure keeps
// its size longest. No block can take more lines than it was given, so an
// estimate that runs short (a run of W's) is cut instead of running off the
// card, and a word too long for a line breaks.
const WIDTH = 1056
const BODY = 400
const EM = 0.5
const WIDEST = 0.9 // a run of W's
const TITLE_SIZES = [76, 64, 56, 48]
const FIGURE_SIZES = [116, 96, 80, 68, 56]
const LABEL_H = 30 * 1.2 + 14
const TITLE_LH = 1.06
const FIGURE_LH = 1.04
const SUB_SIZE = 32
const SUB_LH = 1.3
const UNIT_RATIO = 0.4 // the unit is set at 0.4 of the figure's size, 30px at least

const wordsOf = (text) => String(text || '').split(/\s+/).filter(Boolean)

function linesOf(text, size) {
  const words = wordsOf(text)
  if (!words.length) return 0
  let lines = 1
  let x = 0
  for (const w of words) {
    const ww = w.length * size * EM
    if (x && x + size * EM + ww > WIDTH) {
      lines += 1
      x = ww
    } else {
      x += (x ? size * EM : 0) + ww
    }
    // A word wider than the line breaks across lines of its own.
    while (x > WIDTH) {
      lines += 1
      x -= WIDTH
    }
  }
  return lines
}

function layout({ label, title, value, unit, subtitle }) {
  // A title size is taken only if its longest word (a handle in "Join
  // @handle on …") fits a line whole, so it isn't split.
  const longest = Math.max(...wordsOf(title).map((w) => w.length))
  const titleSizes = TITLE_SIZES.filter((t, i) => i === TITLE_SIZES.length - 1 || longest * t * EM <= WIDTH)
  const figures = value ? FIGURE_SIZES : [0]
  const subLines = subtitle ? [Math.min(2, linesOf(subtitle, SUB_SIZE)), 1] : [0]
  let pick = null
  for (const f of figures) {
    // The figure's lines, and whether the unit fits after it or wraps under.
    const valueLines = linesOf(value, f)
    const unitSize = Math.max(30, Math.round(f * UNIT_RATIO))
    const unitW = unit ? unit.length * unitSize * EM + 16 : 0
    const unitRow = unit && (valueLines > 1 || value.length * f * EM + unitW > WIDTH) ? 1 : 0
    const figureH = value ? 22 + valueLines * f * FIGURE_LH + unitRow * unitSize * FIGURE_LH : 0
    for (const s of subLines) {
      const subH = s ? (value ? 18 : 22) + s * SUB_SIZE * SUB_LH : 0
      for (const t of titleSizes) {
        const titleLines = linesOf(title, t)
        pick = { t, titleLines, f, valueLines, unitSize, s }
        if ((label ? LABEL_H : 0) + titleLines * t * TITLE_LH + figureH + subH <= BODY) return pick
      }
    }
  }
  // Nothing fits at its estimate: the smallest sizes, one line of figure and
  // subtitle, the title given what is left.
  const rest = BODY - (label ? LABEL_H : 0)
    - (value ? 22 + (pick.f + (unit ? pick.unitSize : 0)) * FIGURE_LH : 0)
    - (subtitle ? (value ? 18 : 22) + SUB_SIZE * SUB_LH : 0)
  return { ...pick, valueLines: value ? 1 : 0, s: subtitle ? 1 : 0, titleLines: Math.max(1, Math.floor(rest / (pick.t * TITLE_LH))) }
}

// A block of text that takes at most `lines` lines. Text of two lines or
// more wraps balanced, in a box cut at `lines`; anything else stops there
// with an ellipsis (Satori's lineClamp, which balancing can't share: it
// narrows the block until the clamp cuts it). A word that could be too long
// for a line at the widest glyphs breaks, and that block doesn't balance:
// Satori (in @vercel/og 0.6.8) never returns from one that balances and
// breaks words at once.
function text(style, lines, children) {
  const { marginTop = 0, ...type } = style
  const words = wordsOf(children)
  const breaks = words.some((w) => w.length * type.fontSize * WIDEST > WIDTH)
  if (breaks || lines < 2 || words.length < 2) {
    return el('div', { display: 'block', lineClamp: lines, ...(breaks ? { wordBreak: 'break-word' } : {}), ...style }, children)
  }
  return el('div', { display: 'flex', marginTop, maxHeight: Math.ceil(lines * type.fontSize * type.lineHeight), overflow: 'hidden' }, [
    el('div', { display: 'block', textWrap: 'balance', ...type }, children),
  ])
}

export default async function handler(req) {
  try {
    const { searchParams } = new URL(req.url)
    // An unknown kind reads as progress; no kind at all is the plain app
    // card (the tagline, no label). Own keys only: `constructor` is no kind.
    const kindKey = searchParams.get('kind')
    const label = kindKey ? (Object.hasOwn(KIND, kindKey) ? KIND[kindKey] : KIND.log) : ''
    const title = clamp(searchParams.get('title') || APP_TAGLINE, 80)
    const subtitle = clamp(searchParams.get('subtitle') || '', 120)
    const value = clamp(searchParams.get('value') || '', 64)
    const unit = clamp(searchParams.get('unit') || '', 16)
    const handle = clamp(searchParams.get('handle') || '', 40).replace(/^@/, '')
    // `hue` is ignored: older shared links still carry a colour scheme's
    // hue, and the card has no colour to spend it on.

    const fit = layout({ label, title, value, unit, subtitle })
    const body = [
      // The kind, in the caption voice: dim, sentence case, no icon.
      label ? el('div', { display: 'flex', fontFamily: TEXT, fontWeight: 500, fontSize: 30, lineHeight: 1.2, color: DIM, marginBottom: 14 }, label) : null,
      text({
        fontFamily: DISPLAY, fontWeight: 800, color: INK,
        fontSize: fit.t, lineHeight: TITLE_LH, letterSpacing: -0.02 * fit.t,
      }, fit.titleLines, title),
      // The figure: derived, so it reads in ink. The unit after it, in dim,
      // or under it when the figure takes the line.
      value
        ? el('div', { display: 'flex', flexWrap: 'wrap', alignItems: 'baseline', columnGap: 16, marginTop: 22 }, [
            text({ fontFamily: DISPLAY, fontWeight: 800, fontSize: fit.f, lineHeight: FIGURE_LH, letterSpacing: -0.03 * fit.f, color: INK, maxWidth: WIDTH }, fit.valueLines, value),
            unit ? text({ fontFamily: DISPLAY, fontWeight: 800, fontSize: fit.unitSize, lineHeight: FIGURE_LH, color: DIM }, 1, unit) : null,
          ].filter(Boolean))
        : null,
      subtitle
        ? text({ fontFamily: TEXT, fontWeight: 500, fontSize: SUB_SIZE, lineHeight: SUB_LH, color: DIM, marginTop: value ? 18 : 22 }, fit.s, subtitle)
        : null,
    ].filter(Boolean)

    // D0a's top row: the mark and the name left, the reading (here the
    // handle) right, cut with an ellipsis before it reaches the name. Not
    // when the title already names the handle (a referral's "Join @handle"):
    // one fact, one place (spec §7).
    const showHandle = handle && !title.toLowerCase().includes(`@${handle.toLowerCase()}`)
    const top = el('div', { display: 'flex', alignItems: 'center', justifyContent: 'space-between' }, [
      el('div', { display: 'flex', alignItems: 'center', flexShrink: 0 }, [
        mark(),
        el('div', { fontFamily: DISPLAY, fontWeight: 800, fontSize: 32, color: INK, marginLeft: 18 }, APP_NAME),
      ]),
      showHandle
        ? el('div', { display: 'block', flexShrink: 1, minWidth: 0, marginLeft: 40, fontFamily: TEXT, fontWeight: 500, fontSize: 30, color: DIM, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }, `@${handle}`)
        : null,
    ].filter(Boolean))

    const root = el('div', {
      width: '100%', height: '100%', display: 'flex', flexDirection: 'column',
      justifyContent: 'space-between', background: PAGE, padding: '64px 72px 72px',
      fontFamily: TEXT,
    }, [top, el('div', { display: 'flex', flexDirection: 'column' }, body)])

    const fonts = await loadFonts()
    return new ImageResponse(root, {
      width: 1200,
      height: 630,
      ...(fonts ? { fonts } : {}),
      headers: { 'cache-control': 'public, max-age=86400, s-maxage=86400' },
    })
  } catch (e) {
    return new Response(`og error: ${e?.message || 'unknown'}`, { status: 500 })
  }
}
