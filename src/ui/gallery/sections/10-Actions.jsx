// Actions: Button, IconButton, Pick and Kbd in every variant and state, with
// the artboards' sample week (Alex Rivera: Run 14.1 of 20 km, Water 5 of 8).
import { useState } from 'react'
import Button from '../../Button.jsx'
import IconButton from '../../IconButton.jsx'
import Pick, { PickGroup } from '../../Pick.jsx'
import Kbd from '../../Kbd.jsx'
import { Demo, Demos, Note, Row, Stack } from '../controls-demo.jsx'
import { I, MoreDots } from '../controls-icons.jsx'

export const title = 'Actions'

const LABELS = [
  ['brick', 'Log a run'],
  ['slate', 'Log water'],
  ['mustard', 'Add a note'],
  ['moss', 'Done'],
  ['plum', 'Rate it'],
  ['kraft', 'Log a session'],
  ['grey', 'Log weight'],
]

function Busy() {
  const [busy, setBusy] = useState(true)
  return (
    <Button busy={busy} busyLabel="Saving" full onClick={() => setBusy(true)}>
      Create Run
    </Button>
  )
}

function RunPicks({ onCard = false }) {
  const [value, setValue] = useState(5.9)
  return (
    <PickGroup
      label="Quick picks"
      color={onCard ? undefined : 'brick'}
      onCard={onCard}
      value={value}
      onChange={setValue}
      options={[
        { value: 5, label: '5 km' },
        { value: 5.9, label: '5.9 km', sub: 'reaches 20' },
        { value: 10, label: '10 km' },
      ]}
    />
  )
}

function Like() {
  const [on, setOn] = useState(true)
  return <IconButton label="Like" pressed={on} onClick={() => setOn(!on)} icon={<I.star size={20} />} />
}

