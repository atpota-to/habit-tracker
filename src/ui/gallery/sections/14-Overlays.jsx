// Overlays: Sheet, Dialog, ResponsiveSheet, Toast and Menu. Static pictures
// (inline, no portal) show the anatomy against D4b and D14; the buttons open
// the real thing (portal, scrim, focus trap, inert page, Esc).
import { useId, useRef, useState } from 'react'
import Sheet, { ResponsiveSheet } from '../../Sheet.jsx'
import Dialog from '../../Dialog.jsx'
import Toast, { ToastRegion } from '../../Toast.jsx'
import Menu from '../../Menu.jsx'
import Button from '../../Button.jsx'
import AmountInput from '../../AmountInput.jsx'
import DayPicker from '../../DayPicker.jsx'
import PrivacyNote from '../../PrivacyNote.jsx'
import Field from '../../Field.jsx'
import ChoiceCard, { ChoiceGroup } from '../../ChoiceCard.jsx'
import ListRow, { RowIcon } from '../../ListRow.jsx'
import { SkeletonRow } from '../../Skeleton.jsx'
import PageHeader from '../../PageHeader.jsx'
import { Demo, Demos, Note, Row, Stack } from '../controls-demo.jsx'
import { I } from '../controls-icons.jsx'
import s from './14-Overlays.module.css'

export const title = 'Overlays'

const RUN_PICKS = [
  { value: 5, label: '5 km' },
  { value: 5.9, label: '5.9 km', sub: 'reaches 20' },
  { value: 10, label: '10 km' },
]

// The log sheet's parts, shared by the picture and the live sheet: built
// from DayPicker, AmountInput (on a page, its Log in the sheet's foot),
// Field and the one PrivacyNote.
function useLogRun({ onCancel } = {}) {
  const [day, setDay] = useState('today')
  const [date, setDate] = useState('2026-10-14')
  const [km, setKm] = useState(5.9)
  const privacyId = useId()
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
          Log {km.toFixed(1)} km
        </Button>
      </>
    ),
    body: (
      <Stack>
        <DayPicker day={day} onDay={setDay} date={date} onDate={setDate} max="2026-10-18" />
        <AmountInput value={km} onChange={setKm} step={0.1} unit="km" label="Distance in km" picks={RUN_PICKS} surface="page" color="brick" showLog={false} />
        <div>
          <Field label="Note" placeholder="How did it go?" aria-describedby={privacyId} />
          <PrivacyNote id={privacyId} kind="public" className={s.privacy}>
            Run is public, so this entry and its note will be too.
          </PrivacyNote>
        </div>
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
      <PrivacyNote kind="public" size="md" tone="ink">
        Joining is public: your name and November km show on the board. Leave any time; your runs stay yours.
      </PrivacyNote>
    </Stack>
  )
}

function Behind() {
  return (
    <div className={s.behind} aria-hidden="true">
      <PageHeader headingLevel={3} title="Trackers" />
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

// A list that ends the sheet: its last row keeps its whole focus ring.
function ListSheetPicture() {
  return (
    <div className={s.phone}>
      <Behind />
      <Sheet inline open title="Which tracker?">
        <ListRow title="Run" subtitle="14.1 of 20 km" leading={<RowIcon color="brick" icon={<I.run size={22} />} />} onClick={() => {}} />
        <ListRow title="Kitchen reno" subtitle="3 of 8 steps" leading={<RowIcon color="kraft" icon={<I.project size={22} />} />} onClick={() => {}} />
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

// Delete is data-final: the double click that opened the sheet never answers it.
function LiveDelete() {
  const [open, setOpen] = useState(false)
  const [said, setSaid] = useState('Nothing deleted yet.')
  const close = () => setOpen(false)
  return (
    <Row>
      <Button variant="secondary" onClick={() => setOpen(true)} data-testid="open-delete">
        Delete Run
      </Button>
      <span className={s.said} role="status" data-testid="delete-said">
        {said}
      </span>
      <ResponsiveSheet
        open={open}
        onClose={close}
        title="Delete Run?"
        description="Its 212 entries are deleted from your account too. This can't be undone."
        footer={
          <>
            <Button variant="secondary" onClick={close}>
              Cancel
            </Button>
            <Button
              full
              data-final=""
              onClick={() => {
                setSaid('Deleted.')
                close()
              }}
            >
              Delete
            </Button>
          </>
        }
      />
    </Row>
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
      <Demo title="Log sheet" flush note="D4b: grabber, the tracker's icon, a close button, the primary in the foot. DayPicker, AmountInput on a page and a PrivacyNote, no gallery-only parts.">
        <LogSheetPicture />
      </Demo>

      <Demo title="Join sheet" flush note="D14: no close button; Cancel is in the foot.">
        <JoinSheetPicture />
      </Demo>

      <Demo title="List sheet" flush note="No foot: the last row ends the sheet, and its focus ring is whole.">
        <ListSheetPicture />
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
          <LiveDelete />
          <Note>Log a run is a Sheet, Leave is a Dialog, Join is a ResponsiveSheet (a dialog from 1000px). Delete counts a press once the sheet has been up for a moment.</Note>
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
