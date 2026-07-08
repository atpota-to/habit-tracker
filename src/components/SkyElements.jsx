import { useEffect, useMemo, useRef, useState } from 'react'
import {
  makeClouds,
  makeRain,
  makeFlyby,
  pickFlyby,
  pickRegime,
  regimeTargets,
  regimeHold,
  flybyGap,
} from '../utils/skyElements.js'

// Organic atmospheric elements over the living sky (docs/observatory.md).
// Rendered as the top layer of SkyBackdrop, so weather and traffic drift in
// FRONT of the sun/moon/stars but still behind all app content (the whole
// .sky-backdrop is z-index:-1). The pure model in utils/skyElements.js decides
// WHAT appears; this component owns the timers and the DOM:
//   - weather (cloud cover / rain / fog) rolls through as slow "fronts"; the
//     intensities land on --wx-* custom props and long CSS transitions ease them.
//   - flybys (planes, bird flocks, shooting stars, satellites) are scheduled at
//     jittered gaps, gated to day/night + weather, mounted, and unmounted after
//     their lifetime.
//
// Motion honors prefers-reduced-motion: flybys and rain are suppressed and the
// clouds/fog simply hold still (a calm, weathered sky), matching the global
// reduced-motion kill in 00-base.css.
//
// Dev/screenshot overrides (mirroring ?skyt in sky.js):
//   ?wx=clear|fair|cloudy|overcast|rain|fog  — pin a weather front
//   ?flyby=plane-day|plane-night|birds|shooting-star|satellite — force the type

function readParam(name) {
  try {
    if (typeof window === 'undefined') return null
    return new URLSearchParams(window.location.search).get(name)
  } catch {
    return null
  }
}

function prefersReducedMotion() {
  try {
    return typeof window !== 'undefined' && window.matchMedia('(prefers-reduced-motion: reduce)').matches
  } catch {
    return false
  }
}

export default function SkyElements({ sky }) {
  const forcedWx = readParam('wx')
  const forcedFlyby = readParam('flyby')
  const [reduced, setReduced] = useState(prefersReducedMotion)
  const [weather, setWeather] = useState({ cloud: 0, rain: 0, fog: 0 })
  const [flybys, setFlybys] = useState([])

  // The session's clouds, rain field + prevailing wind — generated once so the
  // sky reads as one coherent, unrepeating system as fronts change its opacity.
  const { clouds, rain } = useMemo(() => {
    const w = Math.random() < 0.5 ? 1 : -1
    return { clouds: makeClouds(Math.random, w), rain: makeRain(Math.random, w) }
  }, [])

  // Mount the rain drops only while it's actually raining (they animate
  // continuously, so we don't want the field running over a clear sky). Kept
  // mounted for the fade-out so the shower eases away with the container opacity
  // rather than vanishing mid-fall.
  const [rainMounted, setRainMounted] = useState(false)
  useEffect(() => {
    if (weather.rain > 0.02) {
      setRainMounted(true)
      return undefined
    }
    const t = window.setTimeout(() => setRainMounted(false), 6500)
    return () => window.clearTimeout(t)
  }, [weather.rain > 0.02])

  // Live environment (day/night from the sky frame + current cloud cover) read
  // by the flyby scheduler at spawn time, kept in a ref so the timer loop always
  // sees fresh values without re-subscribing.
  const envRef = useRef({ sunUp: 1, stars: 0, cloud: 0 })
  envRef.current = {
    sunUp: sky?.sunUp ?? 1,
    stars: sky?.stars ?? 0,
    cloud: weather.cloud,
  }

  // Track reduced-motion live (users can toggle it without a reload).
  useEffect(() => {
    let mq
    try {
      mq = window.matchMedia('(prefers-reduced-motion: reduce)')
    } catch {
      return undefined
    }
    const onChange = () => setReduced(mq.matches)
    mq.addEventListener?.('change', onChange)
    return () => mq.removeEventListener?.('change', onChange)
  }, [])

  // Weather fronts: roll a regime, ease toward its targets (CSS transitions do
  // the smoothing), hold a few minutes, repeat. A pinned ?wx holds indefinitely.
  useEffect(() => {
    let timer
    const roll = () => {
      setWeather(regimeTargets(pickRegime(Math.random, forcedWx)))
      timer = window.setTimeout(roll, forcedWx ? 2 ** 31 - 1 : regimeHold())
    }
    roll()
    return () => window.clearTimeout(timer)
  }, [forcedWx])

  // Flyby scheduler: attempt a crossing every jittered gap, gated by the live
  // environment. Suppressed entirely under reduced motion.
  useEffect(() => {
    if (reduced) {
      setFlybys([])
      return undefined
    }
    let timer
    const removals = new Set()
    const tick = () => {
      const type = pickFlyby(envRef.current, Math.random, forcedFlyby)
      if (type) {
        const d = makeFlyby(type, envRef.current, Math.random)
        if (d) {
          setFlybys((cur) => [...cur, d])
          const rm = window.setTimeout(() => {
            setFlybys((cur) => cur.filter((f) => f.id !== d.id))
            removals.delete(rm)
          }, d.life)
          removals.add(rm)
        }
      }
      timer = window.setTimeout(tick, flybyGap())
    }
    // First crossing arrives soon after load, then settles into the jittered cadence.
    timer = window.setTimeout(tick, 3000 + Math.random() * 6000)
    return () => {
      window.clearTimeout(timer)
      removals.forEach((rm) => window.clearTimeout(rm))
    }
  }, [reduced, forcedFlyby])

  return (
    <div className={`sky-elements${reduced ? ' is-static' : ''}`} aria-hidden="true">
      <div className="sky-clouds" style={{ '--wx-cloud': weather.cloud.toFixed(3) }}>
        {clouds.map((c) => (
          <div
            key={c.id}
            className="sky-cloud"
            style={{
              top: `${c.top}%`,
              opacity: c.opacity,
              '--cloud-scale': c.scale.toFixed(3),
              animationDuration: `${c.dur.toFixed(1)}s`,
              animationDelay: `${c.delay.toFixed(1)}s`,
              animationDirection: c.wind < 0 ? 'reverse' : 'normal',
            }}
          />
        ))}
      </div>

      <div className="sky-fog" style={{ '--wx-fog': weather.fog.toFixed(3) }}>
        <div className="sky-fog-band sky-fog-1" />
        <div className="sky-fog-band sky-fog-2" />
      </div>

      <div className="sky-rain" style={{ '--wx-rain': weather.rain.toFixed(3) }}>
        {rainMounted &&
          rain.map((d) => (
            <span
              key={d.id}
              className="sky-drop"
              style={{
                left: `${d.left}%`,
                height: `${d.len}px`,
                width: `${d.width}px`,
                opacity: d.opacity,
                '--drop-ang': `${d.angle.toFixed(1)}deg`,
                '--drop-x': `${d.drift.toFixed(1)}vh`,
                animationDuration: `${d.dur.toFixed(2)}s`,
                animationDelay: `${d.delay.toFixed(2)}s`,
              }}
            />
          ))}
      </div>

      <div className="sky-flybys">
        {flybys.map((f) => (
          <Flyby key={f.id} f={f} />
        ))}
      </div>
    </div>
  )
}

