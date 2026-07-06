import { useEffect } from 'react'
import { skyForChoice } from '../utils/sky.js'
import { getThemeChoice } from '../utils/theme.js'

// The living sky (docs/observatory.md). Mounted ONCE at the app root — behind
// the logged-in shell AND the landing page. Applies the current sky frame as
// inline --sky-* custom properties on <html>, keeps data-theme-mode in step
// with the sun when the theme choice is 'system' (= auto / live sky), and
// tints the browser/PWA chrome via <meta name="theme-color">. Re-applies every
// minute, on tab focus/visibility, and when the theme choice changes
// (utils/theme.js dispatches 'tracker:themechoice').
//
// Dev/screenshot override: ?skyt=HH:MM (or decimal hours, e.g. ?skyt=19.5)
// freezes the sky at that local time.

function debugDate() {
  try {
    const raw = new URLSearchParams(window.location.search).get('skyt')
    if (!raw) return null
    const d = new Date()
    if (raw.includes(':')) {
      const [h, m] = raw.split(':').map(Number)
      if (Number.isFinite(h)) d.setHours(h, Number.isFinite(m) ? m : 0, 0, 0)
    } else {
      const h = Number(raw)
      if (!Number.isFinite(h)) return null
      d.setHours(Math.floor(h), Math.round((h % 1) * 60), 0, 0)
    }
    return d
  } catch {
    return null
  }
}

export function applySkyFrame(frame) {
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

  // In auto ('system') the clock owns light/dark; pinned choices already set
  // the attribute via setThemeChoice, and frame.mode matches the pin anyway.
  if (getThemeChoice() === 'system' && el.getAttribute('data-theme-mode') !== frame.mode) {
    el.setAttribute('data-theme-mode', frame.mode)
  }

  // Seamless iOS/Android chrome: status bar matches the zenith color.
  const meta = document.querySelector('meta[name="theme-color"]')
  if (meta) meta.setAttribute('content', frame.stops[0])
}

export default function SkyBackdrop() {
  useEffect(() => {
    const frozen = debugDate()
    const tick = () => applySkyFrame(skyForChoice(getThemeChoice(), frozen || new Date()))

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
  }, [])

  return (
    <div className="sky-backdrop" aria-hidden="true">
      <div className="sky-gradient" />
      <div className="sky-glow" />
      <div className="sky-sun" />
      <div className="sky-stars-wrap">
        <div className="sky-stars sky-stars-a" />
        <div className="sky-stars sky-stars-b" />
      </div>
    </div>
  )
}
