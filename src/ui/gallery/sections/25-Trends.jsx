// Trends and Insights (D-51, P26; no artboard: spec §6 "Trends and
// Insights"): the charts a tracker's page, the Insights view and a
// challenge's page draw. Every figure here is made up. The models are the
// real ones (utils/trend.js, utils/challengeLines.js), so the gallery shows
// what the screens draw.
import { useMemo, useState } from 'react'
import SeriesChart from '../../charts/SeriesChart.jsx'
import MonthHeat from '../../charts/MonthHeat.jsx'
import WeekdayBars from '../../charts/WeekdayBars.jsx'
import SparkPair from '../../charts/SparkPair.jsx'
import WeekGrid from '../../charts/WeekGrid.jsx'
import LinesChart from '../../charts/LinesChart.jsx'
import Standings from '../../Standings.jsx'
import { monthShades, trendModel, weekdayModel } from '../../../utils/trend.js'
import { challengeLines } from '../../../utils/challengeLines.js'
import { hsvToHex } from '../../../utils/customColor.js'
import s from './25-Trends.module.css'

export const title = 'Trends and Insights'

// Sunday 18 October 2026, as the artboards' week.
const NOW = new Date(2026, 9, 18, 20, 20)
const key = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
const back = (n) => {
  const d = new Date(NOW)
  d.setDate(d.getDate() - n)
  return key(d)
}
const entry = (date, value, i) => ({ uri: `at://did:plc:gallery/app.ethogram.entry/${date}-${i}`, value: { date, value, createdAt: `${date}T09:00:00.000Z` } })

// Run: three or four runs a week for four months, a weekly goal of 20 km.
const RUN = {
  uri: 'at://did:plc:gallery/app.ethogram.number/run',
  substrate: 'number',
  value: { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, color: 'brick', goal: { type: 'reach', aggregation: 'sum', scope: 'current', period: 'week', targetValue: 200 } },
}
const RUN_ENTRIES = []
for (let n = 120; n >= 0; n--) {
  const beat = (n * 7 + 3) % 11
  if (beat < 5) RUN_ENTRIES.push(entry(back(n), 38 + ((n * 13) % 9) * 7, 'r'))
}

// Mood: a rating a day for five weeks.
const MOOD = {
  uri: 'at://did:plc:gallery/app.ethogram.number/mood',
  substrate: 'number',
  value: { name: 'Mood', inputMethod: 'rating', rating: { min: 1, max: 5 }, color: 'plum' },
}
const MOOD_ENTRIES = []
for (let n = 34; n >= 0; n--) if (n % 9 !== 4) MOOD_ENTRIES.push(entry(back(n), Math.max(1, Math.min(5, Math.round(3.2 + Math.sin(n / 2.6) * 1.1 + (((n * 7) % 3) - 1) * 0.5))), 'm'))

function Spec({ caption, children }) {
  return (
    <div className={s.spec}>
      <span className={s.caption}>{caption}</span>
      {children}
    </div>
  )
}

function Group({ title: name, note, children }) {
  return (
    <div className={s.group}>
      <h3 className={s.groupTitle}>{name}</h3>
      {note && <p className={s.note}>{note}</p>}
      {children}
    </div>
  )
}

// A chart with its readout: the picked point's name, figure and note.
function Series({ tracker, entries, range, color }) {
  const model = useMemo(() => trendModel(tracker, entries, { range, now: NOW }), [tracker, entries, range])
  const [picked, setPicked] = useState(null)
  if (!model) return null
  const at = picked == null ? model.pick : Math.min(picked, model.points.length - 1)
  const p = model.points[at]
  return (
    <div className={s.panel} data-label={color}>
      <p className={s.read}>
        <span className={s.when}>{p.when}</span>
        <span className={s.figure}>{p.text}</span>
        {p.note && <span className={s.readNote}>{p.note}</span>}
      </p>
      <SeriesChart
        kind={model.kind}
        points={model.points}
        axis={model.axis}
        reference={model.reference}
        picked={at}
        onPick={setPicked}
        valueText={(i) => `${model.points[i].when}: ${model.points[i].text}`}
        label={model.label}
        height={180}
      />
    </div>
  )
}

