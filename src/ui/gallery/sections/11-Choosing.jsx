// Choosing: Segmented (nav, filter, radio), ChoiceCard, Checkbox, Swatches,
// ChipToggle and StarRating, with the artboards' own options (D0a, D4, D7 to
// D11, D14; Books and Films' stars, D-31), and any colour: the swatches'
// last circle and the ColorField it opens onto (D-37).
import { useId, useState } from 'react'
import Segmented from '../../Segmented.jsx'
import Stepper from '../../Stepper.jsx'
import ChoiceCard, { ChoiceGroup } from '../../ChoiceCard.jsx'
import Checkbox, { CheckboxList } from '../../Checkbox.jsx'
import Swatches from '../../Swatches.jsx'
import ColorField from '../../ColorField.jsx'
import Emoji from '../../Emoji.jsx'
import { LABEL_IDS, labelAttr } from '../../labels.js'
import { hexToHsv, hsvToHex, isCustomColor } from '../../../utils/customColor.js'
import { ChipToggleGroup } from '../../ChipToggle.jsx'
import Select from '../../Select.jsx'
import ChipRadioGroup from '../../ChipRadio.jsx'
import DayPicker from '../../DayPicker.jsx'
import StarRating, { starText } from '../../StarRating.jsx'
import { FieldLabel } from '../../Field.jsx'
import { Demo, Demos, Note, Row, Stack } from '../controls-demo.jsx'
import { I } from '../controls-icons.jsx'
import s from './11-Choosing.module.css'

export const title = 'Choosing'

function ViewNav({ stretch = true }) {
  const [view, setView] = useState('list')
  return (
    <Segmented
      kind="nav"
      label="View"
      value={view}
      stretch={stretch}
      onChange={setView}
      items={[
        { value: 'list', label: 'List' },
        { value: 'board', label: 'Board' },
      ]}
    />
  )
}

function LinkNav() {
  return (
    <Segmented
      kind="nav"
      label="Profile view"
      value="trackers"
      items={[
        { value: 'trackers', label: 'Trackers', href: '#trackers' },
        { value: 'checkins', label: 'Check-ins', href: '#check-ins' },
        { value: 'badges', label: 'Badges', href: '#badges' },
      ]}
    />
  )
}

function Scope({ stretch = true }) {
  const [scope, setScope] = useState('following')
  return (
    <Segmented
      kind="filter"
      label="Show check-ins from"
      value={scope}
      stretch={stretch}
      onChange={setScope}
      items={[
        { value: 'following', label: 'Following' },
        { value: 'all', label: 'All' },
        { value: 'discover', label: 'Discover' },
      ]}
    />
  )
}

function Precision() {
  const id = useId()
  const [step, setStep] = useState('0.1')
  return (
    <div className={s.unitRow}>
      <div className={s.fieldCol}>
        <FieldLabel id={`${id}-u`}>Unit</FieldLabel>
        <span className={s.fakeField}>
          km
        </span>
      </div>
      <div className={s.fieldCol}>
        <FieldLabel id={id} note="fixed once you log">
          How precise
        </FieldLabel>
        <Segmented
          kind="radio"
          labelledBy={id}
          value={step}
          onChange={setStep}
          items={[
            { value: '1', label: '5' },
            { value: '0.1', label: '5.2' },
            { value: '0.01', label: '5.25' },
          ]}
        />
      </div>
    </div>
  )
}

const GOALS = [
  { value: 'none', title: 'No goal', description: 'Just keep a record' },
  { value: 'streak', title: 'Do it often', description: 'A streak: every day, or 3 times a week' },
  { value: 'reach', title: 'Reach an amount', description: '20 km a week, in total' },
  { value: 'range', title: 'Stay in a range', description: 'Like 7 to 9 hours of sleep' },
  { value: 'limit', title: 'Stay under a limit', description: 'Like fewer than 2 coffees a day' },
]

