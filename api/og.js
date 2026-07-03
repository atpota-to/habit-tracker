// Dynamic Open Graph card image (1200×630 PNG), rendered at the edge with
// @vercel/og (Satori). Used as the Bluesky embed thumbnail (fetched + uploaded
// as a blob by the client) and as the og:image on /s share landing pages.
//
// This is a Vercel Edge Function on the FRONTEND project (the app's own origin,
// where shared links point). It's independent of the Vite build. No JSX — the
// element tree is built with a small helper so the file needs no compile step
// beyond what Vercel does for edge functions.
//
// Query params: kind (challenge|log|goal|record|streak|referral|profile|invite),
// title, subtitle, value, unit, handle, hue (0–360). All optional; the card
// degrades to sensible defaults. If anything throws, we return a 500 and callers
// fall back (no thumb / plain link).

import { ImageResponse } from '@vercel/og'

export const config = { runtime: 'edge' }

const el = (type, style, children) => ({ type, props: { style, ...(children !== undefined ? { children } : {}) } })

const KIND = {
  challenge: { icon: '🏆', label: 'Challenge' },
  invite: { icon: '👋', label: 'Invitation' },
  log: { icon: '📈', label: 'Progress' },
  goal: { icon: '🎯', label: 'Goal reached' },
  record: { icon: '🏅', label: 'Personal record' },
  streak: { icon: '🔥', label: 'Streak' },
  referral: { icon: '🎁', label: 'Join me' },
  profile: { icon: '👤', label: 'Profile' },
}

const clamp = (s, n) => {
  const v = String(s || '')
  return v.length > n ? `${v.slice(0, n - 1)}…` : v
}

export default function handler(req) {
  try {
    const { searchParams } = new URL(req.url)
    const kindKey = searchParams.get('kind') || 'log'
    const k = KIND[kindKey] || KIND.log
    const title = clamp(searchParams.get('title') || 'tracker', 80)
    const subtitle = clamp(searchParams.get('subtitle') || '', 120)
    const value = clamp(searchParams.get('value') || '', 40)
    const unit = clamp(searchParams.get('unit') || '', 16)
    const handle = clamp(searchParams.get('handle') || '', 40)
    const hue = Math.max(0, Math.min(360, Number(searchParams.get('hue')) || 245))

    const accent = `hsl(${hue} 90% 62%)`
    const accentSoft = `hsl(${hue} 90% 62% / 0.16)`
    const bg = '#0a0a0c'
    const text = '#f6f6f8'
    const muted = 'hsl(240 6% 62%)'

    const children = [
      // Accent glow top-left.
      el('div', {
        position: 'absolute', top: -260, left: -180, width: 700, height: 700,
        borderRadius: 700, background: accentSoft, filter: 'blur(40px)',
      }),
      // Top row: kind label.
      el('div', { display: 'flex', alignItems: 'center', fontSize: 30, color: accent, fontWeight: 700, letterSpacing: '0.02em' }, [
        el('div', { fontSize: 40, marginRight: 14 }, k.icon),
        el('div', {}, k.label.toUpperCase()),
      ]),
      // Title.
      el('div', { display: 'flex', fontSize: title.length > 40 ? 62 : 78, fontWeight: 800, lineHeight: 1.05, marginTop: 26, color: text }, title),
      // Subtitle.
      subtitle
        ? el('div', { display: 'flex', fontSize: 34, color: muted, marginTop: 18 }, subtitle)
        : null,
      // Big value.
      value
        ? el('div', { display: 'flex', alignItems: 'baseline', marginTop: 34 }, [
            el('div', { fontSize: 110, fontWeight: 800, color: accent, lineHeight: 1 }, value),
            unit ? el('div', { fontSize: 44, color: muted, marginLeft: 16 }, unit) : null,
          ].filter(Boolean))
        : null,
    ].filter(Boolean)

    // Footer: brand + handle.
    const footer = el('div', {
      position: 'absolute', bottom: 56, left: 72, right: 72,
      display: 'flex', alignItems: 'center', justifyContent: 'space-between',
      fontSize: 30, color: muted,
    }, [
      el('div', { display: 'flex', alignItems: 'center' }, [
        el('div', { width: 34, height: 34, borderRadius: 9, background: accent, marginRight: 14 }),
        el('div', { color: text, fontWeight: 700 }, 'tracker'),
        el('div', { marginLeft: 12 }, 'on the AT Protocol'),
      ]),
      handle ? el('div', { color: text, fontWeight: 600 }, `@${handle.replace(/^@/, '')}`) : null,
    ].filter(Boolean))

    const root = el('div', {
      width: '100%', height: '100%', display: 'flex', flexDirection: 'column',
      justifyContent: 'center', position: 'relative', background: bg,
      padding: '72px', fontFamily: 'sans-serif',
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