function Heat({ tracker, entries, color }) {
  const shades = useMemo(() => monthShades(tracker, entries, '2026-10'), [tracker, entries])
  const [picked, setPicked] = useState(null)
  if (!shades) return null
  const words = (d) => `${d} October: ${shades.texts[d - 1] || 'nothing'}`
  return (
    <div className={s.panel} data-label={color}>
      <p className={s.read}>
        <span className={s.when}>{picked ? words(picked) : 'October'}</span>
      </p>
      <MonthHeat
        days={31}
        startWeekday={3}
        shades={shades.shades}
        steps={shades.steps}
        today={18}
        weekdays={['M', 'T', 'W', 'T', 'F', 'S', 'S']}
        picked={picked}
        onPick={setPicked}
        dayLabel={words}
        label="October"
      />
      <p className={s.legend} aria-hidden="true">
        <span>{shades.legend[0]}</span>
        <span className={s.ramp}>
          {Array.from({ length: shades.steps }, (_, i) => (
            <span key={i} className={s.rampStep} style={{ '--n': i + 1, '--of': shades.steps }} />
          ))}
        </span>
        <span>{shades.legend[1]}</span>
      </p>
    </div>
  )
}

function Weekdays({ tracker, entries, color, range }) {
  const model = useMemo(() => weekdayModel(tracker, entries, { range, now: NOW }), [tracker, entries, range])
  if (!model) return null
  return (
    <div className={s.panel} data-label={color}>
      <WeekdayBars days={model.days} max={model.max} label={model.label} />
      <p className={s.captionLine}>{model.caption}</p>
    </div>
  )
}

// One month against the one before, running totals on one scale.
const SPARK_NOW = [0, 5.2, 5.2, 11.3, 11.3, 11.3, 19.1, 19.1, 25, 25, 33.4, 33.4, 33.4, 40.2, 47.6]
const SPARK_BEFORE = [4.1, 4.1, 9, 9, 9, 14.2, 14.2, 14.2, 20.5, 20.5, 20.5, 26.8, 26.8, 31, 31, 31, 36.2, 36.2, 40, 40, 40, 44.1, 44.1, 48, 48, 52.3, 52.3, 55, 55, 58.1]

// A colour of the owner's own (D-37), made here since a hex lives only in tokens.css.
const OWN_COLOUR = hsvToHex({ h: 185, s: 0.9, v: 0.53 })
const WEEK_ROWS = [
  { key: 'run', name: 'Run', color: 'brick', cells: [1, 0, 3, 0, 1, 4, 2].map((step, i) => ({ step, text: `${[3, 0, 8, 1, 3, 11, 6][i]} of 12 weeks` })) },
  { key: 'mood', name: 'Mood', color: 'plum', cells: [4, 4, 3, 4, 3, 2, 3].map((step) => ({ step, text: `${step * 3} of 12 weeks` })) },
  { key: 'water', name: 'Water', color: 'slate', cells: [4, 4, 4, 3, 4, 2, 1].map((step) => ({ step, text: `${step * 3} of 12 weeks` })) },
  { key: 'custom', name: 'Sketchbook', color: OWN_COLOUR, cells: [0, 2, 0, 2, 0, 3, 4].map((step) => ({ step, text: `${step * 3} of 12 weeks` })) },
]
const TOGETHER_ROWS = [
  { key: 'rowan', name: 'Rowan', color: 'moss', cells: [0, 4, 0, 4, 0, 4, 0].map((step) => ({ step, text: step ? 'Logged' : 'Nothing' })) },
  { key: 'you', name: 'You', color: 'moss', cells: [4, 0, 4, 0, 4, null, null].map((step) => ({ step, text: step == null ? 'Still to come' : step ? 'Logged' : 'Nothing' })) },
]

// A challenge to 100 km in October, three people.
const CHALLENGE = {
  substrate: 'number',
  startDate: '2026-10-01T00:00:00.000Z',
  endDate: '2026-10-31T00:00:00.000Z',
  goal: { type: 'reach', aggregation: 'sum', targetValue: 1000 },
  template: { inputMethod: 'value', unit: 'km', scale: 1 },
}
const days = (per, skip) => {
  const m = new Map()
  for (let d = 1; d <= 18; d++) if ((d + skip) % 2 === 0) m.set(`2026-10-${String(d).padStart(2, '0')}`, per + ((d * 7) % 5) / 2)
  return m
}
const MEMBERS = [
  { id: 'mira', name: 'Mira Okafor', days: days(6.2, 0), current: 0 },
  { id: 'me', name: 'Alex', you: true, days: days(4.6, 1), current: 0 },
  { id: 'sam', name: 'Sam Lee', days: days(2.4, 0), current: 0 },
]

function Lines() {
  const model = useMemo(() => challengeLines(CHALLENGE, MEMBERS, { now: NOW }), [])
  const [picked, setPicked] = useState(null)
  const at = picked == null ? model.last : Math.min(picked, model.last)
  const read = model.readout(at)
  return (
    <div className={s.panel} data-label="brick">
      <LinesChart lines={model.lines} slots={model.slots} count={model.count} axis={model.axis} xTicks={model.xTicks} guide={model.guide} picked={at} onPick={setPicked} valueText={model.valueText} label={model.label} height={200} />
      <p className={`${s.read} ${s.readUnder}`}>
        <span className={s.when}>{read.title}</span>
        {read.rows.map((r) => (
          <span key={r.id} className={s.readNote}>
            {r.name} <b>{r.value}</b>
          </span>
        ))}
        <span className={s.readNote}>
          Pace <b>{read.pace}</b> {read.paceNote}
        </span>
      </p>
    </div>
  )
}

