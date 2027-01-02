// Data display: the small charts every tile, card and inspector draws, the
// linear progress bar and a tracker's metric tiles (P8.2, no artboard).
// Sample data is Alex Rivera's week (Monday 12 to Sunday 18 October) from
// the artboards.
import MiniBars from '../../charts/MiniBars.jsx'
import MiniLine from '../../charts/MiniLine.jsx'
import DayBoxes from '../../charts/DayBoxes.jsx'
import Ring from '../../charts/Ring.jsx'
import TrendLine from '../../charts/TrendLine.jsx'
import MonthGrid from '../../charts/MonthGrid.jsx'
import HBar from '../../charts/HBar.jsx'
import RouteLine from '../../charts/RouteLine.jsx'
import ProgressBar from '../../ProgressBar.jsx'
import Tile from '../../Tile.jsx'
import Board from '../../Board.jsx'
import Skeleton, { Loading } from '../../Skeleton.jsx'
import { decodePolyline, encodePolyline, projectRoute } from '../../../utils/route.js'
import s from './20-Data.module.css'

export const title = 'Data display'

const LABELS = ['brick', 'slate', 'mustard', 'moss', 'plum', 'kraft', 'grey']
const DAYS = ['M', 'T', 'W', 'T', 'F', 'S', 'S']
const DAYS_LONG = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Today']
const RUN = [null, null, null, 8.0, null, 6.1, null]
const MOOD = [3, 4, 2, 3, 4, 4, null]
const WATER = [8, 7, 8, 6, 8, 8, 5]
const WEIGHT = [72.0, 71.9, 72.0, 71.8, 71.8, 71.9, 71.7, 71.6, 71.6, 71.5, 71.5, 71.4]
const RUN_DAYS = [2, 4, 7, 9, 11, 15, 17]

// A made-up loop (no real place: a wobbly oval drawn from a formula), cut
// short at both ends as a public route is, encoded and decoded as a stored
// route would be (utils/route.js), then projected as RouteFigure does.
const LOOP = encodePolyline(
  Array.from({ length: 160 }, (_, i) => {
    const a = 2 * Math.PI * (0.07 + (i / 159) * 0.86)
    const r = 1 + 0.16 * Math.sin(3 * a + 0.4) + 0.07 * Math.cos(7 * a + 1)
    return { lat: 0.012 * r * Math.sin(a), lon: 0.018 * r * Math.cos(a) }
  }),
)
const route = (width, height, pad) => projectRoute(decodePolyline(LOOP), { width, height, pad })
const ROUTE_SM = route(64, 48, 5)
const ROUTE_MD = route(160, 100, 7)
const ROUTE_LG = route(320, 180, 10)

function Spec({ caption, children }) {
  return (
    <div className={s.spec}>
      <span className={s.caption}>{caption}</span>
      {children}
    </div>
  )
}

function Group({ title, note, children }) {
  return (
    <div className={s.group}>
      <h3 className={s.groupTitle}>{title}</h3>
      {note && <p className={s.note}>{note}</p>}
      {children}
    </div>
  )
}

