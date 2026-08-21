// Dynamic Open Graph card image (1200×630 PNG), rendered at the edge with
// @vercel/og (Satori). Used as the Bluesky embed thumbnail (fetched + uploaded
// as a blob by the client) and as the og:image on /s share landing pages.
//
// This is a Vercel Edge Function on the FRONTEND project (the app's own origin,
// where shared links point). It's independent of the Vite build. No JSX — the
// element tree is built with a small helper so the file needs no compile step
// beyond what Vercel does for edge functions.
//
// GRAIN (docs/grain.md): the card is DAY PAPER — flat #DEDCD6, ink type,
// hairline separation, square corners, no gradient, no glow, no blur. The
// accent appears only on the big value (a derived value) and on the today
// cell of the brand strip — the same core-sample mark the app icon wears.
//
// Query params: kind (challenge|log|goal|record|streak|referral|profile|invite),
// title, subtitle, value, unit, handle, hue (0–360, the scheme's accent hue).
// All optional; the card degrades to sensible defaults. If anything throws, we
// return a 500 and callers fall back (no thumb / plain link).

import { ImageResponse } from '@vercel/og'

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

// Grain day tokens (public/theme.css --pa/--tx/--dim/--hr/--hr2).
const PAPER = '#DEDCD6'
const INK = '#1D1F1E'
const DIM = '#5D5F5B'
const HAIRLINE = '#C5C3BC'
const HAIRLINE_STRONG = '#ADAAA1'

const clamp = (s, n) => {
  const v = String(s || '')
  return v.length > n ? `${v.slice(0, n - 1)}…` : v
}

// The core-sample mark: five day cells, today ringed in the accent — the same
// strip as the app icon / favicon, at footer scale.
function strip(accent) {
  const cell = (style) => el('div', { width: 13, height: 36, ...style })
  return el('div', { display: 'flex', alignItems: 'center', gap: 3, marginRight: 16 }, [
    cell({ background: INK }),
    cell({ border: `3px solid ${HAIRLINE_STRONG}` }),
    cell({ background: INK }),
    cell({ background: INK }),
    cell({ border: `4px solid ${accent}` }),
  ])
}

export default function handler(req) {
  try {
    const { searchParams } = new URL(req.url)
    const kindKey = searchParams.get('kind') || 'log'
    const label = KIND[kindKey] || KIND.log
    const title = clamp(searchParams.get('title') || 'tracker', 80)
    const subtitle = clamp(searchParams.get('subtitle') || '', 120)
    const value = clamp(searchParams.get('value') || '', 40)
    const unit = clamp(searchParams.get('unit') || '', 16)
    const handle = clamp(searchParams.get('handle') || '', 40)
    // Scheme = accent hue only. 212 is sky, the default; 41%/30% reproduces
    // the day accent seed (#2E4A6B) and keeps any hue readable on day paper.
    const hue = Math.max(0, Math.min(360, Number(searchParams.get('hue')) || 212))
    const accent = `hsl(${hue}, 41%, 30%)`

    const children = [
      // Kind label — the caps-label voice: dim, tracked, no icon.
      el('div', { display: 'flex', fontSize: 27, color: DIM, fontWeight: 600, letterSpacing: 5 }, label.toUpperCase()),
      // Title — ink.
      el('div', { display: 'flex', fontSize: title.length > 40 ? 62 : 78, fontWeight: 700, lineHeight: 1.05, marginTop: 24, color: INK }, title),
      // Subtitle — dim.
      subtitle
        ? el('div', { display: 'flex', fontSize: 34, color: DIM, marginTop: 18 }, subtitle)
        : null,
      // Big value — a DERIVED value, so it reads in the accent (rule 3).
      value
        ? el('div', { display: 'flex', alignItems: 'baseline', marginTop: 34 }, [
            el('div', { fontSize: 110, fontWeight: 700, color: accent, lineHeight: 1 }, value),
            unit ? el('div', { fontSize: 44, color: DIM, marginLeft: 16 }, unit) : null,
          ].filter(Boolean))
        : null,
    ].filter(Boolean)

    // Footer: a hairline, then the strip mark + wordmark left, handle right.
    const footer = el('div', {
      position: 'absolute', bottom: 52, left: 72, right: 72,
      display: 'flex', alignItems: 'center', justifyContent: 'space-between',
      borderTop: `2px solid ${HAIRLINE}`, paddingTop: 30,
      fontSize: 30, color: DIM,
    }, [
      el('div', { display: 'flex', alignItems: 'center' }, [
        strip(accent),
        el('div', { color: INK, fontWeight: 700 }, 'tracker'),
        el('div', { marginLeft: 12 }, 'on the AT Protocol'),
      ]),
      handle ? el('div', { color: INK, fontWeight: 600 }, `@${handle.replace(/^@/, '')}`) : null,
    ].filter(Boolean))

    const root = el('div', {
      width: '100%', height: '100%', display: 'flex', flexDirection: 'column',
      justifyContent: 'center', position: 'relative', background: PAPER,
      padding: '72px', paddingBottom: 150, fontFamily: 'sans-serif',
    }, [...children, footer])

    return new ImageResponse(root, {
      width: 1200,
      height: 630,
      headers: { 'cache-control': 'public, max-age=86400, s-maxage=86400' },
    })
  } catch (e) {
    return new Response(`og error: ${e?.message || 'unknown'}`, { status: 500 })
  }
}