function ReachSettings() {
  const [amount, setAmount] = useState(20)
  const [every, setEvery] = useState('week')
  const [count, setCount] = useState('total')
  return (
    <>
      <Stepper label="Goal in km" unit="km" value={amount} step={1} min={1} max={500} onChange={setAmount} />
      <Segmented
        kind="radio"
        surface="sunken"
        label="Every"
        value={every}
        onChange={setEvery}
        items={[
          { value: 'day', label: 'a day' },
          { value: 'week', label: 'a week' },
          { value: 'month', label: 'a month' },
        ]}
      />
      <Segmented
        kind="radio"
        surface="sunken"
        label="Counting"
        value={count}
        onChange={setCount}
        items={[
          { value: 'total', label: 'in total' },
          { value: 'mean', label: 'on average' },
          { value: 'latest', label: 'latest one' },
        ]}
      />
    </>
  )
}

function Goals() {
  const [goal, setGoal] = useState('reach')
  const name = useId()
  return (
    <ChoiceGroup legend="Goal" hideLegend>
      {GOALS.map((g) => (
        <ChoiceCard
          key={g.value}
          name={name}
          value={g.value}
          title={g.title}
          description={g.description}
          align="center"
          checked={goal === g.value}
          onChange={() => setGoal(g.value)}
        >
          {goal === g.value && g.value === 'reach' ? <ReachSettings /> : null}
        </ChoiceCard>
      ))}
    </ChoiceGroup>
  )
}

function WhoSees() {
  const [who, setWho] = useState('unlisted')
  const opts = [
    { value: 'public', title: 'Public', description: 'On your profile and in the feed. Like a Bluesky post, anyone can read it.' },
    {
      value: 'unlisted',
      title: 'Off your profile',
      badge: 'Default',
      description: 'Kept out of the feed and off your profile. Still public data, like an unlisted link.',
    },
    {
      value: 'space',
      title: 'A private space',
      description:
        "Only you, or a group you pick. It can't be moved out later. A space limits who can ask for the data. It isn't encrypted: the server that hosts your account, and any app you sign in to, can still read it.",
    },
  ]
  return (
    <ChoiceGroup legend="Who can see it" value={who} onChange={setWho}>
      {opts.map((o) => (
        <ChoiceCard key={o.value} {...o} />
      ))}
    </ChoiceGroup>
  )
}

function Join() {
  const [how, setHow] = useState('mine')
  const name = useId()
  return (
    <ChoiceGroup legend="Count it with">
      <ChoiceCard
        name={name}
        value="mine"
        title="Your Run tracker"
        icon={<I.run />}
        color="brick"
        description="Runs you log from 1 November count, so you log once. It's public and uses km, so it qualifies."
        checked={how === 'mine'}
        onChange={() => setHow('mine')}
      />
      <ChoiceCard
        name={name}
        value="copy"
        title="A new tracker for this"
        description="Starts empty, set up exactly like everyone else's. Your check-in would ask for it as well as Run."
        checked={how === 'copy'}
        onChange={() => setHow('copy')}
      />
      <ChoiceCard
        name={name}
        value="none"
        title="Not yet"
        description="Nothing to count it with until November."
        disabled
        checked={false}
        onChange={() => {}}
      />
    </ChoiceGroup>
  )
}

const KINDS = [
  ['yesno', 'Yes or no', 'Meditated, vitamins', I.yesNo],
  ['count', 'A count', 'Glasses of water, pages', I.count],
  ['amount', 'An amount', 'Km run, kg, money', I.amount],
  ['rating', 'A rating', 'Mood, energy, pain', I.rating],
  ['time', 'Time spent', 'Sleep, practice, a clock', I.time],
  ['notes', 'Notes', 'A garden log, a journal', I.notes],
  ['form', 'A form', 'Workouts, meals', I.form],
  ['project', 'A project', 'Steps to a finish line', I.project],
]

