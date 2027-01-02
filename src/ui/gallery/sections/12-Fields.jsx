// Fields: Field, TextArea and SearchField in every state, with the details
// step's own values (D8, DD4), the log sheet's note (D4b) and the searches in
// D7, DD3 and DD5.
import { useId, useState } from 'react'
import Field, { FieldLabel } from '../../Field.jsx'
import TextArea from '../../TextArea.jsx'
import SearchField from '../../SearchField.jsx'
import Segmented from '../../Segmented.jsx'
import { Demo, Demos, Stack } from '../controls-demo.jsx'
import { I } from '../controls-icons.jsx'
import s from './12-Fields.module.css'

export const title = 'Fields'

function useText(initial) {
  const [value, setValue] = useState(initial)
  return { value, onChange: (e) => setValue(e.target.value) }
}

function Details({ active }) {
  const name = useText('Run')
  const asks = useText('How far did you run?')
  const unit = useText('km')
  const [step, setStep] = useState('0.1')
  const id = useId()
  return (
    <Stack>
      <Field label="Name" {...name} />
      <Field label="What the check-in asks" active={active} {...asks} />
      <div className={s.unitRow}>
        <Field label="Unit" {...unit} />
        <div className={s.col}>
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
    </Stack>
  )
}

function Numbers() {
  const weight = useText('71.4')
  const goal = useText('twenty')
  const glasses = useText('8')
  return (
    <Stack>
      <Field label="Weight" type="number" unit="kg" hint="Your last was 71.6 kg on Friday." {...weight} />
      <Field label="Goal" type="number" unit="km" error="Use a number, like 20." {...goal} />
      <Field label="Glasses a day" type="number" inputMode="numeric" unit="glasses" {...glasses} />
    </Stack>
  )
}

function Checked() {
  const typing = useText('run-cl')
  const free = useText('run-club')
  const taken = useText('longrun')
  return (
    <Stack>
      <Field label="Address, being asked about" status="checking" hint="Its handle: run-cl.groups.test" {...typing} />
      <Field label="Address, free" status="yes" hint="run-club.groups.test is available." {...free} />
      <Field label="Address, taken" status="no" error="longrun.groups.test is taken. Try another." {...taken} />
    </Stack>
  )
}

function Locked() {
  return (
    <Stack>
      <Field label="Unit" note="fixed once you log" value="km" readOnly hint="Runs are already logged in km." />
      <Field label="Handle" value="@alexrivera.bsky.social" disabled />
      <Field label="Name" placeholder="Run, Water, Guitar" />
    </Stack>
  )
}

function Notes() {
  const note = useText('')
  const bio = useText('Runner, slow gardener, reads on the bus.')
  return (
    <Stack>
      <TextArea label="Note" placeholder="How did it go?" rows={2} hint="Run is public, so this entry and its note will be too." {...note} />
      <TextArea label="Bio" rows={3} maxLength={300} showCount {...bio} />
      <TextArea label="Garden log" rows={3} active defaultValue="Garlic in, bed three. Mulched with the last of the straw." />
    </Stack>
  )
}

function Searches() {
  const ideas = useText('')
  const [people, setPeople] = useState('mira')
  return (
    <Stack>
      <SearchField label="Search tracker ideas" placeholder="Or search ideas: water, sleep, guitar" {...ideas} />
      <SearchField
        label="Find people"
        placeholder="Find people by name or handle"
        value={people}
        onChange={(e) => setPeople(e.target.value)}
        onClear={() => setPeople('')}
      />
      <Field label="Something else to track" hideLabel placeholder="Something else? Type it" leading={<I.plus size={18} strokeWidth={2.2} />} />
    </Stack>
  )
}

function DesktopSearches() {
  const trackers = useText('')
  const people = useText('')
  return (
    <Stack>
      <SearchField size="sm" label="Search trackers" placeholder="Search trackers" kbd="/" {...trackers} />
      <SearchField size="sm" label="Find people" placeholder="Find people by name or handle" {...people} />
    </Stack>
  )
}

export function Section() {
  return (
    <Demos>
      <Demo title="The details" note="Label above, 52px, a 3:1 outline (D8, spec 10.1).">
        <Details />
      </Demo>

      <Demo title="On the desktop canvas" surface="canvas" note="The field being asked about is ringed in ink (DD4).">
        <Details active />
      </Demo>

      <Demo title="Numbers, hints and errors" note="A unit inside the field; an error is ink with an icon, never red.">
        <Numbers />
      </Demo>

      <Demo title="Checked as you type" note="An arc, a filled check, a ringed cross: told apart by shape, never colour (New group).">
        <Checked />
      </Demo>

      <Demo title="Locked, disabled, empty" note="A setting that can't change says why.">
        <Locked />
      </Demo>

      <Demo title="Text areas" note="A note (D4b), a bio with a count, a journal entry.">
        <Notes />
      </Demo>

      <Demo title="Search" note="52px on a phone (D7, D0a), with Clear once there is text.">
        <Searches />
      </Demo>

      <Demo title="Search in a desktop header" surface="canvas" note="44px with the / hint; it hides on focus and on touch (DD3, DD5).">
        <DesktopSearches />
      </Demo>
    </Demos>
  )
}
