// People with full access (/settings/access; D-55): who has everything a
// supporter has without paying, kept by the app's admins. Its row is drawn in
// Settings for an admin alone, and the server answers nobody else: an address
// typed by hand says so.
//
// A row opens that person's sheet: what they have (Full access or Admin) and
// Remove, which the toast's Undo puts back. Add people finds them on Bluesky
// (screens/groups/PeoplePicker.jsx) and adds them as either. Everything here
// goes over the network and nothing waits in the outbox, so offline the list
// stays and each sheet says why it can't change it. The paying Anisota members,
// who have the same while they are members, are counted under the list: they are
// Anisota's to add and remove.
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Avatar, Button, ChoiceCard, ChoiceGroup, Empty, Icons, List, ListRow, Loading, ResponsiveSheet, SkeletonRow, SubColumn } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { useAuth } from '../../hooks/useAuth.js'
import { useFullAccess } from '../../hooks/useFullAccess.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useYouBack } from '../../hooks/useYouBack.js'
import { useOnline } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import {
  ACCESS_ROW,
  ADD_WORDS,
  LAST_ADMIN_WORDS,
  OFFLINE_WORDS,
  REMOVE_WORDS,
  SELF_WORDS,
  accessErrorWords,
  addedWords,
  anisotaLine,
  changedWords,
  isLastAdmin,
  removedWords,
  roleChoices,
  roleWord,
  selfChangedWords,
  sortPeople,
} from '../../utils/fullAccess.js'
import { isTouchDevice } from '../../utils/device.js'
import { blockedAccountWords } from '../../utils/youSettings.js'
import PeoplePicker from '../groups/PeoplePicker.jsx'
import s from './Settings.module.css'

const personName = (p) => p.displayName || `@${p.handle}`

/** What someone is given: Full access or Admin. */
function RoleChoice({ value, onChange, disabled }) {
  return (
    <ChoiceGroup legend="What they can do" hideLegend value={value} onChange={onChange} disabled={disabled}>
      {roleChoices().map((o) => (
        <ChoiceCard key={o.value} value={o.value} title={o.title} description={o.description} />
      ))}
    </ChoiceGroup>
  )
}

/** Someone on the list: change what they have, or take them off. */
function PersonSheet({ person, last, onClose, onSet }) {
  const online = useOnline()
  const netId = useId()
  const [role, setRole] = useState(person.role)
  const [busy, setBusy] = useState('')
  const offline = online === false
  const run = async (what, next, words) => {
    if (busy) return
    setBusy(what)
    const ok = await onSet(person, next, words)
    setBusy('')
    if (ok) onClose()
  }
  return (
    <ResponsiveSheet
      open
      onClose={onClose}
      title={person.name}
      description={person.sub}
      footer={
        last ? (
          <Button variant="secondary" full onClick={onClose}>
            Done
          </Button>
        ) : (
          <>
            <Button variant="secondary" onClick={onClose}>
              Cancel
            </Button>
            <Button
              full
              onClick={() => run('save', role, person.you ? selfChangedWords(role) : changedWords(person.name, role))}
              busy={busy === 'save'}
              busyLabel="Saving"
              disabled={role === person.role || offline || busy === 'remove'}
              aria-describedby={offline ? netId : undefined}
            >
              Save
            </Button>
          </>
        )
      }
    >
      <div className={s.sheetBody}>
        {last ? (
          <p className={s.sheetNote}>{LAST_ADMIN_WORDS}</p>
        ) : (
          <>
            <RoleChoice value={role} onChange={setRole} />
            {offline && (
              <p id={netId} className={s.sheetNote}>
                {OFFLINE_WORDS}
              </p>
            )}
            <div className={s.sheetExtra}>
              <div>
                <Button
                  variant="secondary"
                  size="sm"
                  onClick={() => run('remove', null, person.you ? selfChangedWords(null) : removedWords(person.name))}
                  busy={busy === 'remove'}
                  busyLabel="Removing"
                  disabled={offline || busy === 'save'}
                  aria-label={`Remove ${person.name}`}
                >
                  Remove
                </Button>
              </div>
              <p className={s.sheetNote}>{person.you ? SELF_WORDS : REMOVE_WORDS}</p>
            </div>
          </>
        )}
      </div>
    </ResponsiveSheet>
  )
}

