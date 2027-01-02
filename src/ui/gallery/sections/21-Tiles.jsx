// Tiles (the board), the week ledger and tracker rows: D5, DD3, DD1, D4.
import { useState } from 'react'
import Tile, { TileQuote, TileSession } from '../../Tile.jsx'
import Board from '../../Board.jsx'
import Card from '../../Card.jsx'
import Disclosure from '../../Disclosure.jsx'
import Emoji from '../../Emoji.jsx'
import Ledger from '../../Ledger.jsx'
import Menu from '../../Menu.jsx'
import TrackerRow from '../../TrackerRow.jsx'
import Select from '../../Select.jsx'
import Inspector from '../../Inspector.jsx'
import Button from '../../Button.jsx'
import Pick from '../../Pick.jsx'
import ProgressBar from '../../ProgressBar.jsx'
import MonthGrid from '../../charts/MonthGrid.jsx'
import { Icons } from '../../icons.jsx'
import MiniBars from '../../charts/MiniBars.jsx'
import MiniLine from '../../charts/MiniLine.jsx'
import DayBoxes from '../../charts/DayBoxes.jsx'
import Ring from '../../charts/Ring.jsx'
import TrendLine from '../../charts/TrendLine.jsx'
import HBar from '../../charts/HBar.jsx'
import { DAYS, Icon, MOOD, RUN, WEEK, WEIGHT_MONTH } from '../alexWeek.jsx'
import s from './21-Tiles.module.css'

export const title = 'Tiles, ledger and rows'

const noop = (e) => e?.preventDefault?.()

function Group({ title, note, children }) {
  return (
    <div className={s.group}>
      <h3 className={s.groupTitle}>{title}</h3>
      {note && <p className={s.note}>{note}</p>}
      {children}
    </div>
  )
}

const RANGES = [
  { value: 'week', label: 'This week' },
  { value: 'month', label: 'This month' },
  { value: 'year', label: 'This year' },
]

function PhoneBoard() {
  const [water, setWater] = useState(5)
  const [range, setRange] = useState('week')
  return (
    <div className={s.phoneBoard}>
      <div className={s.boardTools}>
        <Select look="bare" label="Show" value={range} onChange={setRange} options={RANGES} />
      </div>
    <Board label="Board, this week">
      <Tile
        as="li"
        color="brick"
        mark={<Emoji size={14}>🏃</Emoji>} title="Run"
        span={2}
        layout="row"
        valueSize="xl"
        value="14.1"
        unit="/ 20 km"
        note="5.9 to go tonight"
        href="#run"
        onSelect={noop}
        linkLabel="Run, 14.1 of 20 km this week, 5.9 to go. Open Run"
      >
        <MiniBars values={RUN} pending={5.9} labels={DAYS} height={72} label="Thursday 8.0 km, Saturday 6.1 km, 5.9 km to go tonight" />
      </Tile>
      <Tile
        as="li"
        color="slate"
        mark={<Emoji size={14}>💧</Emoji>} title="Water"
        action={{ label: 'Add a glass of water', icon: <Icon.plus />, onClick: () => setWater((w) => Math.min(8, w + 1)) }}
      >
        <Ring value={water} max={8} size={80} label={`${water} of 8 glasses today`} />
      </Tile>
      <Tile as="li" color="moss" mark={<Emoji size={14}>🧘</Emoji>} title="Meditate" value="13" valueSize="lg" unit="days">
        <DayBoxes size="sm" days={['missed', ...Array(13).fill('done')]} label="13 days in a row" />
      </Tile>
      <Tile as="li" color="kraft" mark={<Emoji size={14}>📱</Emoji>} title="Leave home without phone" value="0" valueSize="lg" unit="day streak">
        <DayBoxes size="sm" days={['missed', 'missed', 'missed', 'missed', 'pending', 'future', 'future']} />
      </Tile>
      <Tile as="li" color="mustard" mark={<Emoji size={14}>🚶</Emoji>} title="Walk" value="0" valueSize="lg" unit="day streak">
        <DayBoxes size="sm" days={['missed', 'missed', 'missed', 'missed', 'pending', 'future', 'future']} />
      </Tile>
      <Tile as="li" color="plum" mark={<Emoji size={14}>🙂</Emoji>} title="Mood" span={2} size="auto" meta="Average 3.3 · not rated today">
        <MiniLine values={MOOD} baseline={3.3} pending labels={DAYS} height={56} label="Mood this week: 3, 4, 2, 3, 4, 4. Not rated today." />
      </Tile>
      <Tile as="li" color="mustard" mark={<Emoji size={14}>📖</Emoji>} title="Reading" value="4h 10m" valueSize="sm" caption="Fiction 58%, then non-fiction">
        <HBar
          segments={[
            { label: 'Fiction', value: 145 },
            { label: 'Non-fiction', value: 68 },
            { label: 'Articles', value: 37 },
          ]}
          label="Reading, 4 hours 10 minutes this week: fiction 2 hours 25, non-fiction 1 hour 8, articles 37 minutes"
        />
      </Tile>
      <Tile as="li" color="kraft" mark={<Emoji size={14}>🔨</Emoji>} title="Kitchen reno" value="5 of 9" valueSize="sm" caption="Next: splashback">
        <DayBoxes size="sm" columns={9} days={[...Array(5).fill('done'), ...Array(4).fill('todo')]} />
      </Tile>
    </Board>
    </div>
  )
}

