import { useState, useEffect } from 'react'
import { Plus } from 'lucide-react'
import Section from '../grain/Section.jsx'
import Row, { Group } from '../grain/Row.jsx'
import Btn from '../grain/Btn.jsx'
import Badge from '../grain/Badge.jsx'
import Toggle from '../grain/Toggle.jsx'
import Table from '../grain/Table.jsx'
import Bars from '../grain/Bars.jsx'
import Progress from '../grain/Progress.jsx'
import CoreSample from '../grain/CoreSample.jsx'
import ScrubRow from '../grain/ScrubRow.jsx'
import RunningBand from '../grain/RunningBand.jsx'
import MarginJot from '../grain/MarginJot.jsx'
import { hhmm } from '../../utils/grain.js'

// The tracker-type showcase. The old version was a bento of tinted, glassy,
// glowing tiles; Grain has no tiles, so this is now a run of hairline sections —
// and each one is the REAL primitive, wired to throwaway local state. A visitor
// scrubs an actual scrub row, holds an actual running band, jots into an actual
// margin jot. Nothing here touches auth or the store.

// Last `n` local day keys, oldest → newest (today is the right-most cell).
function lastDays(n) {
  const out = []
  for (let i = n - 1; i >= 0; i--) {
    const d = new Date()
    d.setDate(d.getDate() - i)
    out.push(`${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`)
  }
  return out
}

const WEEK = lastDays(7)

function NumberSection() {
  const [ml, setMl] = useState(1250)
  const [kept, setKept] = useState([true, true, true, false, true, true, false])

  const streak = (() => {
    let n = 0
    for (let i = kept.length - 1; i >= 0; i--) {
      if (!kept[i]) break
      n++
    }
    return n
  })()

  const days = WEEK.map((date, i) => ({ date, state: kept[i] ? 'kept' : 'missed' }))

  return (
    <Section label="Number — scrub, toggle, count" action={<Badge>Number</Badge>}>
      <Group>
        <ScrubRow
          label="Water"
          sub="today"
          value={ml}
          min={0}
          max={2000}
          step={50}
          target={2000}
          unit="ml"
          format={(v) => `${(v / 1000).toFixed(2)} L`}
          parse={(s) => Math.round(parseFloat(s) * 1000)}
          onChange={setMl}
          onCommit={setMl}
        />
        <Toggle
          label="Did I run today?"
          sub={`${streak}-day streak`}
          checked={kept[kept.length - 1]}
          onChange={(next) => setKept((p) => p.map((v, i) => (i === p.length - 1 ? next : v)))}
          onLabel="Kept"
          offLabel="Not yet"
        />
        <CoreSample label="Morning run" days={days} cells={7} value={`${kept.filter(Boolean).length}/7`} />
      </Group>
      <p className="g-lede g-mt-3">
        Drag along the row to set a value; tap the row to flip a habit. The row is the control — there are no
        steppers and no sliders.
      </p>
    </Section>
  )
}

function TimeSection() {
  const [startedAt, setStartedAt] = useState(null)
  return (
    <Section label="Time — one clock, every device" action={<Badge>Time</Badge>}>
      <Group>
        <RunningBand
          label="Deep work"
          category="Writing"
          running={startedAt != null}
          startedAt={startedAt}
          onStart={() => setStartedAt(Date.now())}
          onStop={() => setStartedAt(null)}
        />
      </Group>
      <p className="g-lede g-mt-3">
        Press and hold to start, tap to stop. In the app the running clock is a record on your own account, so a
        session started on your phone stops on your laptop.
      </p>
    </Section>
  )
}

function ListSection() {
  const [logs, setLogs] = useState([
    { t: '08:12', text: 'Planted tomato starts' },
    { t: '18:40', text: 'Covered the beds, frost tonight' },
  ])
  return (
    <Section label="List — a running log" action={<Badge>List</Badge>}>
      <div>
        {logs.map((e, i) => (
          <div className="g-jot" key={i}>
            <div className="g-jot-gut">
              <span>{e.t}</span>
            </div>
            <div className="g-jot-text g-grow g-trunc">{e.text}</div>
          </div>
        ))}
        <MarginJot
          placeholder="Add to the garden log…"
          ariaLabel="Add a garden log entry"
          onCommit={(text) => setLogs((l) => [...l.slice(-3), { t: hhmm(), text }])}
        />
      </div>
      <p className="g-lede g-mt-3">
        The gutter keeps the time so you only write words. Press Enter and the line commits.
      </p>
    </Section>
  )
}

