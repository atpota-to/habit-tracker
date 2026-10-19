// Tiles (the board), the week ledger and tracker rows: D5, DD3, DD1, D4.
import { useState } from 'react'
import Tile, { TileQuote, TileSession } from '../../Tile.jsx'
import Ledger from '../../Ledger.jsx'
import TrackerRow from '../../TrackerRow.jsx'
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

function PhoneBoard() {
  const [water, setWater] = useState(5)
  return (
    <ul role="list" className={s.phoneBoard} aria-label="Board, this week">
      <Tile
        as="li"
        label="brick"
        title="Run"
        span={2}
        layout="row"
        valueSize="lg"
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
        label="slate"
        title="Water"
        action={{ label: 'Add a glass of water', icon: <Icon.plus />, onClick: () => setWater((w) => Math.min(8, w + 1)) }}
      >
        <Ring value={water} max={8} size={80} label={`${water} of 8 glasses today`} />
      </Tile>
      <Tile as="li" label="moss" title="Meditate" value="13" unit="days">
        <DayBoxes size="sm" days={['missed', ...Array(13).fill('done')]} label="13 days running" />
      </Tile>
      <Tile as="li" label="plum" title="Mood" span={2} size="auto" meta="Average 3.3 · not rated today">
        <MiniLine values={MOOD} baseline={3.3} pending labels={DAYS} height={56} label="Mood this week: 3, 4, 2, 3, 4, 4. Not rated today." />
      </Tile>
      <Tile as="li" label="mustard" title="Reading" value="4h 10m" valueSize="sm" caption="Fiction 58%, then non-fiction">
        <HBar
          segments={[
            { label: 'Fiction', value: 145 },
            { label: 'Non-fiction', value: 68 },
            { label: 'Articles', value: 37 },
          ]}
          label="Reading, 4 hours 10 minutes this week: fiction 2 hours 25, non-fiction 1 hour 8, articles 37 minutes"
        />
      </Tile>
      <Tile as="li" label="kraft" title="Kitchen reno" value="5 of 9" valueSize="sm" caption="Next: splashback">
        <DayBoxes size="sm" columns={9} days={[...Array(5).fill('done'), ...Array(4).fill('todo')]} label="5 of 9 steps done" />
      </Tile>
    </ul>
  )
}

function DeskBoard() {
  const [selected, setSelected] = useState('run')
  const pick = (id) => (e) => {
    e.preventDefault()
    setSelected(id)
  }
  return (
    <div className={s.deskBoard}>
      <section aria-labelledby="g-ev">
        <h4 id="g-ev" className={s.boardHead}>
          Evening check-in <span className={s.boardMeta}>20:30 · 6 to go</span>
        </h4>
        <ul role="list" className={s.deskGrid}>
          <Tile
            as="li"
            label="brick"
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
            label="slate"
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
            label="moss"
            size="lg"
            title="Stretch"
            value="5"
            unit="days running"
            href="#stretch"
            onSelect={pick('stretch')}
            selected={selected === 'stretch'}
          >
            <DayBoxes days={['missed', 'done', 'done', 'done', 'done', 'done', 'pending']} label="Done Tuesday to Saturday. Not yet today." />
          </Tile>
          <Tile
            as="li"
            label="plum"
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
          <Tile as="li" label="kraft" size="lg" title="Strength" meta="2 of 3 this week" href="#strength" onSelect={pick('strength')} selected={selected === 'strength'}>
            <TileSession when="Thursday" rows={['Squat 5×5 · 80 kg', 'Bench 5×5 · 55 kg']} />
          </Tile>
          <Tile as="li" label="mustard" size="lg" title="Garden log" href="#garden" onSelect={pick('garden')} selected={selected === 'garden'}>
            <TileQuote text="Garlic in, bed three. Mulched with the last of the straw." when="Thursday" />
          </Tile>
        </ul>
      </section>
      <section aria-labelledby="g-mo">
        <h4 id="g-mo" className={s.boardHead}>
          Morning check-in <span className={s.boardMeta}>Done at 07:12</span>
        </h4>
        <ul role="list" className={s.deskGrid}>
          <Tile as="li" label="moss" title="Meditate" value="13" unit="days running" href="#meditate" onSelect={pick('meditate')} selected={selected === 'meditate'}>
            <DayBoxes days={Array(7).fill('done')} label="Done every day this week" />
          </Tile>
          <Tile as="li" label="grey" title="Weight" meta="−0.6 kg this month" value="71.4" unit="kg" href="#weight" onSelect={pick('weight')} selected={selected === 'weight'}>
            <TrendLine values={WEIGHT_MONTH} label="Weight this month, from 72.0 to 71.4 kg" />
          </Tile>
        </ul>
      </section>
    </div>
  )
}

