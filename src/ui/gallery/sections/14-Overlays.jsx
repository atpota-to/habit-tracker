// Overlays: Sheet, Dialog, ResponsiveSheet, Toast and Menu. Static pictures
// (inline, no portal) show the anatomy against D4b and D14; the buttons open
// the real thing (portal, scrim, focus trap, inert page, Esc).
import { useId, useRef, useState } from 'react'
import Sheet, { ResponsiveSheet } from '../../Sheet.jsx'
import Dialog from '../../Dialog.jsx'
import Toast, { ToastRegion } from '../../Toast.jsx'
import Menu from '../../Menu.jsx'
import Button from '../../Button.jsx'
import IconButton from '../../IconButton.jsx'
import Segmented from '../../Segmented.jsx'
import { PickGroup } from '../../Pick.jsx'
import Field from '../../Field.jsx'
import ChoiceCard, { ChoiceGroup } from '../../ChoiceCard.jsx'
import { RowIcon } from '../../ListRow.jsx'
import { SkeletonRow } from '../../Skeleton.jsx'
import PageHeader from '../../PageHeader.jsx'
import { Demo, Demos, Note, Row, Stack } from '../controls-demo.jsx'
import { I } from '../controls-icons.jsx'
import s from './14-Overlays.module.css'

export const title = 'Overlays'

// The log sheet's parts, shared by the picture and the live sheet.
function useLogRun({ onCancel } = {}) {
  const [day, setDay] = useState('today')
  const [km, setKm] = useState(5.9)
  return {
    title: 'Log a run',
    description: 'This week: 14.1 of 20 km',
    leading: <RowIcon color="brick" icon={<I.run size={22} />} />,
    footer: (
      <>
        <Button variant="secondary" onClick={onCancel}>
          Cancel
        </Button>
        <Button variant="label" color="brick" full onClick={onCancel}>
          Log {km} km
        </Button>
      </>
    ),
    body: (
      <Stack>
        <Segmented
          kind="radio"
          label="Day"
          value={day}
          onChange={setDay}
          items={[
            { value: 'today', label: 'Today' },
            { value: 'yesterday', label: 'Yesterday' },
            { value: 'pick', label: 'Pick a day' },
          ]}
        />
        <div className={s.amount}>
          <IconButton size="lg" label="0.1 km less" icon={<I.minus />} onClick={() => setKm((v) => Math.max(0, Math.round((v - 0.1) * 10) / 10))} />
          <span className={s.value}>
            <span className={s.number}>{km.toFixed(1)}</span>
            <span className={s.unit}>km</span>
          </span>
          <IconButton size="lg" label="0.1 km more" icon={<I.plus size={20} strokeWidth={2.6} />} onClick={() => setKm((v) => Math.round((v + 0.1) * 10) / 10)} />
        </div>
        <PickGroup
          label="Quick picks"
          color="brick"
          value={km}
          onChange={setKm}
          options={[
            { value: 5, label: '5 km' },
            { value: 5.9, label: '5.9 km', sub: 'reaches 20' },
            { value: 10, label: '10 km' },
          ]}
        />
        <Field label="Note" placeholder="How did it go?" hint="Run is public, so this entry and its note will be too." />
      </Stack>
    ),
  }
}

function JoinBody() {
  const [how, setHow] = useState('mine')
  const name = useId()
  return (
    <Stack gap="lg">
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
      </ChoiceGroup>
      <p className={s.privacy}>
        <I.globe size={16} />
        Joining is public: your name and November km show on the board. Leave any time; your runs stay yours.
      </p>
    </Stack>
  )
}

function Behind() {
  return (
    <div className={s.behind} aria-hidden="true">
      <PageHeader level={3} title="Trackers" />
      <div className={s.behindRows}>
        <SkeletonRow subtitle={false} />
        <SkeletonRow subtitle={false} />
        <SkeletonRow subtitle={false} />
      </div>
    </div>
  )
}

function LogSheetPicture() {
  const p = useLogRun()
  return (
    <div className={s.phone}>
      <Behind />
      <Sheet inline open title={p.title} description={p.description} leading={p.leading} footer={p.footer}>
        {p.body}
      </Sheet>
    </div>
  )
}

function JoinSheetPicture() {
  return (
    <div className={s.phone}>
      <div className={s.behindSolid} data-label="brick" aria-hidden="true">
        <span className={s.behindKicker}>Public challenge · 214 people</span>
        <span className={s.behindTitle}>100 km in November</span>
      </div>
      <Sheet
        inline
        open
        showClose={false}
        title="Join 100 km in November"
        description="Reach 100 km between 1 and 30 November."
        footer={
          <>
            <Button variant="secondary">Cancel</Button>
            <Button full>Join</Button>
          </>
        }
      >
        <JoinBody />
      </Sheet>
    </div>
  )
}

function DialogPicture() {
  return (
    <div className={s.desk}>
      <Dialog
        inline
        open
        title="Leave Autumn kilometres?"
        description="Your name comes off the board. Your runs stay yours."
        footer={
          <>
            <Button variant="secondary">Cancel</Button>
            <Button full>Leave</Button>
          </>
        }
      />
    </div>
  )
}