function Kinds() {
  const [kind, setKind] = useState('amount')
  const name = useId()
  return (
    <ChoiceGroup legend="Kind of tracker" hideLegend>
      <div className={s.tiles}>
        {KINDS.map(([value, t, d, Icon]) => (
          <ChoiceCard
            key={value}
            layout="tile"
            name={name}
            value={value}
            title={t}
            description={d}
            icon={<Icon size={22} />}
            checked={kind === value}
            onChange={() => setKind(value)}
          />
        ))}
      </div>
      <ChoiceCard
        layout="wide"
        outline
        name={name}
        value="connect"
        title="From another app"
        description="Logs itself: new followers, Bluesky posts, songs played"
        icon={<I.plug size={22} />}
        checked={kind === 'connect'}
        onChange={() => setKind('connect')}
      />
    </ChoiceGroup>
  )
}

function AskMeIn() {
  const [on, setOn] = useState({ evening: true, morning: false })
  return (
    <CheckboxList legend="Ask me in" hint="Leave both off to log it yourself.">
      <Checkbox row label="Evening check-in" trailing="20:30" checked={on.evening} onChange={(e) => setOn({ ...on, evening: e.target.checked })} />
      <Checkbox row label="Morning check-in" trailing="07:00" checked={on.morning} onChange={(e) => setOn({ ...on, morning: e.target.checked })} />
    </CheckboxList>
  )
}

function Colour({ surface }) {
  const id = useId()
  const [color, setColor] = useState('brick')
  return (
    <Stack gap="sm">
      <FieldLabel id={id}>Colour</FieldLabel>
      <Swatches labelledBy={id} value={color} onChange={setColor} surface={surface} />
    </Stack>
  )
}

// A colour of one's own, built here: no hex is written outside tokens.css.
const OWN = { h: 322, s: 0.8, v: 0.76 }
const SIX = LABEL_IDS.filter((id) => id !== 'grey')

// Six labels and the circle that opens any colour (New tracker, a tracker's
// settings). Here the circle takes a colour without a sheet.
function AnyColour() {
  const id = useId()
  const [color, setColor] = useState(hsvToHex(OWN))
  const own = isCustomColor(color)
  return (
    <Stack gap="sm">
      <FieldLabel id={id} note={own ? color : undefined}>
        Colour
      </FieldLabel>
      <Swatches
        labelledBy={id}
        value={own ? null : color}
        onChange={setColor}
        options={SIX}
        more={{ color, selected: own, label: own ? `Any colour, ${color} chosen` : 'Any colour', onOpen: () => setColor(hsvToHex(OWN)) }}
      />
    </Stack>
  )
}

// The field and its hue, with what it paints: a tile in the colour's tint
// and a pill in its solid.
function PickAnyColour() {
  const [hsv, setHsv] = useState(OWN)
  const color = hsvToHex(hsv)
  return (
    <Stack>
      <Row>
        <span className={s.ownTile} data-label={labelAttr(color)}>
          <Emoji size={22}>🎸</Emoji>
        </span>
        <span className={s.ownPill} data-label={labelAttr(color)}>
          {color}
        </span>
      </Row>
      <ColorField hue={hsv.h} saturation={hsv.s} brightness={hsv.v} color={color} onChange={(next) => setHsv({ ...hexToHsv(hsvToHex(next)), h: next.h })} />
    </Stack>
  )
}

const IDEAS = [
  ['running', 'Running'],
  ['water', 'Water'],
  ['mood', 'Mood'],
  ['reading', 'Reading'],
  ['sleep', 'Sleep'],
  ['meditation', 'Meditation'],
  ['workouts', 'Workouts'],
  ['steps', 'Steps'],
  ['weight', 'Weight'],
  ['journal', 'Journal'],
  ['stretching', 'Stretching'],
  ['gardening', 'Gardening'],
  ['guitar', 'Guitar practice'],
  ['coffee', 'Coffee'],
]

function Ideas() {
  const id = useId()
  const [picked, setPicked] = useState(['running', 'water', 'mood', 'reading'])
  return (
    <Stack>
      <p id={id} className={s.question}>
        What would you like to keep track of?
      </p>
      <ChipToggleGroup
        labelledBy={id}
        value={picked}
        onChange={setPicked}
        options={[...IDEAS.map(([value, label]) => ({ value, label })), { value: 'bsky', label: 'Bluesky posts', note: 'counts itself' }]}
      />
      <p role="status" className={s.status}>
        {picked.length} picked
      </p>
    </Stack>
  )
}