export function Section() {
  return (
    <>
      <Group
        title="MiniBars"
        note="A week of amounts. Empty days are soft stubs; today's dashed bar is the amount still to come."
      >
        <div className={s.grid}>
          <Spec caption="On a tile, 5.9 km still to come">
            <div className={s.tint} data-label="brick">
              <span className={s.tintTitle}>Run</span>
              <MiniBars
                className={s.push}
                values={RUN}
                pending={5.9}
                labels={DAYS}
                height={72}
                label="Run this week: Thursday 8.0 km, Saturday 6.1 km, 5.9 km to go tonight"
              />
            </div>
          </Spec>
          <Spec caption="Today logged">
            <div className={s.tint} data-label="slate">
              <span className={s.tintTitle}>Water</span>
              <MiniBars
                className={s.push}
                values={WATER}
                labels={DAYS}
                longLabels={DAYS_LONG}
                max={8}
                format={(v) => `${v} glasses`}
              />
            </div>
          </Spec>
          <Spec caption="On a check-in card">
            <div className={s.solid} data-label="brick" data-surface="solid">
              <span className={s.solidTitle}>Run, this week</span>
              <MiniBars values={RUN} pending={5.9} labels={DAYS} tone="solid" height={64} label="Run this week: Thursday 8.0 km, Saturday 6.1 km, today not yet" />
            </div>
          </Spec>
          <Spec caption="On the check-in surface">
            <div className={s.dark} data-label="brick" data-surface="dark">
              <span className={s.darkTitle}>Run, this week</span>
              <MiniBars values={RUN} pending labels={DAYS} tone="dark" height={64} label="Run this week: Thursday 8.0 km, Saturday 6.1 km, today not yet" />
            </div>
          </Spec>
        </div>
        <div className={s.grid7}>
          {LABELS.map((l) => (
            <div key={l} className={s.tint} data-label={l}>
              <span className={s.tintTitle}>{l}</span>
              <MiniBars className={s.push} values={RUN} pending={5.9} labels={DAYS} height={48} label={`${l} sample week`} />
            </div>
          ))}
        </div>
      </Group>

      <Group title="MiniLine" note="Ratings with dots. The hollow dashed point is today, not rated yet.">
        <div className={s.grid}>
          <Spec caption="On a tile, with the average">
            <div className={s.tint} data-label="plum">
              <div className={s.row}>
                <span className={s.tintTitle}>Mood</span>
                <span className={s.tintMeta}>Average 3.3 · not rated today</span>
              </div>
              <MiniLine
                className={s.push}
                values={MOOD}
                baseline={3.3}
                pending
                labels={DAYS}
                height={56}
                label="Mood this week: 3, 4, 2, 3, 4, 4. Not yet today."
              />
            </div>
          </Spec>
          <Spec caption="On a check-in card">
            <div className={s.solid} data-label="plum" data-surface="solid">
              <span className={s.solidHint}>Your last six days</span>
              <MiniLine
                values={MOOD}
                pending
                tone="solid"
                labels={['M', 'T', 'W', 'T', 'F', 'S', 'Today']}
                label="Your last six days: 3, 4, 2, 3, 4, 4. Yesterday was Good."
              />
            </div>
          </Spec>
          <Spec caption="On the check-in surface">
            <div className={s.dark} data-label="plum" data-surface="dark">
              <span className={s.darkTitle}>Mood, this week</span>
              <MiniLine
                values={MOOD}
                pending
                tone="dark"
                height={70}
                labels={['M', 'T', 'W', 'T', 'F', 'S', 'Today']}
                label="Monday 3, Tuesday 4, Wednesday 2, Thursday 3, Friday 4, Saturday 4. Today not yet."
              />
              <span className={s.darkTitle}>Average 3.3. Yesterday: Good.</span>
            </div>
          </Spec>
          <Spec caption="A missed day breaks the line">
            <div className={s.tint} data-label="kraft">
              <span className={s.tintTitle}>Sleep quality</span>
              <MiniLine className={s.push} values={[4, 3, null, 2, 3, 5, 4]} labels={DAYS} longLabels={DAYS_LONG} height={56} />
            </div>
          </Spec>
        </div>
      </Group>

      <Group title="DayBoxes" note="Yes or no. Done is filled, missed is an outline, today not yet is dashed.">
        <div className={s.grid}>
          <Spec caption="A week">
            <div className={s.tint} data-label="moss">
              <span className={s.tintTitle}>Stretch</span>
              <DayBoxes
                className={s.push}
                days={['missed', 'done', 'done', 'done', 'done', 'done', 'pending']}
                label="Done Tuesday to Saturday. Not yet today."
              />
            </div>
          </Spec>
          <Spec caption="Two weeks, small">
            <div className={s.tint} data-label="moss">
              <span className={s.tintTitle}>Meditate</span>
              <DayBoxes
                className={s.push}
                size="sm"
                days={['missed', ...Array(13).fill('done')]}
                label="13 days in a row, every day since Monday last week"
              />
            </div>
          </Spec>
          <Spec caption="Steps of a project">
            <div className={s.tint} data-label="kraft">
              <span className={s.tintTitle}>Kitchen reno</span>
              <DayBoxes
                className={s.push}
                size="sm"
                columns={9}
                days={[...Array(5).fill('done'), ...Array(4).fill('todo')]}
                label="5 of 9 steps done"
              />
            </div>
          </Spec>
          <Spec caption="4 times a month, a slot a time">
            <div className={s.tint} data-label="slate">
              <span className={s.tintTitle}>Out without my phone</span>
              <DayBoxes className={s.push} columns={4} days={['done', 'todo', 'todo', 'todo']} label="1 of 4 this month" />
            </div>
          </Spec>
        </div>
      </Group>

      <Group title="Ring" note="A daily count against its target.">
        <div className={s.grid}>
          {[
            [5, 'Five of eight'],
            [8, 'Target reached'],
            [0, 'Nothing yet'],
          ].map(([v, cap]) => (
            <Spec key={v} caption={cap}>
              <div className={s.tint} data-label="slate">
                <span className={s.tintTitle}>Water</span>
                <Ring className={s.push} value={v} max={8} label={`${v} of 8 glasses today`} />
              </div>
            </Spec>
          ))}
        </div>
      </Group>

      <Group title="TrendLine" note="A measurement over time, one plain line.">
        <div className={s.grid}>
          <Spec caption="On a tile">
            <div className={s.tint} data-label="grey">
              <div className={s.row}>
                <span className={s.tintTitle}>Weight</span>
                <span className={s.tintMeta}>−0.6 kg this month</span>
              </div>
              <TrendLine className={s.push} values={WEIGHT} label="Weight this month, from 72.0 to 71.4 kg" />
            </div>
          </Spec>
          <Spec caption="On a panel">
            <div className={s.surface} data-label="slate">
              <div className={s.surfaceTitle}>
                <span>Resting heart rate</span>
                <span>58 bpm</span>
              </div>
              <TrendLine tone="surface" height={48} values={[61, 60, 61, 59, 60, 58, 59, 58]} label="Resting heart rate from 61 to 58 bpm" />
            </div>
          </Spec>
        </div>
      </Group>

      <Group title="MonthGrid" note="Days with an entry in the solid, today ringed, days to come outlined.">
        <div className={s.grid}>
          <Spec caption="A tracker's page">
            <div className={s.surface} data-label="brick">
              <div className={s.surfaceTitle}>
                <span>October</span>
                <span>47.6 km · 7 runs</span>
              </div>
              <MonthGrid
                days={31}
                startWeekday={3}
                done={RUN_DAYS}
                today={18}
                weekdays={DAYS}
                label="October so far: ran on the 2nd, 4th, 7th, 9th, 11th, 15th and 17th"
              />
            </div>
          </Spec>
          <Spec caption="The inspector, small, today logged">
            <div className={s.surface} data-label="moss">
              <div className={s.surfaceTitle}>
                <span>October · 18 days</span>
              </div>
              <MonthGrid size="sm" days={31} startWeekday={3} done={Array.from({ length: 18 }, (_, i) => i + 1)} today={18} monthName="October" />
            </div>
          </Spec>
        </div>
      </Group>

      <Group title="HBar" note="A distribution: one split bar on a tile, or rows with their values as text.">
        <div className={s.grid}>
          <Spec caption="Stacked, on a tile">
            <div className={s.tint} data-label="mustard">
              <span className={s.tintTitle}>Reading</span>
              <span className={s.bigNum}>4h 10m</span>
              <HBar
                className={s.push}
                segments={[
                  { label: 'Fiction', value: 145 },
                  { label: 'Non-fiction', value: 68 },
                  { label: 'Articles', value: 37 },
                ]}
              />
              <span className={s.tintMeta}>Fiction 58%, then non-fiction</span>
            </div>
          </Spec>
          <Spec caption="Rows, on a tile">
            <div className={s.tint} data-label="mustard">
              <span className={s.tintTitle}>Reading by kind</span>
              <HBar
                layout="rows"
                label="Reading this week by kind"
                segments={[
                  { label: 'Fiction', value: 145, display: '2h 25m' },
                  { label: 'Non-fiction', value: 68, display: '1h 08m' },
                  { label: 'Articles', value: 37, display: '37m' },
                ]}
              />
            </div>
          </Spec>
          <Spec caption="Rows, on a panel">
            <div className={s.surface} data-label="plum">
              <div className={s.surfaceTitle}>
                <span>Mood answers, October</span>
              </div>
              <HBar
                layout="rows"
                tone="surface"
                label="Mood answers in October"
                segments={[
                  { label: 'Great', value: 3 },
                  { label: 'Good', value: 7 },
                  { label: 'Okay', value: 5 },
                  { label: 'Low', value: 2 },
                  { label: 'Awful', value: 0 },
                ]}
              />
            </div>
          </Spec>
        </div>
      </Group>

      <Group title="RouteLine" note="A route as a line in its label’s colour, no map.">
        <div className={s.grid}>
          <Spec caption="On a tile, the tint">
            <div className={s.tint} data-label="brick">
              <div className={s.row}>
                <span className={s.tintTitle}>Run</span>
                <span className={s.tintMeta}>27.5 km this week</span>
              </div>
              <RouteLine className={s.push} {...ROUTE_MD} size="md" tone="tint" label="Route of the run on Saturday, 10.2 km" />
            </div>
          </Spec>
          <Spec caption="On a page, the surface">
            <div className={s.surface} data-label="moss">
              <RouteLine {...ROUTE_LG} size="lg" tone="surface" label="Route of the ride today, 24.3 km" />
            </div>
          </Spec>
          <Spec caption="Small, a History row">
            <div className={s.surface} data-label="slate">
              <div className={s.routeRow}>
                <span className={s.surfaceTitle}>Sat 17</span>
                <span className={s.routeWhat}>
                  <span>10.2 km · 52:10 · 5:07 /km</span>
                  <RouteLine {...ROUTE_SM} size="sm" tone="surface" label="Route of the run on Saturday, 10.2 km" />
                </span>
              </div>
            </div>
          </Spec>
        </div>
      </Group>

      <Group title="ProgressBar" note="Linear progress toward a goal. With a label it is a progressbar; without, it is decorative.">
        <div className={s.grid}>
          <Spec caption="Label, on a panel">
            <div className={s.surface} data-label="brick">
              <div className={s.surfaceTitle}>
                <span>This week</span>
              </div>
              <div className={s.big}>
                <span className={s.bigNum}>14.1</span>
                <span className={s.bigUnit}>of 20 km</span>
              </div>
              <ProgressBar value={14.1} max={20} label="Run this week" valueText="14.1 of 20 km" />
            </div>
          </Spec>
          <Spec caption="Ink, the level bar">
            <div className={s.surface}>
              <div className={s.surfaceTitle}>
                <span>Level 9</span>
                <span>340 XP to 10</span>
              </div>
              <ProgressBar value={62} max={100} tone="ink" size="sm" label="Level 9" valueText="340 XP to level 10" />
            </div>
          </Spec>
          <Spec caption="On a label solid">
            <div className={s.solid} data-label="brick" data-surface="solid">
              <div className={s.big}>
                <span className={s.bigNum}>14.1</span>
                <span className={`${s.bigUnit} ${s.onSolidUnit}`}>of 20 km</span>
              </div>
              <ProgressBar value={14.1} max={20} tone="on-solid" />
              <span className={s.solidTitle}>5.9 km to go this week.</span>
            </div>
          </Spec>
          <Spec caption="Tint, on a tile (a metric's target)">
            <Tile color="brick" title="This month" value="47.6" unit="km" size="auto" note="At least 80 km">
              <ProgressBar value={47.6} max={80} tone="tint" />
            </Tile>
          </Spec>
          <Spec caption="With a mark: where the pace stands today (D-30)">
            <div className={s.solid} data-label="moss" data-surface="solid">
              <div className={s.big}>
                <span className={s.bigNum}>7</span>
                <span className={`${s.bigUnit} ${s.onSolidUnit}`}>of 24 books</span>
              </div>
              <ProgressBar value={7} max={24} mark={0.42} tone="on-solid" />
              <span className={s.solidTitle}>17 books to go, 3 books behind the pace for 31 Dec.</span>
            </div>
          </Spec>
          <Spec caption="With a partial: what is read of the books in progress (P10.4)">
            <div className={s.solid} data-label="kraft" data-surface="solid">
              <div className={s.big}>
                <span className={s.bigNum}>0</span>
                <span className={`${s.bigUnit} ${s.onSolidUnit}`}>of 24 books</span>
              </div>
              <ProgressBar value={0} max={24} partial={0.35} mark={0.01} tone="on-solid" />
              <span className={s.solidTitle}>24 books to go, on pace for 31 Dec. 1 in progress, 35% read.</span>
            </div>
          </Spec>
          <Spec caption="A partial after the fill, on a panel">
            <div className={s.surface} data-label="slate">
              <div className={s.surfaceTitle}>
                <span>So far</span>
              </div>
              <ProgressBar value={7} max={24} partial={1.4} />
            </div>
          </Spec>
          <Spec caption="A mark inside the fill, on a panel: ahead of the pace">
            <div className={s.surface} data-label="slate">
              <div className={s.surfaceTitle}>
                <span>So far</span>
              </div>
              <ProgressBar value={19} max={24} mark={0.7} />
            </div>
          </Spec>
        </div>
        <div className={s.grid7}>
          {LABELS.map((l, i) => (
            <div key={l} className={s.surface} data-label={l}>
              <span className={s.surfaceTitle}>{l}</span>
              <ProgressBar value={30 + i * 10} max={100} />
            </div>
          ))}
        </div>
        <div className={s.grid7}>
          {LABELS.map((l, i) => (
            <div key={l} className={s.tint} data-label={l}>
              <span className={s.tintTitle}>{l}</span>
              <ProgressBar className={s.push} value={30 + i * 10} max={100} tone="tint" />
            </div>
          ))}
        </div>
      </Group>

      <Group
        title="Metric tiles"
        note="A tracker's metrics on its page: the name, the figure, the period and the target, read only. Two across on a phone, a grid on desktop. An at-most target draws no bar. A figure still loading is a block over its period and target."
      >
        <div className={s.grid}>
          <Spec caption="Two metrics">
            <Board label="Metrics">
              <Tile as="li" color="slate" title="This week’s distance" value="42.3" unit="km" size="auto" note="At least 60 km">
                <ProgressBar value={42.3} max={60} tone="tint" />
              </Tile>
              <Tile as="li" color="slate" title="Pace" value="2:31" unit="/km" size="auto" note="This month · at most 2:30 /km" />
            </Board>
          </Spec>
          <Spec caption="Loading">
            <Loading label="Loading the figures">
              <Board label="Metrics">
                <Tile
                  as="li"
                  color="slate"
                  title="Speed"
                  value={<Skeleton width={88} height={28} className={s.pendingFigure} />}
                  size="auto"
                  note="All time · at least 25 km/h"
                />
              </Board>
            </Loading>
          </Spec>
        </div>
      </Group>
    </>
  )
}
