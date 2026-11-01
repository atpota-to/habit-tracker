// Join a challenge (plan P5.4; artboard D14; decision D-3): a sheet on a
// phone, a dialog on desktop, over the challenge.
//
//   - the rule ("Reach 100 km between 1 and 30 November.");
//   - "Count it with": each of your trackers that can count as it is
//     (utils/challenge.js#compatibleTrackers), with why it qualifies; or a
//     new tracker set up like everyone else's (joinChallengeByClone), which
//     can join a check-in so you are asked for it. The default is your
//     tracker when one qualifies, else the copy; the other is one tap away.
//     A copy is made in the challenge's group, so where the store would
//     refuse one there (a group host's group that isn't one you can put new
//     data in: opened to anyone, without this app, or not known yet to be
//     private; spacesView#joinCopyLockOf) it isn't offered, and the line
//     under the choices says why, in the store's own words; with none of
//     yours to count either, nothing can be joined, so only Close;
//   - the one privacy sentence (public, or the group's with the
//     not-encrypted sentence: its members see it, or anyone, in a group
//     host's group opened to anyone);
//   - Cancel and Join. A copy wears the colour the challenge shows (`color`).
//
// Focus moves to the chosen card's radio on open (spec 5). Joining takes
// the page's Join away with the sheet, so `onJoined` runs before it closes
// and the page puts focus on what took Join's place (Challenge.jsx). Joining
// again, after the tracker you joined with is gone, upserts the same
// participant record (its rkey is deterministic).
//
// Writes go through the store's offline-first actions.
import { useEffect, useRef, useState } from 'react'
import { Button, Checkbox, ChoiceCard, ChoiceGroup, PrivacyNote, ResponsiveSheet } from '../../ui'
import { joinChallenge, joinChallengeByClone, spaceOf, toggleCheckinTracker, updateTracker, useCheckinConfig, useTrackers } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { groupOfferWhy, groupRowFor, isSpaceClosed, useSpaces, writableGroups } from '../../state/spaceStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { checkinWords, joinModel, ruleLine } from '../../utils/groups.js'
import { JOIN_NONE_IN_GROUP, joinCopyLockOf, joinPrivacy } from '../../utils/spacesView.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import s from './Challenge.module.css'

export default function JoinSheet({ open, onClose, onJoined, challenge, displayName, color }) {
  const { trackers } = useTrackers()
  const config = useCheckinConfig()
  const v = challenge?.value || {}
  const space = spaceOf(challenge)
  const inSpace = !!space
  // The group it is in, as spaceStore has it (your list, or one opened from a
  // link): a group host's says what joining hands its host, or that anyone
  // reads it once its admins opened it (spacesView.js#joinPrivacy).
  const sp = useSpaces()
  const groupRow = inSpace ? groupRowFor(space, sp) : null
  const privacy = joinPrivacy(challenge, groupRow)
  const model = joinModel(challenge, trackers, { spaceOf, checkins: config?.value?.checkins || [] })
  // Where the store would refuse a new tracker in its group, none is offered (the store's toast is a backstop).
  const copyLock = inSpace ? joinCopyLockOf(challenge, { group: groupRow, writable: writableGroups(sp).some((g) => g.uri === space), closed: isSpaceClosed(space), ...groupOfferWhy(space, sp) }) : null
  const start = copyLock && model.defaultValue === 'copy' ? null : model.defaultValue
  const [choice, setChoice] = useState(start)
  // A copy chosen before its group stopped taking one is no choice; then, or
  // with nothing chosen yet (opened before the group's row came in, which
  // has since lifted the lock), the default as it stands now is the choice,
  // so Join always joins with what the sheet shows checked.
  const picked = (choice === 'copy' && copyLock ? null : choice) ?? start
  const canJoin = model.options.length > 0 || !copyLock
  const [ask, setAsk] = useState(true)
  const [busy, setBusy] = useState(false)
  const firstRef = useRef(null)

  // Each time it opens, start on the default (D-3).
  useEffect(() => {
    if (open) {
      setChoice(start)
      setAsk(true)
      setBusy(false)
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open])

  const join = async () => {
    if (busy || !picked) return
    setBusy(true)
    try {
      if (picked === 'copy') {
        const tracker = await joinChallengeByClone(challenge, displayName)
        if (!tracker) {
          // Its group closed to you, or one that takes no new tracker (the
          // spaces store as it is now, as the store's refusal read it): the
          // store already said why (one message, never a second on top of it).
          const held = inSpace && joinCopyLockOf(challenge, { group: groupRowFor(space), writable: writableGroups().some((g) => g.uri === space), closed: isSpaceClosed(space), ...groupOfferWhy(space) })
          if (!held) pushToast('This challenge can’t be joined with a copy.', 'error')
          return
        }
        // The copy wears the colour the challenge shows, so it looks the same once you're in.
        if (color && color !== 'grey' && !tracker.value?.color) await updateTracker(tracker, { color })
        if (ask && model.checkin && !inSpace) await toggleCheckinTracker(model.checkin.id, tracker.uri)
        pushToast(`You joined ${v.name || 'the challenge'} with a new tracker.`)
      } else {
        const t = model.options.find((o) => o.value === picked)?.tracker
        if (!t) return
        const res = await joinChallenge({ challengeUri: challenge.uri, trackerUri: t.uri, substrate: v.substrate, joinedVia: 'bind', displayName })
        if (!res) return
        pushToast(`You joined ${v.name || 'the challenge'}. ${t.value?.name || 'Your tracker'} counts for it.`)
      }
      onJoined?.()
      onClose?.()
    } finally {
      setBusy(false)
    }
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={`Join ${v.name || 'this challenge'}`}
      description={`${ruleLine(v)}.`}
      initialFocus={firstRef}
      showClose={false}
      footer={
        canJoin ? (
          <>
            <Button variant="secondary" onClick={onClose}>
              Cancel
            </Button>
            <Button full onClick={join} busy={busy} busyLabel="Joining">
              Join
            </Button>
          </>
        ) : (
          <Button variant="secondary" full onClick={onClose}>
            Close
          </Button>
        )
      }
    >
      <div className={s.sheetBody}>
        {canJoin && (
          <ChoiceGroup legend="Count it with" value={picked} onChange={setChoice}>
            {model.options.map((o, i) => (
              <ChoiceCard
                key={o.value}
                ref={i === 0 ? firstRef : undefined}
                value={o.value}
                title={o.title}
                description={o.description}
                color={colorIdOf(o.tracker)}
                icon={<TrackerGlyph tracker={o.tracker} size={13} />}
              />
            ))}
            {!copyLock && (
              <ChoiceCard ref={model.options.length ? undefined : firstRef} value="copy" title={model.copy.title} description={model.copy.description}>
                {model.checkin && !inSpace && picked === 'copy' && (
                  <Checkbox label={checkinWords(model.checkin)} checked={ask} onChange={(e) => setAsk(e.target.checked)} />
                )}
              </ChoiceCard>
            )}
          </ChoiceGroup>
        )}
        {copyLock && <p className={s.note}>{canJoin ? copyLock.line : `${copyLock.line} ${JOIN_NONE_IN_GROUP}`}</p>}
        {/* What joining shows, and to whom: only where you can join. */}
        {canJoin && (
          <PrivacyNote kind={privacy.kind} size="md" tone="ink" notEncrypted={privacy.kind === 'space' ? SPACE_COPY.notEncrypted : undefined}>
            {privacy.text}
          </PrivacyNote>
        )}
      </div>
    </ResponsiveSheet>
  )
}