export function Section() {
  return (
    <Demos>
      <Demo title="Flow foot" note="One primary per screen; the secondary sits to its left at its own width (D7 to D10, D14). A primary can carry a second line (D0b).">
        <Stack>
          <Row>
            <Button variant="secondary">Back</Button>
            <Button full>Next</Button>
          </Row>
          <Row>
            <Button variant="secondary">Cancel</Button>
            <Button full>Join</Button>
          </Row>
          <Button full>Start something together</Button>
          <Row>
            <Button variant="secondary">Later</Button>
            <Button full sub="4 questions, about a minute">
              First check-in
            </Button>
          </Row>
        </Stack>
      </Demo>

      <Demo title="On a tracker's colour" note="Log a run, in the tracker's solid (D4b, D6, D13).">
        <Stack>
          <Row>
            <Button variant="secondary">Cancel</Button>
            <Button variant="label" color="brick" full>
              Log 5.9 km
            </Button>
          </Row>
          <Row>
            <Button variant="secondary">Invite</Button>
            <Button variant="label" color="brick" full>
              Log a run
            </Button>
          </Row>
          <Row>
            <Pick color="brick" size="lg">
              5 km
            </Pick>
            <Button variant="label" color="brick" full>
              Log a run
            </Button>
          </Row>
        </Stack>
      </Demo>

      <Demo title="Every label" note="Mustard carries its outline; every solid gets a ring in dark.">
        <Stack gap="sm">
          {LABELS.map(([id, words]) => (
            <Button key={id} variant="label" color={id} full>
              {words}
            </Button>
          ))}
        </Stack>
      </Demo>

      <Demo title="Sizes" note="56 on a page, 52 in a desktop panel, 44 in a header or a row.">
        <Stack>
          <Row>
            <Button size="lg">Next</Button>
            <Button size="lg" variant="secondary">
              Back
            </Button>
            <Note>56</Note>
          </Row>
          <Row>
            <Button size="md">Next</Button>
            <Button size="md" variant="secondary">
              Back
            </Button>
            <Note>52</Note>
          </Row>
          <Row>
            <Button size="sm">Reply</Button>
            <Button size="sm" variant="secondary">
              Follow
            </Button>
            <Button size="sm" variant="label" color="brick">
              Join
            </Button>
            <Note>44</Note>
          </Row>
          <Row wrap>
            <Button size="sm" variant="text">
              See all
            </Button>
            <Button size="sm" variant="text">
              Arrange
            </Button>
          </Row>
        </Stack>
      </Demo>

      <Demo title="Header buttons" note="D1, D16: a small pill beside a round icon button.">
        <Stack>
          <Row align="end">
            <Button size="sm" variant="secondary" pill icon={<I.plus size={16} />}>
              Log
            </Button>
            <IconButton label="Notifications, 2 new" badge icon={<I.bell />} />
          </Row>
          <Row align="end">
            <Button size="sm" variant="secondary" pill>
              Edit
            </Button>
          </Row>
          <Row align="end">
            <IconButton label="Search trackers" icon={<I.search />} />
            <Button size="sm" pill icon={<I.plus size={16} />}>
              New
            </Button>
          </Row>
        </Stack>
      </Demo>

      <Demo title="States" note="Disabled, busy (keeps its name and focus), and a key hint.">
        <Stack>
          <Row>
            <Button variant="secondary" disabled>
              Back
            </Button>
            <Button full disabled>
              Next
            </Button>
          </Row>
          <Button variant="label" color="brick" full disabled>
            Log a run
          </Button>
          <Busy />
          <Row>
            <Button variant="secondary" busy>
              Back
            </Button>
            <Button variant="label" color="moss" busy full>
              Done
            </Button>
          </Row>
        </Stack>
      </Demo>

      <Demo title="On the desktop canvas" surface="canvas" note="DD4: the secondary is outlined; Enter is the hint.">
        <Stack>
          <Row>
            <Button variant="outline">Back</Button>
            <Button full kbd="Enter">
              Next: goal
            </Button>
          </Row>
          <Row>
            <Button variant="outline" size="md">
              Back
            </Button>
            <Button variant="label" color="brick" size="md" full kbd="L">
              Log a run
            </Button>
          </Row>
          <Row wrap>
            <Button variant="text" size="sm" icon={<I.close size={18} />} kbd="Esc">
              Cancel
            </Button>
            <Kbd>N</Kbd>
            <Kbd>/</Kbd>
            <Kbd>Space</Kbd>
          </Row>
        </Stack>
      </Demo>

      <Demo title="On the check-in" surface="dark" note="White Start on the dark hero (D1); text buttons take its colour.">
        <Stack>
          <Button variant="on-dark" full iconEnd={<I.arrow size={20} />}>
            Start
          </Button>
          <Row>
            <Button variant="on-dark" size="sm">
              Start
            </Button>
            <Button variant="on-dark" size="sm" disabled>
              Start
            </Button>
            <Button variant="text" size="sm" kbd="L">
              Later
            </Button>
          </Row>
          <Row>
            <IconButton variant="bare" label="Leave the check-in" icon={<I.close />} />
            <Kbd>Esc</Kbd>
            <Kbd>N</Kbd>
          </Row>
        </Stack>
      </Demo>

      <Demo title="On a check-in card" surface="solid" color="brick" note="D2b: picks on the solid, the chosen one white.">
        <Stack>
          <RunPicks onCard />
          <Button variant="on-solid" full>
            Log 5.9 km
          </Button>
          <Row>
            <IconButton variant="wash" label="0.1 km less" icon={<I.minus />} />
            <Button variant="text" icon={<I.pencil size={18} />}>
              Add a note
            </Button>
            <Button variant="text">No run today</Button>
          </Row>
        </Stack>
      </Demo>

      <Demo title="On a mustard card" surface="solid" color="mustard" note="Ink text on mustard; picks use a light glass.">
        <Stack>
          <PickGroup
            label="Quick picks"
            onCard
            value="same"
            onChange={() => {}}
            options={[
              { value: 'same', label: 'Same as Thursday' },
              { value: 'new', label: 'Something new' },
            ]}
          />
          <Button variant="on-solid" full>
            Log the same again
          </Button>
          <Button variant="on-solid-outline" size="sm" full>
            Change it first
          </Button>
        </Stack>
      </Demo>

      <Demo title="Quick picks" note="D4b: the tint and its ink; the chosen one is ringed.">
        <Stack>
          <RunPicks />
          <PickGroup
            label="Glasses"
            color="slate"
            value={8}
            onChange={() => {}}
            options={[
              { value: 6, label: '6' },
              { value: 7, label: '7' },
              { value: 8, label: '8', sub: 'reaches 8' },
              { value: 9, label: '9' },
            ]}
          />
          <Row>
            <Pick color="plum">Okay</Pick>
            <Pick color="moss" selected>
              Done
            </Pick>
            <Pick color="kraft" disabled>
              80 kg
            </Pick>
          </Row>
        </Stack>
      </Demo>

      <Demo title="Icon buttons" note="Always 44px and always named.">
        <Stack>
          <Row wrap>
            <IconButton label="Find people" icon={<I.search />} />
            <IconButton label="Invite someone from Bluesky" icon={<I.invite />} />
            <IconButton label="Notifications, 2 new" badge icon={<I.bell />} />
            <IconButton label="Close" icon={<I.close size={18} />} />
            <Like />
          </Row>
          <Row wrap>
            <IconButton variant="bare" label="More: block or report" icon={<MoreDots />} />
            <IconButton variant="bare" label="Share profile" icon={<I.share />} />
            <IconButton variant="bare" label="Notifications" badge icon={<I.bell />} />
            <IconButton label="Search" disabled icon={<I.search />} />
          </Row>
          <Row wrap>
            <IconButton size="sm" label="0.1 km less" icon={<I.minus />} />
            <IconButton size="md" label="1 km less" icon={<I.minus />} />
            <IconButton size="lg" label="0.1 km more" icon={<I.plus size={20} strokeWidth={2.6} />} />
            <Note>44, 48, 52</Note>
          </Row>
        </Stack>
      </Demo>
    </Demos>
  )
}
