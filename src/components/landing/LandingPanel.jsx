import { useState, useEffect } from 'react'
import { Play, Square } from 'lucide-react'
import Section from '../grain/Section.jsx'
import Row, { Group } from '../grain/Row.jsx'
import Btn from '../grain/Btn.jsx'
import Bars from '../grain/Bars.jsx'
import Progress from '../grain/Progress.jsx'
import CoreSample from '../grain/CoreSample.jsx'
import { formatClock } from '../../utils/duration.js'

// "Today at a glance" — a compact, honest sample of what the app shows you once
// you're in. The old version was a glass panel of tinted tiles floating over the
// live sky; Grain has neither glass nor sky, so it is now one hairline section of
// the real primitives. One readout is genuinely live (the stopwatch ticks and
// toggles); the rest are fixed sample values. Throwaway local state, no auth and
// no store, so it runs on the logged-out page.

// A fixed 28-day habit history, deterministic, not random.
const HEAT = [
  1, 1, 1, 0, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1,
]
const SLEEP = [
  { key: 'mon', label: 'Mon', value: 6.2 },
  { key: 'tue', label: 'Tue', value: 7.4 },
  { key: 'wed', label: 'Wed', value: 5.2 },
  { key: 'thu', label: 'Thu', value: 8.0 },
  { key: 'fri', label: 'Fri', value: 8.4 },
  { key: 'sat', label: 'Sat', value: 7.0 },
  { key: 'sun', label: 'Sun', value: 8.0 },
]
const RACE = [
  { r: 1, name: 'maya', pct: 92 },
  { r: 2, name: 'you', pct: 81, me: true },
  { r: 3, name: 'devin', pct: 64 },
]

// Day keys for the core sample, oldest → newest.
const DAYS = HEAT.map((kept, i) => {
  const d = new Date()
  d.setDate(d.getDate() - (HEAT.length - 1 - i))
  const key = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
  return { date: key, state: kept ? 'kept' : 'missed' }
})

export default function LandingPanel() {
  const [running, setRunning] = useState(true)
  const [secs, setSecs] = useState(41 * 60 + 12)

  useEffect(() => {
    if (!running) return
    const id = setInterval(() => setSecs((s) => s + 1), 1000)
    return () => clearInterval(id)
  }, [running])

  return (
    <>
      <Section label="Today">
        <Group>
          {/* "12-day streak" is 85px of nowrap value; at 320px it left the name
              47px and the app's own showcase row rendered "M..". */}
          <CoreSample label="Morning run" days={DAYS} value="12 days" />
          {/* A running clock is a LIVE value — the one thing the accent is for. */}
          <Row units={2} label="Deep work" sub="Reading" value={formatClock(secs)} tone={running ? 'accent' : 'ink'} />
        </Group>
        <div className="g-mt-3">
          <Btn
            size="sm"
            icon={running ? <Square size={13} /> : <Play size={13} />}
            onClick={() => setRunning((v) => !v)}
            ariaLabel={running ? 'Stop the timer' : 'Start the timer'}
          >
            {running ? 'Stop' : 'Start'}
          </Btn>
        </div>
      </Section>

      <Section label="Hours slept · goal 8">
        <Bars data={SLEEP} goal={8} max={9} axis={['Mon', 'Sun']} ariaLabel="Hours slept this week, goal 8" />
      </Section>

      <Section label="Summer reading race">
        <Group>
          {RACE.map((row) => (
            <Progress
              key={row.name}
              className={row.me ? 'g-u--on' : undefined}
              label={`${row.r} · ${row.name}`}
              value={row.pct}
              max={100}
            />
          ))}
        </Group>
      </Section>
    </>
  )
}