// One flyby element. All crossing types share the .sky-fly translate animation
// (x0→x1 across the viewport) with an inner wrapper mirrored by direction so the
// silhouette faces its travel; shooting stars streak on their own transform.
function Flyby({ f }) {
  if (f.type === 'shooting-star') {
    return (
      <div
        className="sky-shooting"
        style={{
          top: `${f.top}%`,
          left: `${f.left}%`,
          '--ss-dir': f.dir,
          '--ss-ang': `${f.angle}deg`,
          '--ss-len': `${f.len}px`,
          '--ss-travel': `${f.travel}vw`,
          animationDuration: `${f.dur.toFixed(2)}s`,
        }}
      >
        <span className="sky-shooting-head" />
      </div>
    )
  }

  const flyStyle = {
    top: `${f.top}%`,
    '--fly-dir': f.dir,
    '--fly-x0': f.dir === 1 ? '-40vw' : '120vw',
    '--fly-x1': f.dir === 1 ? '120vw' : '-40vw',
    animationDuration: `${f.dur.toFixed(1)}s`,
  }

  if (f.type === 'birds') {
    return (
      <div className="sky-fly sky-flock" style={flyStyle}>
        <div className="sky-fly-inner">
          {f.members.map((m, i) => (
            <span
              key={i}
              className="sky-bird"
              style={{
                transform: `translate(${m.dx.toFixed(1)}px, ${m.dy.toFixed(1)}px)`,
                '--bird-w': `${m.w.toFixed(1)}px`,
                '--flap': `${m.flap.toFixed(2)}s`,
                '--flap-delay': `${m.delay.toFixed(2)}s`,
              }}
            >
              <BirdGlyph />
            </span>
          ))}
        </div>
      </div>
    )
  }

  if (f.type === 'satellite') {
    return (
      <div className="sky-fly sky-satellite" style={{ ...flyStyle, '--sat-ang': `${f.angle}deg` }}>
        <div className="sky-fly-inner">
          <span className="sky-satellite-dot" />
        </div>
      </div>
    )
  }

  // plane-day (contrail) / plane-night (nav lights)
  const night = f.type === 'plane-night'
  return (
    <div
      className={`sky-fly sky-plane${night ? ' sky-plane-night' : ''}`}
      style={{
        ...flyStyle,
        '--plane-scale': f.scale.toFixed(2),
        '--plane-op': (f.opacity ?? 1).toFixed(2),
      }}
    >
      <div className="sky-fly-inner">
        {!night && <span className="sky-contrail" />}
        <PlaneGlyph />
        {night && (
          <span className="sky-plane-lights">
            <span className="sky-nav sky-nav-red" />
            <span className="sky-nav sky-nav-green" />
            <span className="sky-nav sky-strobe" />
          </span>
        )}
      </div>
    </div>
  )
}

// A small right-facing gull silhouette — two swept wing arcs (currentColor so
// day/dusk tint it via CSS); the wrapper's scaleY flap animates it.
function BirdGlyph() {
  return (
    <svg className="sky-bird-svg" viewBox="0 0 22 10" fill="none" aria-hidden="true">
      <path
        d="M1 7 C4.2 1.4 8 1.4 11 6 C14 1.4 17.8 1.4 21 7"
        stroke="currentColor"
        strokeWidth="1.7"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  )
}

// A right-facing airliner planform seen from below — pointed nose, slim
// fuselage, swept-back wings and a smaller swept tailplane (the shape a jet
// makes at altitude, matching the reference). Symmetric about the centerline;
// day = dark against the light sky, night = a darker body carrying the lights.
function PlaneGlyph() {
  return (
    <svg className="sky-plane-svg" viewBox="0 0 48 32" aria-hidden="true">
      <path d="M44 16 L42 14.9 L37 14.2 L30 14 L13.5 4.6 L15.8 6.9 L24.5 13.8 L13 13.8 L12 13.6 L7 9.6 L8.5 11 L10.5 13.6 L6 16 L10.5 18.4 L8.5 21 L7 22.4 L12 18.4 L13 18.2 L24.5 18.2 L15.8 25.1 L13.5 27.4 L30 18 L37 17.8 L42 17.1 Z" />
    </svg>
  )
}
