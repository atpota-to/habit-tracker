import { useState } from 'react'
import Section from '../grain/Section.jsx'
import { Group } from '../grain/Row.jsx'
import Progress from '../grain/Progress.jsx'
import CoreSample from '../grain/CoreSample.jsx'
import RunningBand from '../grain/RunningBand.jsx'

// "Today at a glance" — a compact, honest sample of what the app shows you once
// you're in. The old version was a glass panel of tinted tiles floating over the
// live sky; Grain has neither glass nor sky, so it is now one hairline section of
// the real primitives. One readout is genuinely live (the band's clock ticks and
// press-hold/tap really toggles it); the rest are fixed sample values. Throwaway
// local state, no auth and no store, so it runs on the logged-out page.
//
// The cast is deliberately DISJOINT from the tracker-type showcase below, with
// one exception: "Deep work · Writing" here is the same session TimeSection
// demonstrates — same tracker, same category, same mechanic — seen twice on
// purpose. On a page whose closing pitch is data honesty, one tracker must
// never show two different values, and the sleep chart lives only in the
// Insights section where it is labelled as the feature.

// A fixed 28-day habit history, deterministic, not random.
const HEAT = [
  1, 1, 1, 0, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1,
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

// The demo clock arrives mid-session: 41:12 already on it, still running.
const DEMO_ELAPSED_MS = (41 * 60 + 12) * 1000

export default function LandingPanel() {
  const [startedAt, setStartedAt] = useState(() => Date.now() - DEMO_ELAPSED_MS)

  return (
    <>
      <Section label="Today">
        <Group>
          {/* "12-day streak" is 85px of nowrap value; at 320px it left the name
              47px and the app's own showcase row rendered "M..". */}
          <CoreSample label="Meditation" days={DAYS} value="12 days" />
          {/* The row IS the control — the same RunningBand the Time section
              demonstrates, not an inert readout with a button floating below. */}
          <RunningBand
            label="Deep work"
            category="Writing"
            running={startedAt != null}
            startedAt={startedAt}
            onStart={() => setStartedAt(Date.now())}
            onStop={() => setStartedAt(null)}
          />
        </Group>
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