function DeskBoard() {
  const [selected, setSelected] = useState('run')
  const pick = (id) => (e) => {
    e.preventDefault()
    setSelected(id)
  }
  const [group, setGroup] = useState('checkin')
  const [range, setRange] = useState('week')
  const [open, setOpen] = useState(true)
  return (
    <div className={s.deskRoom}>
    <div className={s.deskBoard}>
      <div className={s.deskTools}>
        <Select look="outline" label="Group by" lead="Group by" value={group} onChange={setGroup} options={[
          { value: 'checkin', label: 'Check-in' },
          { value: 'colour', label: 'Colour' },
          { value: 'none', label: 'Nothing' },
        ]} />
        <Select look="outline" label="Show" lead="Show" value={range} onChange={setRange} options={RANGES} />
      </div>
      <section aria-labelledby="g-ev">
        <h4 id="g-ev" className={s.boardHead}>
          Evening check-in <span className={s.boardMeta}>20:30 · 6 to go</span>
        </h4>
        <Board labelledBy="g-ev">
          <Tile
            as="li"
            color="brick"
            size="lg"
            title="Run"
            value="14.1"
            unit="of 20 km"
            href="#run"
            onSelect={pick('run')}
            selected={selected === 'run'}
            linkLabel="Run, 14.1 of 20 km this week. Open in the panel"
          >
            <MiniBars values={RUN} pending={5.9} height={52} label="Thursday 8.0 km, Saturday 6.1 km, 5.9 km to go tonight" />
          </Tile>
          <Tile
            as="li"
            color="slate"
            size="lg"
            title="Water"
            href="#water"
            onSelect={pick('water')}
            selected={selected === 'water'}
            linkLabel="Water, 5 of 8 glasses today. Open in the panel"
            action={{ label: 'Add a glass of water', icon: <Icon.plus /> }}
          >
            <Ring value={5} max={8} label="5 of 8 glasses today" />
          </Tile>
          <Tile
            as="li"
            color="moss"
            size="lg"
            title="Stretch"
            value="5"
            unit="day streak"
            href="#stretch"
            onSelect={pick('stretch')}
            selected={selected === 'stretch'}
          >
            <DayBoxes days={['missed', 'done', 'done', 'done', 'done', 'done', 'pending']} label="Done Tuesday to Saturday. Not yet today." />
          </Tile>
          <Tile
            as="li"
            color="plum"
            size="lg"
            title="Mood"
            offProfile
            meta="Average 3.3"
            href="#mood"
            onSelect={pick('mood')}
            selected={selected === 'mood'}
          >
            <MiniLine values={MOOD} pending height={70} label="3, 4, 2, 3, 4, 4. Not yet today." />
          </Tile>
          <Tile as="li" color="kraft" size="lg" title="Strength" meta="2 of 3 this week" href="#strength" onSelect={pick('strength')} selected={selected === 'strength'}>
            <TileSession when="Thursday" rows={['Squat 5×5 · 80 kg', 'Bench 5×5 · 55 kg']} />
          </Tile>
          <Tile as="li" color="mustard" size="lg" title="Garden log" href="#garden" onSelect={pick('garden')} selected={selected === 'garden'}>
            <TileQuote text="Garlic in, bed three. Mulched with the last of the straw." when="Thursday" />
          </Tile>
        </Board>
      </section>
      <section aria-labelledby="g-mo">
        <h4 id="g-mo" className={s.boardHead}>
          Morning check-in <span className={s.boardMeta}>Done at 07:12</span>
        </h4>
        <Board labelledBy="g-mo">
          <Tile as="li" color="moss" title="Meditate" value="13" unit="day streak" href="#meditate" onSelect={pick('meditate')} selected={selected === 'meditate'}>
            <DayBoxes days={Array(7).fill('done')} label="Done every day this week" />
          </Tile>
          <Tile as="li" color="grey" title="Weight" meta="−0.6 kg this month" value="71.4" unit="kg" href="#weight" onSelect={pick('weight')} selected={selected === 'weight'}>
            <TrendLine values={WEIGHT_MONTH} label="Weight this month, from 72.0 to 71.4 kg" />
          </Tile>
        </Board>
      </section>
    </div>
      {open && selected === 'run' ? (
        <Inspector
          headingLevel={4}
          sticky={false}
          className={s.inspector}
          title="Run"
          actions={
            <Button variant="secondary" size="sm">
              Edit
            </Button>
          }
          onClose={() => setOpen(false)}
          foot={
            <>
              <Pick color="brick">5 km</Pick>
              <Button variant="label" color="brick" size="md" full>
                Log a run
              </Button>
            </>
          }
        >
          <div className={s.inspectorBody} data-label="brick">
            <span className={s.inspectorLabel}>This week</span>
            <span className={s.inspectorFigure}>
              14.1 <span className={s.inspectorUnit}>of 20 km</span>
            </span>
            <ProgressBar value={14.1} max={20} />
            <span className={s.inspectorNote}>5.9 km to go this week.</span>
            <span className={s.inspectorLabel}>October · 47.6 km</span>
            <MonthGrid
              size="sm"
              days={31}
              startWeekday={3}
              done={[2, 4, 7, 9, 11, 15, 17]}
              today={18}
              weekdays={DAYS}
              label="October so far: runs on the 2nd, 4th, 7th, 9th, 11th, 15th and 17th"
            />
          </div>
        </Inspector>
      ) : null}
    </div>
  )
}