/** Find people and add them all as one of the two. */
function AddSheet({ open, onClose, exclude, onAdd }) {
  const online = useOnline()
  const netId = useId()
  const [people, setPeople] = useState([])
  const [role, setRole] = useState('member')
  const [busy, setBusy] = useState(false)
  const [touch] = useState(() => isTouchDevice())
  const searchRef = useRef(null)
  const offline = online === false
  const close = () => {
    setPeople([])
    setRole('member')
    onClose()
  }
  const add = async () => {
    if (busy || !people.length) return
    setBusy(true)
    // Whoever wasn't added stays in the picker, so Add again tries only them.
    const left = await onAdd(people, role)
    setBusy(false)
    if (left.length) setPeople(left)
    else close()
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={close}
      title="Add people"
      description={ADD_WORDS}
      initialFocus={touch ? undefined : searchRef}
      footer={
        <>
          <Button variant="secondary" onClick={close}>
            Cancel
          </Button>
          <Button full onClick={add} busy={busy} busyLabel="Adding" disabled={!people.length || offline} aria-describedby={offline ? netId : undefined}>
            Add
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        <PeoplePicker value={people} onChange={setPeople} label="Who to add" verb="Add" exclude={exclude} inputRef={searchRef} />
        <RoleChoice value={role} onChange={setRole} />
        {offline && people.length > 0 && (
          <p id={netId} className={s.sheetNote}>
            {OFFLINE_WORDS}
          </p>
        )}
      </div>
    </ResponsiveSheet>
  )
}

export default function Access() {
  const back = useYouBack('settings')
  const titleId = useId()
  const listId = useId()
  const { session } = useAuth()
  const online = useOnline()
  const { status, people, anisota, reload, set } = useFullAccess()
  const profiles = useProfiles(people.map((p) => p.did))
  const byDid = useMemo(() => new Map(profiles.map((p) => [p.did, p])), [profiles])
  const wordsOf = (did) => blockedAccountWords(did, byDid.get(did))
  const shown = useMemo(() => sortPeople(people, (did) => blockedAccountWords(did, byDid.get(did)).name), [people, byDid])
  const [open, setOpen] = useState(null) // a DID on the list
  const [adding, setAdding] = useState(false)
  const [again, setAgain] = useState(0)
  const [retrying, setRetrying] = useState(false)

  // A read that failed for want of a connection is asked again once there is one.
  useEffect(() => {
    if (online && status === 'failed') reload()
  }, [online]) // eslint-disable-line react-hooks/exhaustive-deps

  const retry = async () => {
    setRetrying(true)
    await reload()
    setRetrying(false)
    setAgain((n) => n + 1)
  }

  // One person's change: true once it is made. The toast puts back what was.
  const change = async (person, role, words) => {
    const why = await set(person.did, role)
    if (why) {
      pushToast(accessErrorWords(why), 'error')
      return false
    }
    // Your own can't be put back by you: only another admin can.
    if (person.you) {
      pushToast(words)
      return true
    }
    pushToast(words, 'info', 6000, {
      label: 'Undo',
      onAction: async () => {
        const not = await set(person.did, person.role)
        if (not) pushToast(accessErrorWords(not), 'error')
      },
    })
    return true
  }

  // Everyone picked, one at a time; what is left is who couldn't be added.
  const addAll = async (picked, role) => {
    const added = []
    let why = ''
    for (const p of picked) {
      why = await set(p.did, role)
      if (why) break
      added.push(personName(p))
    }
    if (why) pushToast(accessErrorWords(why), 'error')
    else pushToast(addedWords(added, role))
    return picked.slice(added.length)
  }

  let body
  if (status === 'denied') {
    body = (
      <Empty title="This page is for the app’s admins" icon={<Icons.lock size={22} />} live>
        Your account isn’t one of them.
      </Empty>
    )
  } else if (status === 'failed') {
    body = (
      <Empty
        key={again}
        title="The list didn’t load"
        icon={<Icons.alert size={22} />}
        live
        action={
          online === false ? undefined : (
            <Button variant="secondary" busy={retrying} busyLabel="Loading" onClick={retry}>
              Try again
            </Button>
          )
        }
      >
        {online === false ? 'It loads when you’re back online.' : 'Check the connection and try again.'}
      </Empty>
    )
  } else if (status === 'wait') {
    body = (
      <Loading label="Loading who has full access">
        <div className={`${s.panel} ${s.blockedList}`}>
          <SkeletonRow />
          <SkeletonRow />
        </div>
      </Loading>
    )
  } else {
    const line = anisotaLine(anisota)
    body = (
      <div className={s.stack}>
        <h2 id={listId} className="sr">
          {people.length === 1 ? 'One person' : `${people.length} people`}
        </h2>
        <div className={`${s.panel} ${s.blockedList}`}>
          <List labelledBy={listId}>
            {shown.map(({ did, role }) => {
              const p = byDid.get(did)
              const w = wordsOf(did)
              const you = did === session?.did
              return (
                <ListRow
                  key={did}
                  title={you ? `${w.name} (you)` : w.name}
                  subtitle={w.sub}
                  value={roleWord(role) || undefined}
                  leading={<Avatar name={p?.displayName || p?.handle || ''} initials={w.initials} src={p?.avatar || undefined} size={40} />}
                  onClick={() => setOpen(did)}
                  aria-haspopup="dialog"
                />
              )
            })}
          </List>
        </div>
        <div>
          <Button icon={<Icons.plus size={20} />} onClick={() => setAdding(true)} aria-haspopup="dialog">
            Add people
          </Button>
        </div>
        {line && <p className={s.sheetNote}>{line}</p>}
      </div>
    )
  }

  const person = open && people.find((p) => p.did === open)
  return (
    <Screen name="access" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader title={ACCESS_ROW} back={back} titleId={titleId} />
        <ScreenBody>{body}</ScreenBody>
      </SubColumn>
      {person && (
        <PersonSheet
          key={person.did}
          person={{ ...person, ...wordsOf(person.did), you: person.did === session?.did }}
          last={isLastAdmin(people, person.did)}
          onClose={() => setOpen(null)}
          onSet={change}
        />
      )}
      <AddSheet open={adding} onClose={() => setAdding(false)} exclude={people.map((p) => p.did)} onAdd={addAll} />
    </Screen>
  )
}
