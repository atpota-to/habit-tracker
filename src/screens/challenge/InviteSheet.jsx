// Invite people to a challenge (plan P5.4, P6.10): find them on Bluesky by
// name or handle, then
//   - a public challenge: the Bluesky post that mentions them
//     (utils/shareText.js#challengeInvitePayload, handed to the composer:
//     openBskyCompose). If you made the challenge and it is invite only, they
//     join its allowlist too (an open challenge stays open);
//   - a private group's challenge (you made the group): they become members
//     of the group's space (spaceStore#addMember). Nothing is posted: a post
//     would name the group in public.
// A public one has another way in beside it: the Invite sheet, for a link to
// send anyone (D-77).
// Both need a connection (offline the people picker says so, and the
// button stays in reach and says why when pressed). With nobody picked yet
// the button stays in reach too, aria-disabled and described by why
// ("Pick someone to invite first."); a press takes you to the search. An
// invite-only challenge someone else made counts
// only the people its maker invites, so the sheet says the people you
// mention can't count unless the maker adds them.
//
// Focus moves to the search field on open, except on a touch screen, where a
// field focused on open is blurred (utils/mobileAutofocus.js, so the keyboard
// doesn't jump up): there the sheet's panel takes focus.
import { useEffect, useId, useRef, useState } from 'react'
import { Button, Icons, ListRow, PrivacyNote, ResponsiveSheet, RowIcon } from '../../ui'
import { spaceOf, updateChallenge } from '../../state/trackerStore.js'
import { addMember } from '../../state/spaceStore.js'
import { openInvite } from '../../app/overlays.js'
import { openBskyCompose } from '../../state/uiStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useOnline } from '../../state/syncStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { challengeTarget } from '../../utils/inviteTargets.js'
import { challengeInvitePayload } from '../../utils/shareText.js'
import { isTouchDevice } from '../../utils/device.js'
import PeoplePicker from '../groups/PeoplePicker.jsx'
import s from './Challenge.module.css'

export default function InviteSheet({ open, onClose, challenge, session, mine = false }) {
  const v = challenge?.value || {}
  const space = spaceOf(challenge)
  const allow = Array.isArray(v.allowlist) ? v.allowlist : []
  // Invite only, and not yours to add to: a mention can't put them on the board.
  const closed = !space && !mine && allow.length > 0
  const [touch] = useState(() => isTouchDevice())
  const online = useOnline()
  const [people, setPeople] = useState([])
  const [busy, setBusy] = useState(false)
  const searchRef = useRef(null)
  const whyId = useId()
  const nobody = !people.length

  useEffect(() => {
    if (open) {
      setPeople([])
      setBusy(false)
    }
  }, [open])

  const send = async () => {
    if (busy || !people.length) return
    setBusy(true)
    try {
      if (space) {
        let added = 0
        for (const p of people) if (await addMember(space, p.did)) added++
        if (added) pushToast(`${added === 1 ? `${people[0].displayName || `@${people[0].handle}`} is` : `${added} people are`} in the group now.`)
        onClose?.()
        return
      }
      const allow = Array.isArray(v.allowlist) ? v.allowlist : []
      if (mine && allow.length) {
        const next = [...new Set([...allow, ...people.map((p) => p.did)])]
        if (next.length !== allow.length) await updateChallenge(challenge, { allowlist: next })
      }
      onClose?.()
      openBskyCompose(challengeInvitePayload({ challenge, mentions: people, session }))
    } finally {
      setBusy(false)
    }
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={space ? 'Add people to the group' : `Invite people to ${v.name || 'this challenge'}`}
      description={
        space
          ? 'They can see the group’s challenges and join them.'
          : closed
            ? 'Mention them in a post on Bluesky with a link to it. It counts only the people its maker invites, so they can’t count unless its maker adds them.'
            : 'Mention them in a post on Bluesky with a link to the challenge.'
      }
      initialFocus={touch ? undefined : searchRef}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button
            full
            onClick={
              !online
                ? () => pushToast(space ? 'Adding people needs a connection.' : 'Sharing to Bluesky needs a connection.', 'info')
                : nobody
                  ? () => searchRef.current?.focus()
                  : send
            }
            busy={busy}
            busyLabel={space ? 'Adding' : 'Opening the post'}
            // Offline, or with nobody picked, it stays in reach and says why it can't (architecture rule 8).
            aria-disabled={!online || nobody || undefined}
            aria-describedby={online && nobody ? whyId : undefined}
          >
            {space ? 'Add them' : 'Write the post'}
          </Button>
          <span id={whyId} hidden>
            {space ? 'Pick someone to add first.' : 'Pick someone to invite first.'}
          </span>
        </>
      }
    >
      <div className={s.sheetBody}>
        <PeoplePicker value={people} onChange={setPeople} label={space ? 'Who to add' : 'Who to invite'} verb={space ? 'Add' : 'Invite'} inputRef={searchRef} />
        {space ? (
          <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted}>
            Members can open the group and everything in it.
          </PrivacyNote>
        ) : (
          <>
            <PrivacyNote kind="public">The post is public on Bluesky, like any post.</PrivacyNote>
            <ListRow
              as="div"
              variant="card"
              title="Send a link instead"
              subtitle="To anyone, on Bluesky or not"
              leading={<RowIcon icon={<Icons.share size={20} />} />}
              aria-haspopup="dialog"
              onClick={() => {
                onClose?.()
                openInvite(challengeTarget(challenge))
              }}
            />
          </>
        )}
      </div>
    </ResponsiveSheet>
  )
}