const LEDGER = [
  {
    id: 'evening',
    title: 'Evening check-in',
    rows: [
      { id: 'water', name: 'Water', color: 'slate', cells: ['8', '7', '8', '6', '8', '8', { kind: 'partial', text: '5' }], summary: '4 days at 8' },
      {
        id: 'stretch',
        name: 'Stretch',
        color: 'moss',
        cells: [null, { kind: 'done' }, { kind: 'done' }, { kind: 'done' }, { kind: 'done' }, { kind: 'done' }, { kind: 'pending' }],
        summary: '5-day streak',
      },
      { id: 'mood', name: 'Mood', color: 'plum', offProfile: true, cells: ['3', '4', '2', '3', '4', '4', { kind: 'pending' }], summary: 'Average 3.3' },
      { id: 'run', name: 'Run', color: 'brick', href: '#run', cells: [null, null, null, '8.0', null, '6.1', { kind: 'pending' }], summary: '14.1 of 20 km' },
      {
        id: 'strength',
        name: 'Strength',
        color: 'kraft',
        cells: [{ kind: 'done' }, null, null, { kind: 'done' }, null, null, { kind: 'pending' }],
        summary: '2 of 3',
      },
      {
        id: 'garden',
        name: 'Garden log',
        color: 'mustard',
        cells: [null, { kind: 'note' }, null, { kind: 'note' }, null, null, { kind: 'pending' }],
        summary: '2 notes',
      },
    ],
  },
  {
    id: 'morning',
    title: 'Morning check-in',
    rows: [
      { id: 'meditate', name: 'Meditate', color: 'moss', cells: Array(7).fill({ kind: 'done' }), summary: '13-day streak' },
      { id: 'weight', name: 'Weight', color: 'grey', cells: ['71.8', '71.9', '71.7', '71.6', '71.6', '71.5', '71.4'], summary: '−0.4 kg' },
    ],
  },
  {
    id: 'none',
    title: 'Not in a check-in',
    rows: [{ id: 'reading', name: 'Reading', color: 'mustard', cells: ['40m', null, '55m', '30m', null, '1h 20m', '1h 06m'], summary: '4h 31m' }],
  },
]

