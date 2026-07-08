import { useEffect, useState } from 'react'
import { skyForChoice, skyDebugDate, moonLitPath, moonTilt } from '../utils/sky.js'
import { getThemeChoice } from '../utils/theme.js'
import SkyElements from './SkyElements.jsx'

// The living sky (docs/observatory.md). Mounted ONCE at the app root — behind
// the logged-in shell AND the landing page. Applies the current sky frame as
// inline --sky-* custom properties on <html>, keeps data-theme-mode in step
// with the sun when the theme choice is 'system' (= auto / live sky), and
// tints the browser/PWA chrome via <meta name="theme-color">. Re-applies every
// minute, on tab focus/visibility, and when the theme choice changes
// (utils/theme.js dispatches 'tracker:themechoice').
//
// Dev/screenshot override: ?skyt=HH:MM freezes the whole sky system at that
// local time — sky.js#skyDebugDate is shared with SkyKicker and Quick Log so
// the backdrop, the kicker phase, and the day/night copy always agree.

export function applySkyFrame(frame, forceMode = false) {
  const el = document.documentElement
  const s = el.style
  s.setProperty('--sky-0', frame.stops[0])
  s.setProperty('--sky-1', frame.stops[1])
  s.setProperty('--sky-2', frame.stops[2])
  s.setProperty('--sky-3', frame.stops[3])
  s.setProperty('--sky-horizon', frame.horizon)
  s.setProperty('--sky-horizon-a', String(frame.horizonA.toFixed(3)))
  s.setProperty('--sky-stars', String(frame.stars.toFixed(3)))
  s.setProperty('--sky-sun', String(frame.sun.toFixed(3)))

  // Celestial bodies: the sun + moon that actually rise, arc and set, plus the
  // ambient luminance that lets their light touch the UI (theme.css --sky-lum).
  const cel = frame.sunPos && frame.moonPos ? frame : null
  if (cel) {
    s.setProperty('--sky-sun-up', String(cel.sunPos.up))
    s.setProperty('--sky-sun-x', cel.sunPos.x.toFixed(3))
    s.setProperty('--sky-sun-alt', cel.sunPos.alt.toFixed(3))
    s.setProperty('--sky-moon-up', String(cel.moonPos.up))
    s.setProperty('--sky-moon-x', cel.moonPos.x.toFixed(3))
    s.setProperty('--sky-moon-alt', cel.moonPos.alt.toFixed(3))
    s.setProperty('--sky-moon-illum', cel.moonIllum.toFixed(3))
    s.setProperty('--sky-lum', cel.lum.toFixed(3))
  }

  // In auto ('system') the clock owns light/dark; pinned choices already set
  // the attribute via setThemeChoice, and frame.mode matches the pin anyway.
  // `forceMode` (the logged-out landing) makes the live clock win even over a
  // stale pin, so the marketing sky is never stuck at a previously-pinned night.
  if ((forceMode || getThemeChoice() === 'system') && el.getAttribute('data-theme-mode') !== frame.mode) {
    el.setAttribute('data-theme-mode', frame.mode)
  }

  // Seamless iOS/Android chrome: status bar matches the zenith color.
  const meta = document.querySelector('meta[name="theme-color"]')
  if (meta) meta.setAttribute('content', frame.stops[0])

  // Keep the root's opaque background in step with the LIVE sky. It's the
  // fallback the browser paints wherever the fixed .sky-backdrop can't reach —
  // the safe-area insets behind iOS Safari's status bar / bottom toolbar. The
  // pre-paint script (index.html) seeds a flat mode color before JS, but only
  // this keeps it current: otherwise a returning-then-signed-out user who once
  // pinned dark keeps a near-black root under a live DAY sky, which reads as a
  // dark band over the top/bottom safe areas. Use the horizon stop so the
  // bottom inset blends with the lower sky (the top inset is the zenith-tinted
  // theme-color bar above).
  el.style.backgroundColor = frame.stops[3]
}

