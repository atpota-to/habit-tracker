import { useEffect, useState } from 'react'
import { skyForChoice, phaseGreeting } from '../utils/sky.js'
import { getThemeChoice } from '../utils/theme.js'

// The observatory date line — "Monday, July 6 · Golden hour" — rendered in the
// mono telemetry voice above a page title. Tracks the live sky phase (ticks
// once a minute; pinned day/night skies read their fixed phase).
export default function SkyKicker() {
  const [now, setNow] = useState(() => new Date())

  useEffect(() => {
    const id = setInterval(() => setNow(new Date()), 60_000)
    return () => clearInterval(id)
  }, [])

  const frame = skyForChoice(getThemeChoice(), now)
  const date = now.toLocaleDateString(undefined, { weekday: 'long', month: 'long', day: 'numeric' })
  return (
    <div className="sky-kicker">
      {date} · {phaseGreeting(frame.phase)}
    </div>
  )
}