// First run's chips since D-60: what pressing one makes, under its name.
const IDEA_LINES = [
  ['running', 'Running', '500 km a year'],
  ['water', 'Water', '8 a day'],
  ['mood', 'Mood', '1 to 5'],
  ['books', 'Books', '24 a year'],
  ['sleep', 'Sleep', '7 to 9 hrs'],
  ['journal', 'Journal', ''],
  ['guitar', 'Guitar practice', '150 hours a year'],
  ['bsky', 'Bluesky posts', 'counts itself'],
]

function IdeaLines() {
  const id = useId()
  const [picked, setPicked] = useState(['running', 'books'])
  return (
    <Stack>
      <p id={id} className={s.question}>
        What would you like to keep track of?
      </p>
      <ChipToggleGroup labelledBy={id} value={picked} onChange={setPicked} options={IDEA_LINES.map(([value, label, sub]) => ({ value, label, sub }))} />
      <p role="status" className={s.status}>
        {picked.length} picked
      </p>
    </Stack>
  )
}

const VISIBILITY = [
  { value: 'public', label: 'Public' },
  { value: 'unlisted', label: 'Off your profile' },
]

function Selects() {
  const [run, setRun] = useState('public')
  const [water, setWater] = useState('unlisted')
  const [group, setGroup] = useState('checkin')
  const [range, setRange] = useState('week')
  return (
    <Stack gap="lg">
      <div className={s.setupRows}>
        <div className={s.setupRow}>
          <span className={s.setupName}>Running</span>
          <Select label="Running visibility" value={run} onChange={setRun} options={VISIBILITY} />
        </div>
        <div className={s.setupRow}>
          <span className={s.setupName}>Water</span>
          <Select label="Water visibility" value={water} onChange={setWater} options={VISIBILITY} />
        </div>
      </div>
      <Row wrap>
        <Select look="outline" label="Group by" lead="Group by" value={group} onChange={setGroup} options={[
          { value: 'checkin', label: 'Check-in' },
          { value: 'colour', label: 'Colour' },
        ]} />
        <Select look="bare" label="Show" value={range} onChange={setRange} options={[
          { value: 'week', label: 'This week' },
          { value: 'month', label: 'This month' },
        ]} />
      </Row>
      <Note>Each is a native select under its drawn face, so a phone opens its own picker.</Note>
    </Stack>
  )
}

function DayChips() {
  const [day, setDay] = useState('today')
  const [date, setDate] = useState('2026-10-14')
  const [unit, setUnit] = useState('km')
  return (
    <Stack gap="lg">
      <DayPicker day={day} onDay={setDay} date={date} onDate={setDate} max="2026-10-18" />
      <ChipRadioGroup
        legend="Unit"
        value={unit}
        onChange={setUnit}
        options={[
          { value: 'km', label: 'km' },
          { value: 'mi', label: 'miles' },
          { value: 'steps', label: 'steps', disabled: true },
        ]}
      />
    </Stack>
  )
}

function Steppers() {
  const [goal, setGoal] = useState(5.5)
  const [cups, setCups] = useState(2)
  const [steps, setSteps] = useState(12500)
  return (
    <Stack gap="lg">
      <div className={s.sunkenBox}>
        <Stepper label="Weekly goal in km" unit="km" value={goal} step={0.5} min={0.5} max={50} onChange={setGoal} />
      </div>
      <Stepper surface="page" label="Coffee limit" unit="cups" value={cups} step={1} min={0} max={3} onChange={setCups} />
      <Stepper surface="page" label="Steps a day" unit="steps" value={steps} step={500} decimals={0} min={0} format={(v) => v.toLocaleString()} onChange={setSteps} />
    </Stack>
  )
}