function LedgerCard() {
  return (
    <Card title="This week" headingLevel={3} pad="lg" action={{ label: 'All trackers', href: '#trackers', onClick: noop }}>
      <Ledger
        caption="Every tracker, Monday to today, grouped by check-in"
        days={WEEK}
        groups={LEDGER}
        footnote="Mood is off your profile. The rest is public. Dashed days are still to come tonight."
        footnoteKind="off-profile"
      />
    </Card>
  )
}

function PhoneList() {
  const [stretch, setStretch] = useState(false)
  const [water, setWater] = useState(5)
  const [clock, setClock] = useState(false)
  const [grouping, setGrouping] = useState('checkin')
  return (
    <div className={s.list}>
      <div className={s.listTools}>
        <span className={s.listMeta}>10 trackers</span>
        <Select
          look="bare"
          size="sm"
          label="Group trackers"
          value={grouping}
          onChange={setGrouping}
          options={[
            { value: 'checkin', label: 'Grouped by check-in' },
            { value: 'colour', label: 'Grouped by colour' },
            { value: 'none', label: 'Not grouped' },
          ]}
        />
      </div>
      <Disclosure headingLevel={4} icon={<Icons.check size={18} strokeWidth={2.8} />} title="Morning check-in" meta="Done 07:12 · 2">
        <ul role="list">
          <TrackerRow color="moss" icon={<Icon.meditate />} name="Meditate" subtitle="13-day streak" action={{ kind: 'toggle', label: 'Meditate done today', icon: <Icon.check />, pressed: true }} />
          <TrackerRow color="grey" icon={<Icon.weight />} name="Weight" subtitle="71.4 kg · 07:05" action={{ text: 'Log', label: 'Log Weight' }} />
        </ul>
      </Disclosure>
      <section aria-labelledby="l-ev">
        <div className={s.listHead}>
          <h4 id="l-ev" className={s.listTitle}>
            Evening check-in
          </h4>
          <span className={s.listMeta}>20:30 · 6 to go</span>
        </div>
        <ul role="list">
          <TrackerRow
            color="slate"
            icon={<Icon.water />}
            name="Water"
            subtitle={`${water} of 8 glasses`}
            action={{ label: 'Add a glass of water', icon: <Icon.plus />, onClick: () => setWater((w) => w + 1) }}
          />
          <TrackerRow
            color="moss"
            icon={<Icon.stretch />}
            name="Stretch"
            subtitle={stretch ? '6-day streak' : '5-day streak'}
            action={{ kind: 'toggle', label: 'Stretch done today', icon: <Icon.check />, pressed: stretch, onClick: () => setStretch((v) => !v) }}
          />
          <TrackerRow color="plum" icon={<Icon.mood />} name="Mood" subtitle="Not rated yet · off your profile" action={{ text: 'Rate', label: 'Rate Mood' }} />
          <TrackerRow
            color="brick"
            icon={<Icon.run />}
            name="Run"
            subtitle="14.1 of 20 km this week"
            href="#run"
            onOpen={noop}
            action={{ text: 'Log', label: 'Log a run', href: '#log-run' }}
          />
          <TrackerRow color="kraft" icon={<Icon.strength />} name="Strength" subtitle="2 of 3 sessions this week" action={{ text: 'Log', label: 'Log Strength' }} />
          <TrackerRow color="mustard" icon={<Icon.garden />} name="Garden log" subtitle="Last note Thursday" action={{ text: 'Note', label: 'Add a note to Garden log' }} />
        </ul>
      </section>
      <section aria-labelledby="l-no">
        <div className={s.listHead}>
          <h4 id="l-no" className={s.listTitle}>
            Not in a check-in
          </h4>
        </div>
        <ul role="list">
          <TrackerRow
            color="mustard"
            icon={<Icon.reading />}
            name="Reading"
            subtitle={clock ? 'Running · 0:42' : '1h 06m today'}
            action={{
              wide: true,
              kind: clock ? 'solid' : 'tint',
              icon: clock ? <Icon.stop /> : <Icon.play />,
              text: clock ? 'Stop' : 'Start',
              label: clock ? 'Stop the Reading clock' : 'Start the Reading clock',
              onClick: () => setClock((v) => !v),
            }}
          />
          <TrackerRow color="moss" icon={<Icon.stretch />} name="Stretch, done" subtitle="Done · 07:12" action={{ kind: 'toggle', label: 'Stretch done today', icon: <Icon.check />, pressed: true }} />
          <TrackerRow color="grey" icon={<Icon.weight />} name="Weight" subtitle="71.4 kg · 07:05" />
        </ul>
      </section>
    </div>
  )
}

