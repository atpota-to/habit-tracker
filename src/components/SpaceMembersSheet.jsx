import { useState, useEffect, useMemo } from 'react'
import Sheet from './mt/Sheet.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Avatar from './mt/Avatar.jsx'
import Btn from './mt/Btn.jsx'
import Empty from './mt/Empty.jsx'
import HandleTypeahead from './HandleTypeahead.jsx'
import { useSpaces, loadMembers, addMember, removeMember, deleteGroup } from '../state/spaceStore.js'
import { useAuth } from '../hooks/useAuth.js'
import { getProfiles } from '../services/bskyService.js'
import { SPACE_COPY } from '../constants/spaces.js'
import { shortSpaceLabel, parseSpaceUri } from '../utils/spaceUri.js'
import { pushToast } from '../state/toastStore.js'

// WHO IS IN A GROUP SPACE — MULTITRACK §H (a sheet of rows).
//
// Membership here is the actual read perimeter, enforced by the space
// authority: it decides whether to mint a credential at all. That makes this
// the most consequential list in the app, so the copy is blunt about the two
// things it can't do — it isn't encryption, and removing someone doesn't
// retract what their app already synced.
//
// Destructive actions are the one thing rule 5 lets a screen guard, so Delete
// group asks twice and the confirm reads in --neg (the only place that token
// is allowed) rather than in a red button.
export default function SpaceMembersSheet({ open, onClose, space }) {
  const { session } = useAuth()
  const { membersBySpace, labelsBySpace, busy } = useSpaces()
  const [adding, setAdding] = useState([])
  const [working, setWorking] = useState(false)
  const [confirmDelete, setConfirmDelete] = useState(false)
  const [profiles, setProfiles] = useState(new Map())

  const members = membersBySpace[space] || []
  const isAuthority = parseSpaceUri(space)?.authority === session?.did

  useEffect(() => {
    if (!open || !space) return
    setAdding([])
    setConfirmDelete(false)
    loadMembers(space)
  }, [open, space])

  const dids = useMemo(() => members.map((m) => m.did), [members])
  useEffect(() => {
    if (!open || !dids.length) return
    let alive = true
    getProfiles(dids).then((m) => alive && setProfiles(m))
    return () => {
      alive = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, dids.join(',')])

  const invite = async () => {
    if (!adding.length || working) return
    setWorking(true)
    let ok = 0
    for (const p of adding) {
      if (await addMember(space, p.did)) ok++
    }
    setWorking(false)
    setAdding([])
    if (ok) pushToast(`Added ${ok} member${ok === 1 ? '' : 's'}`)
  }

  const kick = async (did) => {
    if (working) return
    setWorking(true)
    await removeMember(space, did)
    setWorking(false)
  }

  const destroy = async () => {
    if (!confirmDelete) {
      setConfirmDelete(true)
      return
    }
    if (await deleteGroup(space)) {
      pushToast('Group deleted')
      onClose()
    }
  }

  return (
    <Sheet
      open={open}
      onClose={onClose}
      scrim={false}
      title={labelsBySpace[space] || shortSpaceLabel(space) || 'Group'}
      left={
        <button type="button" className="mt-s mt-dim" onClick={onClose}>
          Close
        </button>
      }
    >
      <Section label="Members" note={members.length ? `${members.length} in the group` : undefined}>
        {members.length === 0 ? (
          <Empty
            title="Nobody else yet"
            copy={
              isAuthority
                ? 'Add people below to let them read and log in this group.'
                : 'The member list is kept by whoever runs this group, and isn’t readable from here.'
            }
          />
        ) : (
          <Group as="ul">
            {members.map((m) => {
              const p = profiles.get(m.did) || { did: m.did, handle: '', displayName: '', avatar: '' }
              const name = p.displayName || p.handle || `${m.did.slice(0, 18)}…`
              const self = m.did === session?.did
              return (
                <li key={m.did}>
                  <Row style={{ gridTemplateColumns: '34px minmax(0, 1fr) auto' }}>
                    <Avatar src={p.avatar} name={name} size={26} />
                    <span className="mt-ident">
                      <span className="mt-ellipsis">{name}</span>
                      {p.handle ? <span className="mt-meta mt-dim mt-ellipsis">@{p.handle}</span> : null}
                    </span>
                    {self ? (
                      <span className="mt-row-t">You</span>
                    ) : isAuthority ? (
                      <Btn
                        variant="line"
                        size="s"
                        onClick={() => kick(m.did)}
                        disabled={working}
                        ariaLabel={`Remove ${name} from the group`}
                      >
                        Remove
                      </Btn>
                    ) : (
                      <span className="mt-row-t" aria-hidden="true" />
                    )}
                  </Row>
                </li>
              )
            })}
          </Group>
        )}
      </Section>

      {isAuthority ? (
        <Section label="Add people">
          <HandleTypeahead selected={adding} onChange={setAdding} />
          {adding.length > 0 ? (
            <div className="mt-mt-3">
              <Btn block onClick={invite} disabled={working}>
                {working ? 'Adding…' : `Add ${adding.length} ${adding.length === 1 ? 'person' : 'people'}`}
              </Btn>
            </div>
          ) : null}
        </Section>
      ) : null}

      <Section label="What this means">
        <Group>
          <Row k="Access" v="Members only" note={SPACE_COPY.notEncrypted} />
          <Row
            k="Removing"
            v="Closes the door from then on"
            note="Their app stops being issued credentials for this group. It can’t take back anything they already read or synced."
          />
        </Group>
      </Section>

      {isAuthority ? (
        <Section label="More">
          <Group>
            <Row
              k="Delete group"
              v={
                confirmDelete ? (
                  <span className="mt-neg">Tap again to delete it</span>
                ) : (
                  'Ends everyone’s access'
                )
              }
              t={confirmDelete ? '' : '›'}
              onClick={destroy}
              disabled={busy}
              ariaLabel={confirmDelete ? 'Confirm deleting this group' : 'Delete this group'}
              note={
                confirmDelete
                  ? 'Members lose access immediately. Records they already synced are beyond recall.'
                  : 'Removes the space and everyone’s access to what is in it.'
              }
            />
          </Group>
        </Section>
      ) : null}
    </Sheet>
  )
}