// The moon: a soft-glowing orb carved to the current phase by a true elliptical
// terminator (moonLitPath), used as a clip so the unlit limb is transparent and
// the real sky shows through — correct on night, dusk or day. A gentle halo
// follows the lit shape; a faint limb-darkening reads it as a sphere; a small
// per-date tilt keeps phases from sitting bolt-upright. Position/rise/set stay on
// the --sky-moon-* custom properties (05-sky.css).
function SkyMoon({ path, tilt }) {
  return (
    <svg className="sky-moon" viewBox="0 0 100 100" aria-hidden="true">
      <defs>
        <radialGradient id="skyMoonFace" cx="42%" cy="38%" r="72%">
          <stop offset="0" stopColor="#f2f8ff" />
          <stop offset="52%" stopColor="#d3e3ff" />
          <stop offset="100%" stopColor="#a7c2ef" />
        </radialGradient>
        <radialGradient id="skyMoonLimb" cx="50%" cy="50%" r="50%">
          <stop offset="64%" stopColor="#0a1330" stopOpacity="0" />
          <stop offset="100%" stopColor="#0a1330" stopOpacity="0.38" />
        </radialGradient>
        {/* userSpaceOnUse (not the default objectBoundingBox): the halo region is
            a FIXED box around the disc, so a thin crescent's small path bbox can't
            shrink the region and clip the blur into a hard rectangle that would
            drift into view on scroll. */}
        <filter id="skyMoonHalo" filterUnits="userSpaceOnUse" x="-40" y="-40" width="180" height="180">
          <feGaussianBlur stdDeviation="5" />
        </filter>
        <clipPath id="skyMoonLit">
          <path d={path || 'M0 0'} />
        </clipPath>
      </defs>
      {path && (
        <g transform={`rotate(${tilt} 50 50)`}>
          <path d={path} fill="#bcd6ff" fillOpacity="0.8" filter="url(#skyMoonHalo)" />
          <g clipPath="url(#skyMoonLit)">
            <circle cx="50" cy="50" r="40" fill="url(#skyMoonFace)" />
            <circle cx="50" cy="50" r="40" fill="url(#skyMoonLimb)" />
          </g>
        </g>
      )}
    </svg>
  )
}

// `live` forces the live clock sky regardless of any stored pin — the logged-out
// landing passes it so the marketing sky is always the living hero (never stuck
// at a night a returning-then-signed-out user once pinned). Signed in, the
// user's own theme choice is honored.
export default function SkyBackdrop({ live = false }) {
  const [moon, setMoon] = useState({ path: '', tilt: 0 })
  // A lightweight day/night signal for SkyElements — enough to gate which
  // weather traffic (day planes/birds vs. night lights/shooting stars) fits the
  // current sky, without it re-deriving the frame on its own clock.
  const [sky, setSky] = useState({ sunUp: 1, stars: 0 })

  useEffect(() => {
    const frozen = skyDebugDate()
    const tick = () => {
      const now = frozen || new Date()
      const frame = skyForChoice(live ? 'system' : getThemeChoice(), now)
      applySkyFrame(frame, live)
      setMoon({
        path: moonLitPath(frame.moonIllum ?? 0, frame.moonWaxing ?? true),
        tilt: moonTilt(now),
      })
      setSky({ sunUp: frame.sunPos?.up ?? (frame.mode === 'light' ? 1 : 0), stars: frame.stars })
    }

    tick()
    const id = setInterval(tick, 60_000)
    const onWake = () => {
      if (!document.hidden) tick()
    }
    document.addEventListener('visibilitychange', onWake)
    window.addEventListener('focus', onWake)
    window.addEventListener('tracker:themechoice', tick)
    return () => {
      clearInterval(id)
      document.removeEventListener('visibilitychange', onWake)
      window.removeEventListener('focus', onWake)
      window.removeEventListener('tracker:themechoice', tick)
    }
  }, [live])

  return (
    <div className="sky-backdrop" aria-hidden="true">
      <div className="sky-gradient" />
      <div className="sky-glow" />
      <SkyMoon path={moon.path} tilt={moon.tilt} />
      <div className="sky-sun" />
      <div className="sky-stars-wrap">
        <div className="sky-stars sky-stars-a" />
        <div className="sky-stars sky-stars-b" />
      </div>
      <SkyElements sky={sky} />
    </div>
  )
}