// D-26 B: a tracker's metrics as read-only lines under its row (P8.2). No
// artboard: built from the row's own type, spec §5 TrackerRow.
function MetricRows() {
  return (
    <div className={s.list}>
      <ul role="list">
        <TrackerRow
          color="brick"
          icon={<Icon.run />}
          name="Run"
          subtitle="14.1 of 20 km this week"
          href="#run"
          onOpen={noop}
          action={{ text: 'Log', label: 'Log a run', href: '#log-run' }}
          details={{
            lines: [
              { key: 'month', label: 'This month', text: '47.6 km' },
              { key: 'longest', label: 'Longest day', text: '12.1 km', target: 'at least 10 km' },
            ],
          }}
        />
        <TrackerRow
          color="slate"
          icon={<Icon.form />}
          name="Ride"
          subtitle="2 sessions this week"
          href="#ride"
          onOpen={noop}
          action={{ text: 'Log', label: 'Log Ride' }}
          details={{
            lines: [
              { key: 'week', label: 'This week’s distance', text: '41.3 km', target: 'at least 60 km' },
              { key: 'longest', label: 'Longest ride', text: '52.4 km' },
              { key: 'speed', label: 'Speed', text: '24.6 km/h', target: 'at least 25 km/h' },
            ],
            more: 'and 2 more',
          }}
        />
        <TrackerRow color="grey" icon={<Icon.weight />} name="Weight" subtitle="71.4 kg today" action={{ text: 'Log', label: 'Log Weight' }} />
      </ul>
    </div>
  )
}

// Someone else's tracker (Discover, a profile's Trackers): its emoji on a
// chip with the More menu level with it, its name as the tile's heading,
// whose it is and "Track this too" at the foot. The action ready, held
// (aria-disabled: a press still says why) and busy (aria-busy and the
// spinner: presses are ignored). The last has no emoji: its menu sits on
// the title's row instead.
function ActionStates() {
  const plus = <Icons.plus size={14} strokeWidth={2.8} />
  const more = (name) => <Menu label={`More: report ${name}`} items={[{ label: 'Report this tracker', icon: <Icons.flag size={18} />, onSelect: noop }]} />
  return (
    <div className={s.phoneBoard}>
      <Board label="Someone else’s trackers">
        <Tile
          as="li"
          color="brick"
          icon={<Emoji size={22}>🏃</Emoji>}
          control={more('Run')}
          title="Run"
          titleSize="lg"
          size="auto"
          note="An amount"
          byline="@jonasberg.bsky.social"
          action={{ label: 'Track this too: Run', icon: plus, text: 'Track this too', onClick: noop }}
        />
        <Tile
          as="li"
          color="slate"
          icon={<Emoji size={22}>💧</Emoji>}
          control={more('Water')}
          title="Water"
          titleSize="lg"
          value="6"
          unit="glasses"
          valueSize="sm"
          size="auto"
          note="today"
          action={{ label: 'Track this too: Water (your trackers couldn’t be loaded)', icon: plus, text: 'Track this too', onClick: noop, disabled: true }}
        />
        <Tile
          as="li"
          color="moss"
          icon={<Emoji size={22}>🤸</Emoji>}
          control={more('Stretch')}
          title="Stretch every morning before work"
          titleSize="lg"
          size="auto"
          note="Yes or no"
          byline="@sam.bsky.social"
          action={{ label: 'Track this too: Stretch (your trackers are still loading)', icon: plus, text: 'Track this too', onClick: noop, busy: true }}
        />
        <Tile
          as="li"
          color="plum"
          control={more('Mood')}
          title="Mood"
          titleSize="lg"
          size="auto"
          note="A rating"
          byline="@mira.bsky.social"
          action={{ label: 'Track this too: Mood', icon: plus, text: 'Track this too', onClick: noop }}
        />
      </Board>
    </div>
  )
}

