// Join a challenge (plan P5.4; artboard D14; decision D-3): a sheet on a
// phone, a dialog on desktop, over the challenge.
//
//   - the rule ("Reach 100 km between 1 and 30 November.");
//   - "Count it with": each of your trackers that can count as it is
//     (utils/challenge.js#compatibleTrackers), with why it qualifies; or a
//     new tracker set up like everyone else's (joinChallengeByClone), which
//     can join a check-in so you are asked for it. The default is your
//     tracker when one qualifies, else the copy; the other is one tap away;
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
import { groupRowFor, isSpaceClosed, useSpaces } from '../../state/spaceStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { checkinWords, joinModel, ruleLine } from '../../utils/groups.js'
import { joinPrivacy } from '../../utils/spacesView.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import s from './Challenge.module.css'

export default function JoinSheet({ open, onClose, onJoined, challenge, displayName, color }) {
  const { trackers } = useTrackers()
  const config = useCheckinConfig()
  const v = challenge?.value || {}
  const inSpace = !!spaceOf(challenge)
  // The group it is in, as spaceStore has it (your list, or one opened from a
  // link): a group host's says what joining hands its host, or that anyone
  // reads it once its admins opened it (spacesView.js#joinPrivacy).
  const sp = useSpaces()
  const privacy = joinPrivacy(challenge, inSpace ? groupRowFor(spaceOf(challenge), sp) : null)
  const model = joinModel(challenge, trackers, { spaceOf, checkins: config?.value?.checkins || [] })
  const [choice, setChoice] = useState(model.defaultValue)
  const [ask, setAsk] = useState(true)
  const [busy, setBusy] = useState(false)
  const firstRef = useRef(null)

  // Each time it opens, start on the default (D-3).
  useEffect(() => {
    if (open) {
      setChoice(model.defaultValue)
      setAsk(true)
      setBusy(false)
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open])

  const join = async () => {
    if (busy) return
    setBusy(true)
    try {
      if (choice === 'copy') {
        const tracker = await joinChallengeByClone(challenge, displayName)
        if (!tracker) {
          // Its group closed to you: the store already said why (one
          // message, never a second on top of it).
          if (!(inSpace && isSpaceClosed(spaceOf(challenge)))) pushToast('This challenge can’t be joined with a copy.', 'error')
          return
        }
        // The copy wears the colour the challenge shows, so it looks the same once you're in.
        if (color && color !== 'grey' && !tracker.value?.color) await updateTracker(tracker, { color })
        if (ask && model.checkin && !inSpace) await toggleCheckinTracker(model.checkin.id, tracker.uri)
        pushToast(`You joined ${v.name || 'the challenge'} with a new tracker.`)
      } else {
        const t = model.options.find((o) => o.value === choice)?.tracker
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
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full onClick={join} busy={busy} busyLabel="Joining">
            Join
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        <ChoiceGroup legend="Count it with" value={choice} onChange={setChoice}>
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
          <ChoiceCard ref={model.options.length ? undefined : firstRef} value="copy" title={model.copy.title} description={model.copy.description}>
            {model.checkin && !inSpace && choice === 'copy' && (
              <Checkbox label={checkinWords(model.checkin)} checked={ask} onChange={(e) => setAsk(e.target.checked)} />
            )}
          </ChoiceCard>
        </ChoiceGroup>
        <PrivacyNote kind={privacy.kind} size="md" tone="ink" notEncrypted={privacy.kind === 'space' ? SPACE_COPY.notEncrypted : undefined}>
          {privacy.text}
        </PrivacyNote>
      </div>
    </ResponsiveSheet>
  )
}
