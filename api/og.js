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
// title, subtitle, value, unit, handle. `hue` is still accepted from older
// links and ignored. All optional; the card degrades to sensible defaults. If
// anything throws, we return a 500 and callers fall back (no thumb / plain
// link).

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
  referral: 'Join me',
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
// the bundler packs the files with the function. latin-ext carries the
// accents latin lacks; Satori falls back glyph by glyph, and fetches what
// neither has (emoji, other scripts) itself.
const FONT_FILES = [
  { name: 'Gabarito', weight: 800, url: new URL('../node_modules/@fontsource/gabarito/files/gabarito-latin-800-normal.woff', import.meta.url) },
  { name: 'Gabarito', weight: 800, url: new URL('../node_modules/@fontsource/gabarito/files/gabarito-latin-ext-800-normal.woff', import.meta.url) },
  { name: 'Rethink Sans', weight: 500, url: new URL('../node_modules/@fontsource/rethink-sans/files/rethink-sans-latin-500-normal.woff', import.meta.url) },
  { name: 'Rethink Sans', weight: 500, url: new URL('../node_modules/@fontsource/rethink-sans/files/rethink-sans-latin-ext-500-normal.woff', import.meta.url) },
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

const DISPLAY = 'Gabarito'
const TEXT = 'Rethink Sans'

const clamp = (s, n) => {
  const v = String(s || '')
  return v.length > n ? `${v.slice(0, n - 1)}…` : v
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

export default async function handler(req) {
  try {
    const { searchParams } = new URL(req.url)
    // An unknown kind reads as progress; no kind at all is the plain app
    // card (the tagline, no label).
    const kindKey = searchParams.get('kind')
    const label = kindKey ? KIND[kindKey] || KIND.log : ''
    const title = clamp(searchParams.get('title') || APP_TAGLINE, 80)
    const subtitle = clamp(searchParams.get('subtitle') || '', 120)
    const value = clamp(searchParams.get('value') || '', 40)
    const unit = clamp(searchParams.get('unit') || '', 16)
    const handle = clamp(searchParams.get('handle') || '', 40)
    // `hue` is read and discarded: older shared links still carry a colour
    // scheme's hue, and the card has no colour to spend it on.

    const long = title.length > 40
    // A figure with its window ("14.1 of 20 km this week") steps down a size.
    const wide = value.length > 14
    const body = [
      // The kind, in the caption voice: dim, sentence case, no icon.
      label ? el('div', { display: 'flex', fontFamily: TEXT, fontWeight: 500, fontSize: 30, lineHeight: 1.2, color: DIM, marginBottom: 14 }, label) : null,
      el('div', {
        display: 'flex', fontFamily: DISPLAY, fontWeight: 800, color: INK,
        fontSize: long ? 60 : 76, lineHeight: 1.06, letterSpacing: long ? -1.2 : -1.52, textWrap: 'balance',
      }, title),
      // The figure: derived, so it reads in ink. The unit after it, in dim.
      value
        ? el('div', { display: 'flex', alignItems: 'baseline', marginTop: 22 }, [
            el('div', { fontFamily: DISPLAY, fontWeight: 800, fontSize: wide ? 84 : 116, lineHeight: 1, letterSpacing: wide ? -2.52 : -3.48, color: INK }, value),
            unit ? el('div', { fontFamily: DISPLAY, fontWeight: 800, fontSize: wide ? 40 : 46, color: DIM, marginLeft: 16 }, unit) : null,
          ].filter(Boolean))
        : null,
      subtitle
        ? el('div', { display: 'flex', fontFamily: TEXT, fontWeight: 500, fontSize: 32, lineHeight: 1.3, color: DIM, marginTop: value ? 18 : 22, textWrap: 'balance' }, subtitle)
        : null,
    ].filter(Boolean)

    // D0a's top row: the mark and the name left, the reading (here the
    // handle) right.
    const top = el('div', { display: 'flex', alignItems: 'center', justifyContent: 'space-between' }, [
      el('div', { display: 'flex', alignItems: 'center' }, [
        mark(),
        el('div', { fontFamily: DISPLAY, fontWeight: 800, fontSize: 32, color: INK, marginLeft: 18 }, APP_NAME),
      ]),
      handle ? el('div', { fontFamily: TEXT, fontWeight: 500, fontSize: 30, color: DIM }, `@${handle.replace(/^@/, '')}`) : null,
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