// The corner's disc (D-58): a tile of a board being edited, its whole face one
// button, and the picture chosen in the sheet it opens.
function BadgeStates() {
  return (
    <div className={s.phoneBoard}>
      <Board label="Tiles with a badge">
        <Tile as="li" color="mustard" title="Books" value="3" unit="of 24 books" note="21 books to go" onSelect={noop} linkLabel="Books. Change how it’s displayed" badge={<Icons.pencil size={14} />}>
          <ProgressBar value={3} max={24} tone="tint" />
        </Tile>
        <Tile as="li" color="mustard" title="Progress" meta="Default" value="3" unit="of 24 books" note="21 books to go" badge={<Icons.check size={14} strokeWidth={3.2} />}>
          <ProgressBar value={3} max={24} tone="tint" />
        </Tile>
      </Board>
    </div>
  )
}

export function Section() {
  return (
    <>
      <Group title="Tiles with a badge" note="D-58. The disc is over the edge, so nothing in the tile moves when it comes; it is hidden from a screen reader, and the tile's name says what a press does.">
        <BadgeStates />
      </Group>
      <Group title="Tile on a Board, phone" note="D5. Two columns; wide tiles span both. Each name leads with its tracker’s emoji (`mark`, D-37). The water tile's plus is its one action. Under 1000px tiles take D5's 26px radius and 150px height.">
        <PhoneBoard />
      </Group>
      <Group title="Someone else’s tracker, and its action held and busy" note="Discover and D15. The emoji on a surface chip, the More menu level with it and its dots on the content's edge; the name at the section size, two lines at most; whose it is and the action at the foot, level across a row. Without an emoji the menu sits on the title's row. A worded action wraps rather than overflow. Held (disabled): aria-disabled, still focusable, the words dim, a press still reaches the screen so it can say why. Busy: aria-busy and Button's spinner; presses are ignored.">
        <ActionStates />
      </Group>
      <Group title="Tile on a Board, desktop" note="DD3. Tiles open the Inspector; the selected one has an ink ring and aria-current. The header's controls are outline Selects. The Inspector shows Run, with its primary at the foot.">
        <DeskBoard />
      </Group>
      <Group title="Ledger, in a Card" note="DD1. A real table; on a phone it scrolls sideways inside its card. The card is the Card primitive; the footnote is a PrivacyNote.">
        <div className={s.canvas}>
          <LedgerCard />
        </div>
      </Group>
      <Group title="TrackerRow, Disclosure, Select" note="D4. One-tap actions: add, a toggle, a word, a link to the log sheet, a clock. A finished check-in folds into a Disclosure; the grouping is a bare Select.">
        <PhoneList />
      </Group>
      <Group title="TrackerRow with its metrics" note="D-26 B. A tracker's metrics as read-only lines under its row: the label, the figure and a target, at most three, then how many more. No focus stop of their own; the row keeps its link and its one action. A row without metrics is the one-line row.">
        <MetricRows />
      </Group>
    </>
  )
}