function Stars() {
  const [stars, setStars] = useState(7)
  return (
    <Stack gap="lg">
      <div data-label="plum">
        <StarRating value={stars} onChange={(n) => setStars(n ?? 0)} label="Your stars" />
      </div>
      <Row>
        <span data-label="kraft">
          <StarRating readOnly size="sm" value={9} />
        </span>
        <Note>Read only, a row’s figure: {starText(9)}.</Note>
      </Row>
    </Stack>
  )
}

export function Section() {
  return (
    <Demos>
      <Demo title="Switching views" note="kind=nav: links or buttons with aria-current (D4, D15).">
        <Stack>
          <ViewNav />
          <LinkNav />
        </Stack>
      </Demo>

      <Demo title="Filtering" note="kind=filter: aria-pressed buttons (D11).">
        <Stack>
          <Scope />
          <Note>Desktop headers size to their words (DD3, DD5):</Note>
          <Row wrap>
            <ViewNav stretch={false} />
            <Scope stretch={false} />
          </Row>
        </Stack>
      </Demo>

      <Demo title="A form value" note="kind=radio: one Tab stop, arrows move and choose (D8).">
        <Precision />
      </Demo>

      <Demo title="Want a goal?" note="ChoiceCard rows; the chosen one holds its settings (D9).">
        <Goals />
      </Demo>

      <Demo title="Who can see it" note="The three visibility words, each with the plain truth (D10).">
        <WhoSees />
      </Demo>

      <Demo title="Count it with" note="A tracker's colour beside its name, and a disabled option (D14).">
        <Join />
      </Demo>

      <Demo title="What do you want to track?" note="Tiles: the check badge marks the chosen one (D7).">
        <Kinds />
      </Demo>

      <Demo title="Checkboxes" note="Native, 22px, accent ink (D10, D0b).">
        <Stack gap="lg">
          <AskMeIn />
          <Checkbox label="Also follow Mira" defaultChecked />
          <Checkbox label="Show my streak on my profile" description="Check-in records are public." />
          <ChoiceCard type="checkbox" title="Remind me at 20:30" description="Needs notifications on this device." defaultChecked />
        </Stack>
      </Demo>

      <Demo title="Colour" snug wide note="Seven labels; the chosen one ringed, mustard outlined (D8).">
        <Colour />
      </Demo>

      <Demo title="Colour on the desktop canvas" surface="canvas" snug wide note="The gap takes the canvas colour (DD4).">
        <Colour surface="canvas" />
      </Demo>

      <Demo title="Any colour" snug wide note="Six labels and a last circle, ringed with the spectrum, that opens the colour sheet (D-37). A button beside the radiogroup, never a radio.">
        <AnyColour />
      </Demo>

      <Demo title="Colour field" note="ColorField: a press or a drag on the field, arrows on its thumb, a native range for the hue. The tile and the pill wear the roles derived for the colour, in either theme.">
        <PickAnyColour />
      </Demo>

      <Demo title="Ideas" note="ChipToggle: several can be picked (D0a).">
        <Ideas />
      </Demo>

      <Demo title="Ideas with a second line" note="ChipToggle's sub: what the chip stands for, under its name (D-60). One with nothing to add stays one line, as tall as the rest.">
        <IdeaLines />
      </Demo>

      <Demo title="Select" note="A value with a chevron: sunken rows (D0b), an outline header control (DD3), bare words (D4, D5).">
        <Selects />
      </Demo>

      <Demo title="Chip radios" note="D4b's day chips: native radios, the chosen one ringed with a check. Pick a day opens a date field.">
        <DayChips />
      </Demo>

      <Demo title="Stepper" note="A compact amount in a form (D9): decimal steps, spinbutton, the nudges keep focus at a limit, a grouped figure typed over as a plain one.">
        <Steppers />
      </Demo>

      <Demo title="Star rating" note="Books, Films and Coffee (D-31): a slider in half stars, as Bookhive, Popfeed and Arabica keep 1 to 10. Arrows a half, Page Up and Down a whole star, digits that many, Delete none; a press on a star’s left half gives the half.">
        <Stars />
      </Demo>
    </Demos>
  )
}