const LEDGER = [
  {
    id: 'evening',
    title: 'Evening check-in',
    rows: [
      { id: 'water', name: 'Water', label: 'slate', cells: ['8', '7', '8', '6', '8', '8', { kind: 'partial', text: '5' }], summary: '4 days at 8' },
      {
        id: 'stretch',
        name: 'Stretch',
        label: 'moss',
        cells: [null, { kind: 'done' }, { kind: 'done' }, { kind: 'done' }, { kind: 'done' }, { kind: 'done' }, { kind: 'pending' }],
        summary: '5-day streak',
      },
      { id: 'mood', name: 'Mood', label: 'plum', offProfile: true, cells: ['3', '4', '2', '3', '4', '4', { kind: 'pending' }], summary: 'Average 3.3' },
      { id: 'run', name: 'Run', label: 'brick', href: '#run', cells: [null, null, null, '8.0', null, '6.1', { kind: 'pending' }], summary: '14.1 of 20 km' },
      {
        id: 'strength',
        name: 'Strength',
        label: 'kraft',
        cells: [{ kind: 'done' }, null, null, { kind: 'done' }, null, null, { kind: 'pending' }],
        summary: '2 of 3',
      },
      {
        id: 'garden',
        name: 'Garden log',
        label: 'mustard',
        cells: [null, { kind: 'note' }, null, { kind: 'note' }, null, null, { kind: 'pending' }],
        summary: '2 notes',
      },
    ],
  },
  {
    id: 'morning',
    title: 'Morning check-in',
    rows: [
      { id: 'meditate', name: 'Meditate', label: 'moss', cells: Array(7).fill({ kind: 'done' }), summary: '13-day streak' },
      { id: 'weight', name: 'Weight', label: 'grey', cells: ['71.8', '71.9', '71.7', '71.6', '71.6', '71.5', '71.4'], summary: '−0.4 kg' },
    ],
  },
  {
    id: 'none',
    title: 'Not in a check-in',
    rows: [{ id: 'reading', name: 'Reading', label: 'mustard', cells: ['40m', null, '55m', '30m', null, '1h 20m', '1h 06m'], summary: '4h 31m' }],
  },
]

function LedgerCard() {
  return (
    <section className={s.card} aria-labelledby="wk">
      <div className={s.cardHead}>
        <h4 id="wk" className={s.cardTitle}>
          This week
        </h4>
        <a className={s.cardLink} href="#trackers" onClick={noop}>
          All trackers
        </a>
      </div>
      <Ledger
        caption="Every tracker, Monday to today, grouped by check-in"
        days={WEEK}
        groups={LEDGER}
        footnote="Mood is off your profile. The rest is public. Dashed days are still to come tonight."
        footnoteIcon="off-profile"
      />
    </section>
  )
}

function PhoneList() {
  const [stretch, setStretch] = useState(false)
  const [water, setWater] = useState(5)
  const [clock, setClock] = useState(false)
  return (
    <div className={s.list}>
      <section aria-labelledby="l-ev">
        <div className={s.listHead}>
          <h4 id="l-ev" className={s.listTitle}>
            Evening check-in
          </h4>
          <span className={s.listMeta}>20:30 · 6 to go</span>
        </div>
        <ul role="list">
          <TrackerRow
            label="slate"
            icon={<Icon.water />}
            name="Water"
            subtitle={`${water} of 8 glasses`}
            action={{ label: 'Add a glass of water', icon: <Icon.plus />, onClick: () => setWater((w) => w + 1) }}
          />
          <TrackerRow
            label="moss"
            icon={<Icon.stretch />}
            name="Stretch"
            subtitle={stretch ? '6-day streak' : '5-day streak'}
            action={{ kind: 'toggle', label: 'Mark Stretch done', icon: <Icon.check />, pressed: stretch, onClick: () => setStretch((v) => !v) }}
          />
          <TrackerRow label="plum" icon={<Icon.mood />} name="Mood" subtitle="Not rated yet · off your profile" action={{ text: 'Rate', label: 'Rate Mood' }} />
          <TrackerRow
            label="brick"
            icon={<Icon.run />}
            name="Run"
            subtitle="14.1 of 20 km this week"
            href="#run"
            onOpen={noop}
            action={{ text: 'Log', label: 'Log a run', href: '#log-run' }}
          />
          <TrackerRow label="kraft" icon={<Icon.strength />} name="Strength" subtitle="2 of 3 sessions this week" action={{ text: 'Log', label: 'Log Strength' }} />
          <TrackerRow label="mustard" icon={<Icon.garden />} name="Garden log" subtitle="Last note Thursday" action={{ text: 'Note', label: 'Add a note to Garden log' }} />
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
            label="mustard"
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
          <TrackerRow label="moss" icon={<Icon.stretch />} name="Stretch, done" subtitle="Done · 07:12" action={{ kind: 'toggle', label: 'Mark Stretch done', icon: <Icon.check />, pressed: true }} />
          <TrackerRow label="grey" icon={<Icon.weight />} name="Weight" subtitle="71.4 kg · 07:05" />
        </ul>
      </section>
    </div>
  )
}

export function Section() {
  return (
    <>
      <Group title="Tile, phone board" note="D5. Two columns; wide tiles span both. The water tile's plus is its one action.">
        <PhoneBoard />
      </Group>
      <Group title="Tile, desktop board" note="DD3. Tiles open the inspector; the selected one has an ink ring and aria-current. Pick another to move it.">
        <DeskBoard />
      </Group>
      <Group title="Ledger" note="DD1. A real table; on a phone it scrolls sideways inside its card.">
        <div className={s.canvas}>
          <LedgerCard />
        </div>
      </Group>
      <Group title="TrackerRow" note="D4. One-tap actions: add, a toggle, a word, a link to the log sheet, a clock.">
        <PhoneList />
      </Group>
    </>
  )
}
