// A link preview's image (1200×630 PNG), rendered at the edge with
// @vercel/og (Satori). Three callers, one look (D-44, docs/OG.md):
//
//   /api/og?path=<an app address>   the card of that page, from its public
//                                   records (og/read.js): a profile, a
//                                   tracker, a challenge, an entry, a
//                                   group, an update, feedback; a plain
//                                   page's has none. api/page.js names it as a page's og:image.
//   /api/og?kind=…&title=…          a share link's card, from its params
//                                   alone (src/utils/og.js builds them): the
//                                   og:image of /s, and the thumb on a post
//                                   the app composes.
//   /api/og                         the app's own card: index.html's og:image.
//
// This is a Vercel Edge Function on the FRONTEND project (the app's own
// origin, where shared links point). It's independent of the Vite build. No
// JSX: og/board.js builds the element tree with a small helper, so nothing
// needs a compile step beyond what Vercel does for edge functions.
//
// The look is the Board (og/board.js): the light canvas, an ink panel for
// who or what it is, the record as the app's board tiles in the tracker's
// own colour. An image can't follow the reader's theme, so it is the light
// one.
//
// A share link's params: kind (challenge|log|goal|record|streak|referral|
// profile|invite), title, subtitle, value, unit, handle, route, color.
// `value` and `unit` arrive as display text already in the sharer's units
// (D-25); the card converts nothing. `route` (P8.6, D-28 decision 3) is a
// workout's PUBLIC route, coarse (src/utils/og.js#ogRouteParam: an encoded
// polyline at precision 4, from the stored line whose ends were already cut
// off), accepted only as polyline characters and at most ROUTE_MAX long,
// never clamped (a cut polyline would draw a wrong line): it is drawn as a
// line in the tile, no map, nothing fetched. `color` is the route's
// tracker's colour, which the tile then wears: a label id (brick, slate,
// mustard, moss, plum, kraft) or a hex of the owner's own (D-37), else grey;
// with no route drawn the tile is the plain white one whatever it says. `hue` is still
// accepted from older links and ignored. All optional.
//
// A page's card is what was true when it was drawn, and private things never
// reach one: a record in a space, a tracker off its owner's profile, a
// private or off-profile column, an address that names nothing all get the
// app's own card (src/utils/pagePreview.js says the rules).
//
// Emoji are pictures Satori fetches; when they can't be fetched the card is
// drawn again without them, so a card never fails for want of one. If
// anything else throws, we return a 500 and callers fall back (no thumb, a
// plain link).

import { ImageResponse } from '@vercel/og'
// Pure, and their imports are too, so the edge bundler packs them with the
// function.
import { decodePolyline } from '../src/utils/route.js'
import { homeCard, shareCard } from '../src/utils/pagePreview.js'
import { drawCard, routeArt, HEIGHT, WIDTH } from '../og/board.js'
import { cardFor } from '../og/read.js'

export const config = { runtime: 'edge' }

// The app's faces (spec §3.4): Gabarito 800 for the titles, the figures and
// the wordmark; Rethink Sans 500 for the rest. From the @fontsource packages
// as woff, which Satori reads (it can't read woff2). Each URL is a literal
// relative to this file, the pattern Vercel's docs give for an edge
// function's font and the one @vercel/og uses for its own fallback font, so
// the bundler packs the files with the function. Satori keeps one file per
// name and weight, so the latin-ext files (the accents latin lacks: Ł, ź, ą)
// go in under names of their own and each face lists both, latin first
// (og/board.js); Satori picks per glyph down the list, and fetches what
// neither has (emoji, other scripts) itself.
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

// The longest `route` accepted (og.js#ogRouteParam keeps it to 600) and its
// characters (an encoded polyline's: ASCII 63 to 126).
const ROUTE_MAX = 1200
const ROUTE_CHARS = /^[\x3f-\x7e]+$/

// The `route` param as points, or null: only an encoded polyline's
// characters, at most ROUTE_MAX of them (never clamped: a cut line would be
// a wrong one), decoding to two points or more at precision 4.
function routePoints(raw) {
  if (typeof raw !== 'string' || raw.length < 2 || raw.length > ROUTE_MAX || !ROUTE_CHARS.test(raw)) return null
  const pts = decodePolyline(raw, 4)
  return Array.isArray(pts) && pts.length >= 2 ? pts : null
}

// The longest address looked up, and how long a drawing may wait on emoji.
const PATH_MAX = 512
const DRAW_MS = 6000

// A share link's card and the app's own are their params' for good; a
// page's card moves with its records; one drawn for want of an answer is
// asked for again soon.
const KEPT = 'public, max-age=86400, s-maxage=86400'
const LIVE = 'public, max-age=3600, s-maxage=3600'
const BRIEF = 'public, max-age=60, s-maxage=60'

const late = (ms) => new Promise((_, no) => setTimeout(() => no(new Error('The drawing took too long')), ms))

// A route as the tile's drawing, or null when there is none or it doesn't
// project (every point in one place): the tile is then laid out as one with
// no route.
function artOf(points) {
  if (!points || !routeArt(points, { size: 8, stroke: 'black', ground: 'white' })) return null
  return (box) => routeArt(points, box)
}

// The card as PNG bytes: with its emoji, or, when they can't be had (the
// fetch fails or never ends), without any.
async function png(card, { avatar = null, art = null } = {}) {
  const fonts = await loadFonts()
  const options = { width: WIDTH, height: HEIGHT, ...(fonts ? { fonts } : {}) }
  const draw = (plain) => new ImageResponse(drawCard(card, { avatar, art, plain }), options).arrayBuffer()
  try {
    return await Promise.race([draw(false), late(DRAW_MS)])
  } catch {
    return draw(true)
  }
}

export default async function handler(req) {
  try {
    const { searchParams } = new URL(req.url)
    const path = searchParams.get('path')
    let card
    let extras = {}
    let cache = KEPT
    if (path != null) {
      // A page's card. An address too long, or not a path, is the app's own.
      const got = path.startsWith('/') && path.length <= PATH_MAX ? await cardFor(path) : { card: homeCard(), settled: true }
      card = got.card
      extras = { avatar: got.avatar, art: artOf(got.route) }
      cache = got.settled ? LIVE : BRIEF
    } else {
      // A share link's card: an unknown kind reads as progress, and no kind
      // and no title is the app's own card. `hue` is ignored: older shared
      // links still carry a colour scheme's hue. A workout's public route is
      // drawn in the tile, which then wears its tracker's colour.
      const art = artOf(routePoints(searchParams.get('route')))
      card = shareCard(Object.fromEntries(['kind', 'title', 'subtitle', 'value', 'unit', 'handle', 'color'].map((k) => [k, searchParams.get(k) || ''])), { routed: !!art })
      extras = { art: card.kind === 'share' ? art : null }
    }
    return new Response(await png(card, extras), { headers: { 'content-type': 'image/png', 'cache-control': cache } })
  } catch (e) {
    return new Response(`og error: ${e?.message || 'unknown'}`, { status: 500 })
  }
}
