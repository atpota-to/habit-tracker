// Dynamic Open Graph card image (1200×630 PNG), rendered at the edge with
// @vercel/og (Satori). Used as the Bluesky embed thumbnail (fetched + uploaded
// as a blob by the client) and as the og:image on /s share landing pages.
//
// This is a Vercel Edge Function on the FRONTEND project (the app's own origin,
// where shared links point). It's independent of the Vite build. No JSX — the
// element tree is built with a small helper so the file needs no compile step
// beyond what Vercel does for edge functions.
//
// MULTITRACK (docs/multitrack.md §A): the card is DAY PAPER — flat #ECEBE6,
// ink type, a rule for separation, square corners, no gradient, no glow, no
// blur, NO ACCENT. A derived value reads in ink; the only colour on the card
// is the record dot at the head of the brand mark's playhead, the same mark
// the app icon wears.
//
// Query params: kind (challenge|log|goal|record|streak|referral|profile|invite),
// title, subtitle, value, unit, handle. `hue` is still accepted from older
// links and ignored — a scheme changes nothing visible any more (§L). All
// optional; the card degrades to sensible defaults. If anything throws, we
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

// Multitrack day tokens (public/theme.css --pa / --tx / --dim / --hr / --rec).
const PAPER = '#ECEBE6'
const INK = '#1B1B1A'
const DIM = '#6B6A66'
const HAIRLINE = '#D2D0C9'
const RECORD = '#C0392B'

const clamp = (s, n) => {
  const v = String(s || '')
  return v.length > n ? `${v.slice(0, n - 1)}…` : v
}

// The brand mark: two lanes of marks with the playhead across them and the
// record dot at its head — the app icon at footer scale. Nothing sits right of
// the playhead; the future is empty paper.
function mark() {
  const bar = (w) => el('div', { width: w, height: 15, background: INK })
  const lane = (widths) =>
    el('div', { display: 'flex', alignItems: 'center', gap: 5, height: 15 }, widths.map(bar))
  return el('div', { display: 'flex', alignItems: 'flex-end', marginRight: 16 }, [
    el('div', { display: 'flex', flexDirection: 'column', gap: 6 }, [lane([30, 15]), lane([48])]),
    el('div', { display: 'flex', flexDirection: 'column', alignItems: 'center', marginLeft: 7 }, [
      el('div', { width: 10, height: 10, borderRadius: 5, background: RECORD }),
      el('div', { width: 3, height: 44, background: INK }),
    ]),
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
    // `hue` is read and discarded: older shared links still carry the scheme's
    // accent hue, and Multitrack has no accent to spend it on (§A.2, §L).

    const children = [
      // Kind label — the caps-label voice: dim, tracked, no icon.
      el('div', { display: 'flex', fontSize: 27, color: DIM, fontWeight: 600, letterSpacing: 5 }, label.toUpperCase()),
      // Title — ink.
      el('div', { display: 'flex', fontSize: title.length > 40 ? 62 : 78, fontWeight: 700, lineHeight: 1.05, marginTop: 24, color: INK }, title),
      // Subtitle — dim.
      subtitle
        ? el('div', { display: 'flex', fontSize: 34, color: DIM, marginTop: 18 }, subtitle)
        : null,
      // Big value — a derived figure, so it reads in INK. There is no accent.
      value
        ? el('div', { display: 'flex', alignItems: 'baseline', marginTop: 34 }, [
            el('div', { fontSize: 110, fontWeight: 700, color: INK, lineHeight: 1 }, value),
            unit ? el('div', { fontSize: 44, color: DIM, marginLeft: 16 }, unit) : null,
          ].filter(Boolean))
        : null,
    ].filter(Boolean)

    // Footer: a rule, then the brand mark + wordmark left, handle right.
    const footer = el('div', {
      position: 'absolute', bottom: 52, left: 72, right: 72,
      display: 'flex', alignItems: 'center', justifyContent: 'space-between',
      borderTop: `2px solid ${HAIRLINE}`, paddingTop: 30,
      fontSize: 30, color: DIM,
    }, [
      el('div', { display: 'flex', alignItems: 'center' }, [
        mark(),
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
