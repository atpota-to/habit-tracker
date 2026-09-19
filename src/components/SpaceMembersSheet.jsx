import { useState, useEffect, useMemo } from 'react'
import Sheet from './Sheet.jsx'
import Section from './grain/Section.jsx'
import Row, { Group, List } from './grain/Row.jsx'
import { Ident } from './grain/Avatar.jsx'
import Btn from './grain/Btn.jsx'
import EmptyState from './grain/EmptyState.jsx'
import HandleTypeahead from './HandleTypeahead.jsx'
import { useSpaces, loadMembers, addMember, removeMember, deleteGroup } from '../state/spaceStore.js'
import { useAuth } from '../hooks/useAuth.js'
import { getProfiles } from '../services/bskyService.js'
import { SPACE_COPY } from '../constants/spaces.js'
import { shortSpaceLabel, parseSpaceUri } from '../utils/spaceUri.js'
import { pushToast } from '../state/toastStore.js'

// WHO IS IN A GROUP SPACE.
//
// Membership here is the actual read perimeter, enforced by the space
// authority: it decides whether to mint a credential at all. That makes this
// the most consequential list in the app, so the copy is blunt about the two
// things it can't do — it isn't encryption, and removing someone doesn't
// retract what their app already synced.
export default function SpaceMembersSheet({ open, onClose, space }) {
  const { session } = useAuth()
  const { membersBySpace, labelsBySpace, groups, busy } = useSpaces()
  const [adding, setAdding] = useState([])
  const [working, setWorking] = useState(false)
  const [confirmDelete, setConfirmDelete] = useState(false)
  const [profiles, setProfiles] = useState(new Map())

  const members = membersBySpace[space] || []
  const group = groups.find((g) => g.uri === space)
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
    <Sheet open={open} onClose={onClose} title={labelsBySpace[space] || shortSpaceLabel(space) || 'Group'}>
      <Section label="Members">
        {members.length === 0 ? (
          <EmptyState bare>
            {isAuthority
              ? 'Nobody else yet. Add people below to let them read and log in this group.'
              : 'The member list is kept by whoever runs this group, and isn’t readable from here.'}
          </EmptyState>
        ) : (
          <List>
            {members.map((m) => {
              const p = profiles.get(m.did) || { did: m.did, handle: '', displayName: '', avatar: '' }
              const name = p.displayName || p.handle || `${m.did.slice(0, 18)}…`
              const self = m.did === session?.did
              return (
                <Row key={m.did} units={2} rowClassName="g-row--pe">
                  <Ident src={p.avatar} name={name} handle={p.handle ? `@${p.handle}` : ''} />
                  {isAuthority && !self && (
                    <Btn size="sm" variant="quiet" onClick={() => kick(m.did)} disabled={working}>
                      Remove
                    </Btn>
                  )}
                  {self && <span className="g-v g-v--q">You</span>}
                </Row>
              )
            })}
          </List>
        )}
      </Section>

      {isAuthority && (
        <Section label="Add people">
          <HandleTypeahead selected={adding} onChange={setAdding} />
          {adding.length > 0 && (
            <Btn className="g-mt-3" block onClick={invite} disabled={working} loading={working}>
              Add {adding.length} {adding.length === 1 ? 'person' : 'people'}
            </Btn>
          )}
        </Section>
      )}

      <Section label="What this means">
        <p className="g-lede">{SPACE_COPY.notEncrypted}</p>
        <p className="g-lede g-mt-3">
          Removing someone closes the door from then on: their app stops being issued credentials for this group.
          It can’t take back anything they already read or synced.
        </p>
      </Section>

      {isAuthority && (
        <Section label="Danger zone">
          <Group>
            <Row
              label={confirmDelete ? 'Tap again to delete this group' : 'Delete group'}
              sub={
                confirmDelete
                  ? 'Members lose access immediately. Records they already synced are beyond recall.'
                  : 'Removes the space and everyone’s access to it'
              }
              tone={confirmDelete ? 'accent' : 'ink'}
              onPress={destroy}
              disabled={busy}
            />
          </Group>
        </Section>
      )}
    </Sheet>
  )
}