const NEXT_BOOKS = [
  { title: 'A Psalm for the Wild-Built', rating: 5 },
  { title: 'The Fifth Season', rating: 5 },
  { title: 'Babel', rating: 4 },
]

function DatasetSection() {
  const [rows, setRows] = useState([
    { title: 'Piranesi', rating: 5 },
    { title: 'Project Hail Mary', rating: 4 },
    { title: 'The Left Hand of Darkness', rating: 5 },
    { title: 'Klara and the Sun', rating: 4 },
  ])
  return (
    <Section
      label="Multi-field — typed rows"
      action={
        <Btn
          size="sm"
          variant="quiet"
          icon={<Plus size={14} />}
          onClick={() => setRows((p) => [...p.slice(-3), NEXT_BOOKS[p.length % NEXT_BOOKS.length]])}
        >
          Log a book
        </Btn>
      }
    >
      <Table
        columns={[
          { key: 'title', label: 'Book' },
          { key: 'rating', label: 'Rating', numeric: true },
        ]}
        rows={rows.map((r, i) => ({ id: `${r.title}-${i}`, cells: { title: r.title, rating: `${r.rating}/5` } }))}
      />
      <p className="g-lede g-mt-3">
        Define the columns once — exercise, sets, reps, weight; book, rating, pages — and every entry is a row.
      </p>
    </Section>
  )
}

const STEPS = ['Outline chapters', 'Draft 10k words', 'First edit', 'Send to readers']

function ProjectSection() {
  const [done, setDone] = useState([true, true, false, false])
  const count = done.filter(Boolean).length
  return (
    <Section label="Project — milestones" action={<Badge>Project</Badge>}>
      <Group>
        {STEPS.map((s, i) => (
          <Toggle
            key={s}
            label={s}
            checked={done[i]}
            onChange={(next) => setDone((p) => p.map((v, j) => (j === i ? next : v)))}
            onLabel="Done"
            offLabel="To do"
          />
        ))}
        <Progress label="Finish the novel" value={count} max={STEPS.length} />
      </Group>
    </Section>
  )
}

const SLEEP = [
  { key: 'mon', label: 'Mon', value: 6.5 },
  { key: 'tue', label: 'Tue', value: 7 },
  { key: 'wed', label: 'Wed', value: 6 },
  { key: 'thu', label: 'Thu', value: 7.5 },
  { key: 'fri', label: 'Fri', value: 8 },
  { key: 'sat', label: 'Sat', value: 8.5 },
  { key: 'sun', label: 'Sun', value: 7.5 },
]

function InsightsSection() {
  return (
    <Section label="Insights — your own dashboards">
      <Bars data={SLEEP} goal={8} max={9} axis={['Mon', 'Sun']} ariaLabel="Hours slept this week, goal 8" />
      <p className="g-lede g-mt-3">
        Every tracker becomes charts you arrange into reports — bars, calendars and stats, saved to your account
        like everything else.
      </p>
    </Section>
  )
}

const SOURCES = [
  { nsid: 'app.bsky.feed.post', label: 'Posts' },
  { nsid: 'fm.teal.alpha.feed.play', label: 'Songs played' },
  { nsid: 'social.popfeed.feed.listItem', label: 'Books' },
]

function ConnectedSection() {
  const [i, setI] = useState(0)
  useEffect(() => {
    if (window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches) return
    const id = setInterval(() => setI((v) => (v + 1) % SOURCES.length), 3200)
    return () => clearInterval(id)
  }, [])
  return (
    <Section label="Connected — trackers that log themselves">
      <Group>
        {SOURCES.map((s, idx) => (
          <Row key={s.nsid} label={s.nsid} value={s.label} tone={idx === i ? 'ink' : 'quiet'} on={idx === i} />
        ))}
      </Group>
      <p className="g-lede g-mt-3">
        Point a tracker at another collection in your own account and it fills itself in — posts, scrobbles,
        anything already on the network.
      </p>
    </Section>
  )
}

export default function LandingBento() {
  return (
    <>
      <NumberSection />
      <TimeSection />
      <ListSection />
      <DatasetSection />
      <ProjectSection />
      <InsightsSection />
      <ConnectedSection />
    </>
  )
}
