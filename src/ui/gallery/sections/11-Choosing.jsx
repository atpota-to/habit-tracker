// Choosing: Segmented (nav, filter, radio), ChoiceCard, Checkbox, Swatches
// and ChipToggle, with the artboards' own options (D0a, D4, D7 to D11, D14).
import { useId, useState } from 'react'
import Segmented from '../../Segmented.jsx'
import ChoiceCard, { ChoiceGroup } from '../../ChoiceCard.jsx'
import Checkbox, { CheckboxList } from '../../Checkbox.jsx'
import Swatches from '../../Swatches.jsx'
import { ChipToggleGroup } from '../../ChipToggle.jsx'
import IconButton from '../../IconButton.jsx'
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
      <div className={s.stepper}>
        <IconButton variant="outline" size="md" label="1 km less" icon={<I.minus size={18} />} onClick={() => setAmount((a) => Math.max(1, a - 1))} />
        <span className={s.amount}>
          <span className={s.amountValue}>{amount}</span>
          <span className={s.amountUnit}>km</span>
        </span>
        <IconButton variant="outline" size="md" label="1 km more" icon={<I.plus size={18} strokeWidth={2.6} />} onClick={() => setAmount((a) => a + 1)} />
      </div>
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
  const name = useId()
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
    <ChoiceGroup legend="Who can see it">
      {opts.map((o) => (
        <ChoiceCard key={o.value} name={name} value={o.value} {...o} checked={who === o.value} onChange={() => setWho(o.value)} />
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
        description="Logs itself from Bluesky posts or teal.fm plays"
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

      <Demo title="Ideas" note="ChipToggle: several can be picked (D0a).">
        <Ideas />
      </Demo>
    </Demos>
  )
}
