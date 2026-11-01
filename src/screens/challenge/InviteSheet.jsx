// Invite people to a challenge (plan P5.4, P6.10, decision D-24): what it
// does follows `mode` (utils/groups.js#inviteMode):
//   - 'public': find them on Bluesky by name or handle, then the Bluesky
//     post that mentions them (utils/shareText.js#challengeInvitePayload,
//     handed to the composer: openBskyCompose). If you made the challenge and
//     it is invite only, they join its allowlist too (an open challenge stays
//     open);
//   - 'add': a group this app made, and you made it: they are added to the
//     group (spaceStore#addMember). Nothing is posted: a post would name the
//     group in public. Adding someone doesn't tell them, so the sheet says so
//     (SPACE_COPY.inviteSend) and, once they're added, the toast offers Copy
//     invite link;
//   - 'link': a group this app made that someone else did: only its owner
//     adds people, so the sheet copies the group's link, for the people its
//     owner has added (a group host's group never opens this sheet: its
//     admins run it on its own site).
// Adding and posting need a connection (offline the people picker says so,
// and the button stays in reach and says why when pressed). With nobody
// picked yet the button stays in reach too, aria-disabled and described by
// why ("Pick someone to invite first."); a press takes you to the search. An
// invite-only challenge someone else made counts only the people its maker
// invites, so the sheet says the people you mention can't count unless the
// maker adds them.
//
// Focus moves to the search field on open, except on a touch screen, where a
// field focused on open is blurred (utils/mobileAutofocus.js, so the keyboard
// doesn't jump up): there the sheet's panel takes focus.
import { useEffect, useId, useRef, useState } from 'react'
import { Button, PrivacyNote, ResponsiveSheet } from '../../ui'
import { groupPagePath } from '../../app/nav.js'
import { spaceOf, updateChallenge } from '../../state/trackerStore.js'
import { addMember } from '../../state/spaceStore.js'
import { openBskyCompose } from '../../state/uiStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useSync } from '../../state/syncStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { challengeInvitePayload } from '../../utils/shareText.js'
import { isTouchDevice } from '../../utils/device.js'
import { groupDoneWords } from '../../utils/spacesView.js'
import PeoplePicker from '../groups/PeoplePicker.jsx'
import { copyLink } from '../friends/share.js'
import s from './Challenge.module.css'

const personName = (p) => p?.displayName || (p?.handle ? `@${p.handle}` : 'them')

export default function InviteSheet({ open, onClose, challenge, session, mine = false, mode = 'public' }) {
  const v = challenge?.value || {}
  const space = spaceOf(challenge)
  const add = !!space && mode === 'add'
  const link = !!space && mode === 'link'
  const allow = Array.isArray(v.allowlist) ? v.allowlist : []
  // Invite only, and not yours to add to: a mention can't put them on the board.
  const closed = !space && !mine && allow.length > 0
  const [touch] = useState(() => isTouchDevice())
  const { online } = useSync()
  const [people, setPeople] = useState([])
  const [busy, setBusy] = useState(false)
  const searchRef = useRef(null)
  const whyId = useId()
  const nobody = !people.length
  const groupLink = space ? `${window.location.origin}${groupPagePath(space)}` : ''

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
      if (add) {
        let added = 0
        for (const p of people) if (await addMember(space, p.did)) added++
        if (added) {
          pushToast(groupDoneWords('added', { name: 'the group', count: added, who: personName(people[0]) }), 'success', 6000, {
            label: 'Copy invite link',
            onAction: () => copyLink(groupLink, 'Invite link'),
          })
        }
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

  // Someone else's group: only its owner adds people; its link is all there is to pass on.
  if (link) {
    return (
      <ResponsiveSheet
        open={open}
        onClose={onClose}
        title="Invite people to the group"
        description="Only the person who made the group can add people. Someone they’ve added joins from its link."
        footer={
          <>
            <Button variant="secondary" onClick={onClose}>
              Cancel
            </Button>
            <Button
              full
              onClick={async () => {
                if (await copyLink(groupLink, 'Invite link')) onClose?.()
              }}
            >
              Copy invite link
            </Button>
          </>
        }
      >
        <div className={s.sheetBody}>
          <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted}>
            {SPACE_COPY.ownGroupLead}
          </PrivacyNote>
        </div>
      </ResponsiveSheet>
    )
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={add ? 'Add people to the group' : `Invite people to ${v.name || 'this challenge'}`}
      description={
        add
          ? SPACE_COPY.inviteSend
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
                ? () => pushToast(add ? 'Adding people needs a connection.' : 'Sharing to Bluesky needs a connection.', 'info')
                : nobody
                  ? () => searchRef.current?.focus()
                  : send
            }
            busy={busy}
            busyLabel={add ? 'Adding' : 'Opening the post'}
            // Offline, or with nobody picked, it stays in reach and says why it can't (architecture rule 8).
            aria-disabled={!online || nobody || undefined}
            aria-describedby={online && nobody ? whyId : undefined}
          >
            {add ? 'Add them' : 'Write the post'}
          </Button>
          <span id={whyId} hidden>
            {add ? 'Pick someone to add first.' : 'Pick someone to invite first.'}
          </span>
        </>
      }
    >
      <div className={s.sheetBody}>
        <PeoplePicker value={people} onChange={setPeople} label={add ? 'Who to add' : 'Who to invite'} verb={add ? 'Add' : 'Invite'} inputRef={searchRef} />
        {add ? (
          <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted}>
            {SPACE_COPY.ownGroupLead}
          </PrivacyNote>
        ) : (
          <PrivacyNote kind="public">The post is public on Bluesky, like any post.</PrivacyNote>
        )}
      </div>
    </ResponsiveSheet>
  )
}