export function Section() {
  return (
    <>
      <Group
        title="SeriesChart"
        note="One series over time with an axis: bars for what adds up, a line for readings. The dashed line is the goal, a limit or the average. The plot is one tab stop, a slider over its points: the pointer, a drag or the arrow keys move the pick, and the screen prints the picked point beside it."
      >
        <div className={s.grid}>
          <Spec caption="What adds up, by week, against a weekly goal">
            <Series tracker={RUN} entries={RUN_ENTRIES} range="3m" color="brick" />
          </Spec>
          <Spec caption="Readings, by day, against their average">
            <Series tracker={MOOD} entries={MOOD_ENTRIES} range="4w" color="plum" />
          </Spec>
        </div>
      </Group>

      <Group title="MonthHeat" note="A month shaded by how much each day held, one hue from faint to the solid. The day’s number sits over its block, never on it. A grid with one tab stop; the arrows move a day or a week.">
        <div className={s.grid}>
          <Spec caption="What adds up: against the tracker’s own busy day">
            <Heat tracker={RUN} entries={RUN_ENTRIES} color="brick" />
          </Spec>
          <Spec caption="A rating: by its own steps">
            <Heat tracker={MOOD} entries={MOOD_ENTRIES} color="plum" />
          </Spec>
        </div>
      </Group>

      <Group title="WeekdayBars" note="The seven days of the week against each other, each bar with its own figure. The day or two that lead wear the mark.">
        <div className={s.grid}>
          <Spec caption="Totals">
            <Weekdays tracker={RUN} entries={RUN_ENTRIES} range="3m" color="brick" />
          </Spec>
          <Spec caption="Averages">
            <Weekdays tracker={MOOD} entries={MOOD_ENTRIES} range="4w" color="plum" />
          </Spec>
        </div>
      </Group>

      <Group title="SparkPair" note="This period’s running line over the one before’s, on one scale. A period still under way stops part of the way across.">
        <div className={s.grid}>
          <Spec caption="In a row, beside its words">
            <div className={s.panel} data-label="brick">
              <div className={s.sparkRow}>
                <span>
                  <b>Run</b> 47.6 km
                </span>
                <SparkPair className={s.spark} now={SPARK_NOW} before={SPARK_BEFORE} label="Run this month against last month, up to the same day: 47.6 km against 31 km" />
                <span className={s.readNote}>16.6 km more</span>
              </div>
            </div>
          </Spec>
        </div>
      </Group>

      <Group title="WeekGrid" note="Rows down, the days of the week across. A real table. Each row is shaded in its own colour, one hue, light to dark; a day that hasn’t come (step null) is an outline.">
        <div className={s.grid}>
          <Spec caption="Your week: how often each day held something">
            <div className={s.panel}>
              <WeekGrid rows={WEEK_ROWS} legend={['Rarely', 'Always']} label="How often each weekday held something, the last 12 weeks" />
            </div>
          </Spec>
          <Spec caption="A group’s week: who logged on each day">
            <div className={s.panel}>
              <WeekGrid rows={TOGETHER_ROWS} label="Who logged on each day this week" />
            </div>
          </Spec>
        </div>
      </Group>

      <Group
        title="LinesChart"
        note="Several running totals over the same days against a dashed guide. Emphasis, not a colour a person: yours in the label’s mark, everyone else’s a quiet grey, named by the readout under it in the order the dots sit. One tab stop, a slider over the days."
      >
        <div className={s.grid}>
          <Spec caption="A challenge to 100 km">
            <Lines />
          </Spec>
        </div>
      </Group>

      <Group title="Standings, with a note" note="A row’s `note` is a short line under its figure: where the row stands against the pace.">
        <div className={s.grid}>
          <Spec caption="Against the pace">
            <div className={s.panel} data-label="brick">
              <Standings
                color="brick"
                rows={[
                  { id: 'mo', rank: 1, name: 'Mira Okafor', value: '58.3', fraction: 1, note: '3.5 km ahead' },
                  { id: 'me', rank: 2, name: 'You', value: '47.6', fraction: 0.82, you: true, note: '7.2 km behind' },
                  { id: 'sl', rank: 3, name: 'Sam Lee', value: '22.4', fraction: 0.38, note: '32.4 km behind' },
                ]}
                unit="km"
                ariaLabel="Standings, total km"
              />
            </div>
          </Spec>
        </div>
      </Group>
    </>
  )
}