function LiveLogSheet() {
  const [open, setOpen] = useState(false)
  const close = () => setOpen(false)
  const p = useLogRun({ onCancel: close })
  return (
    <>
      <Button variant="label" color="brick" icon={<I.plus size={18} />} onClick={() => setOpen(true)} data-testid="open-sheet">
        Log a run
      </Button>
      <Sheet open={open} onClose={close} title={p.title} description={p.description} leading={p.leading} footer={p.footer}>
        {p.body}
      </Sheet>
    </>
  )
}

function LiveDialog() {
  const [open, setOpen] = useState(false)
  const cancel = useRef(null)
  const close = () => setOpen(false)
  return (
    <>
      <Button variant="secondary" onClick={() => setOpen(true)} data-testid="open-dialog">
        Leave the challenge
      </Button>
      <Dialog
        open={open}
        onClose={close}
        initialFocus={cancel}
        title="Leave Autumn kilometres?"
        description="Your name comes off the board. Your runs stay yours."
        footer={
          <>
            <Button ref={cancel} variant="secondary" onClick={close}>
              Cancel
            </Button>
            <Button full onClick={close}>
              Leave
            </Button>
          </>
        }
      />
    </>
  )
}

function LiveJoin() {
  const [open, setOpen] = useState(false)
  const close = () => setOpen(false)
  return (
    <>
      <Button onClick={() => setOpen(true)} data-testid="open-responsive">
        Join
      </Button>
      <ResponsiveSheet
        open={open}
        onClose={close}
        showClose={false}
        title="Join 100 km in November"
        description="Reach 100 km between 1 and 30 November."
        footer={
          <>
            <Button variant="secondary" onClick={close}>
              Cancel
            </Button>
            <Button full onClick={close}>
              Join
            </Button>
          </>
        }
      >
        <JoinBody />
      </ResponsiveSheet>
    </>
  )
}

const MENU_ITEMS = (say) => [
  { label: 'Report', icon: <I.project size={18} />, onSelect: () => say('Report') },
  { label: 'Block', icon: <I.block size={18} />, onSelect: () => say('Block') },
  { label: 'Mute', icon: <I.eyeOff size={18} />, onSelect: () => say('Mute'), disabled: true },
  { label: 'Leave group', icon: <I.leave size={18} />, onSelect: () => say('Leave group'), separated: true },
]

function LiveMenu() {
  const [said, setSaid] = useState('Nothing chosen yet.')
  return (
    <Row>
      <Menu label="More: block or report" items={MENU_ITEMS((w) => setSaid(`Chose ${w}.`))} />
      <span className={s.said} role="status" data-testid="menu-said">
        {said}
      </span>
    </Row>
  )
}

function Toasts() {
  const [shown, setShown] = useState(true)
  return (
    <Stack>
      <ToastRegion inline>
        {shown && (
          <Toast action={{ label: 'Undo', onClick: () => setShown(false) }} onDismiss={() => setShown(false)}>
            Mood: Good
          </Toast>
        )}
        <Toast>Saved. It will sync when you're back online.</Toast>
        <Toast tone="error" action={{ label: 'Try again', onClick: () => {} }}>
          Couldn't post to Bluesky.
        </Toast>
        <Toast icon={<I.offline size={20} />}>You're offline. Logging still works.</Toast>
      </ToastRegion>
      {!shown && (
        <Button size="sm" variant="secondary" onClick={() => setShown(true)}>
          Show it again
        </Button>
      )}
    </Stack>
  )
}

export function Section() {
  return (
    <Demos>
      <Demo title="Log sheet" flush note="D4b: grabber, the tracker's icon, a close button, the primary in the foot.">
        <LogSheetPicture />
      </Demo>

      <Demo title="Join sheet" flush note="D14: no close button; Cancel is in the foot.">
        <JoinSheetPicture />
      </Demo>

      <Demo title="Desktop dialog" flush note="Not drawn (spec 10.4): centred, max 520px, the same anatomy.">
        <DialogPicture />
      </Demo>

      <Demo title="Open the real thing" note="Focus moves in and comes back; Tab stays inside; Esc and the scrim close; the page is inert.">
        <Stack>
          <Row wrap>
            <LiveLogSheet />
            <LiveDialog />
            <LiveJoin />
          </Row>
          <Note>Log a run is a Sheet, Leave is a Dialog, Join is a ResponsiveSheet (a dialog from 1000px).</Note>
        </Stack>
      </Demo>

      <Demo title="Menu" note="A more button: arrows, Home and End, a letter, Esc.">
        <Stack gap="lg">
          <LiveMenu />
          <div className={s.menuPicture}>
            <Note>Open, as a picture:</Note>
            <Menu label="More: report or leave" defaultOpen items={MENU_ITEMS(() => {})} />
          </div>
        </Stack>
      </Demo>

      <Demo title="Toasts" surface="canvas" note="Ink on the surface; an error has an icon, never red words.">
        <Toasts />
      </Demo>
    </Demos>
  )
}
