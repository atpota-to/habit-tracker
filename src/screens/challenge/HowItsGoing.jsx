// "How it's going" on a challenge (D-47; spec §6 "Trends and Insights"):
// everyone's running total since the first day, yours in the challenge's
// colour and the others in grey, against the even pace to its target, and
// for a group what its totals come to and who logged on each day this week.
//
// Everything here is worked out on this device (utils/challengeLines.js)
// from what the page already reads: your entries, a group's space, a public
// board's people from the index. Nothing is stored. A member whose days
// couldn't be read has no line and is named; a read that failed says so with
// Try again and never draws anyone at zero.
import { useMemo, useState } from 'react'
import { Card, LinesChart, Loading, Section, SkeletonText, Tick, WeekGrid } from '../../ui'
import ReadFailed from '../friends/ReadFailed.jsx'
import { challengeLines, togetherModel } from '../../utils/challengeLines.js'
import { nameList } from '../../utils/insights.js'
import s from './HowItsGoing.module.css'

const TITLE = 'How it’s going'

/** Does the block have anything to show (so the page can leave it out whole)? */
export function hasLines(lines) {
  return !!lines?.measure && (lines.members.length > 0 || lines.loading)
}

function Legend({ items, axis }) {
  return (
    <div className={s.legendRow} aria-hidden="true">
      <ul className={s.legend}>
        {items.map((it) => (
          <li key={it.key} className={s.legendItem}>
            <span className={s.swatch} data-kind={it.key} />
            {it.label}
          </li>
        ))}
      </ul>
      {axis && <span className={s.axisWords}>{axis}</span>}
    </div>
  )
}

// The picked day: its name, then each line's figure, highest first (the
// order the dots sit in on that day), and the pace's.
function Readout({ read, unit }) {
  return (
    <div className={s.readout}>
      <p className={s.day}>
        <Tick value={read.title}>{read.title}</Tick>
      </p>
      <ul className={s.people}>
        {read.rows.map((r) => (
          <li key={r.id} className={s.person} data-you={r.you || undefined}>
            {r.you && <span className={s.key} data-kind="you" aria-hidden="true" />}
            <span className={s.name}>{r.name}</span> <span className={s.figure}>{r.value}</span>
            {unit && <span className="sr"> {unit}</span>}
          </li>
        ))}
        {read.pace && (
          <li className={s.person} data-pace>
            <span className={s.key} data-kind="pace" aria-hidden="true" />
            <span className={s.name}>Pace</span> <span className={s.figure}>{read.pace}</span>
            {unit && <span className="sr"> {unit}</span>}
            {read.paceNote && <span className={s.paceNote}> {read.paceNote}</span>}
          </li>
        )}
      </ul>
    </div>
  )
}

function Together({ model, color }) {
  const rows = useMemo(() => model.rows.map((r) => ({ key: r.key, name: r.name, color, cells: r.cells })), [model.rows, color])
  return (
    <div className={s.together}>
      <h3 className={s.subhead}>Together</h3>
      <p className={s.total}>
        <strong>{model.total}</strong> between you, {model.since}
      </p>
      <WeekGrid rows={rows} weekdays={model.weekdays} weekdayNames={model.weekdayNames} label={model.label} className={s.week} />
      <p className={s.note}>{model.sentence}</p>
    </div>
  )
}

export default function HowItsGoing({ challenge, lines, color, now, space = false, desk = false }) {
  const v = challenge.value
  const model = useMemo(() => challengeLines(v, lines.members, { now, measure: lines.measure }), [v, lines.members, lines.measure, now])
  const together = useMemo(() => (space ? togetherModel(v, lines.members, { now, measure: lines.measure }) : null), [space, v, lines.members, lines.measure, now])
  const [picked, setPicked] = useState(null)
  // A pick past the days there are (a new day, another challenge) goes back to the latest.
  const last = model.ready ? model.last : 0
  const index = picked == null || picked > last ? last : picked

  let body
  if (!model.ready) {
    body = lines.loading ? (
      <Loading label="Loading how it’s going">
        <SkeletonText lines={4} />
      </Loading>
    ) : null
  } else {
    const read = model.readout(index)
    const others = model.missing.filter((n) => n !== 'you')
    body = (
      <div data-label={color} className={s.body}>
        <Legend items={model.legend} axis={model.axisWords} />
        <LinesChart
          lines={model.lines}
          slots={model.slots}
          count={model.count}
          axis={model.axis}
          xTicks={model.xTicks}
          guide={model.guide}
          picked={index}
          onPick={setPicked}
          valueText={model.valueText}
          label={model.label}
          drawKey={`${challenge.uri}:${model.lines.length}`}
          height={desk ? 240 : 200}
          className={s.chart}
        />
        <Readout read={read} unit={model.unit} />
        {lines.failed && (
          <ReadFailed onRetry={lines.retry} busy={lines.loading} offline="Everyone else’s lines need a connection." className={s.failed}>
            Couldn’t load everyone else’s lines.
          </ReadFailed>
        )}
        {!lines.failed && others.length > 0 && <p className={s.note}>{`No line for ${nameList(others)}: their entries couldn’t be read.`}</p>}
        {lines.more > 0 && <p className={s.note}>{`The lines are yours and the leaders’. ${lines.more} more ${lines.more === 1 ? 'person is' : 'people are'} in the standings.`}</p>}
        {together && <Together model={together} color={color} />}
      </div>
    )
  }
  if (!body) return null
  return desk ? (
    <Card title={TITLE} pad="lg" className={s.card}>
      {body}
    </Card>
  ) : (
    <Section title={TITLE} className={s.section}>
      {body}
    </Section>
  )
}
