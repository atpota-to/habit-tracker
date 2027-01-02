// Join a challenge (plan P5.4; artboard D14; decision D-3): a sheet on a
// phone, a dialog on desktop, over the challenge.
//
//   - the rule ("Reach 100 km between 1 and 30 November.");
//   - "Count it with": each of your trackers that can count as it is
//     (utils/challenge.js#compatibleTrackers), with why it qualifies; or a
//     new tracker set up like everyone else's (joinChallengeByClone), which
//     can join a check-in so you are asked for it. The default is your
//     tracker when one qualifies, else the copy; the other is one tap away.
//     A yes or no won on days takes any other tracker of yours too, in one
//     card that lists them (D-67, DayTrackers.jsx);
//   - the one privacy sentence (public, or the group's with the
//     not-encrypted sentence);
//   - Cancel and Join. A copy wears the colour the challenge shows (`color`).
//
// Focus moves to the chosen card's radio on open (spec 5). Joining takes
// the page's Join away with the sheet, so `onJoined` runs before it closes
// and the page puts focus on what took Join's place (Challenge.jsx). Joining
// again, after the tracker you joined with is gone, upserts the same
// participant record (its rkey is deterministic).
//
// With `current` (the tracker you count it with now) it is More's Count it
// with another tracker instead (D-57): your others that can, no new one, and
// Save writes the same participant record again with the one picked.
//
// Writes go through the store's offline-first actions.
import { useEffect, useRef, useState } from 'react'
import { Button, Checkbox, ChoiceCard, ChoiceGroup, PrivacyNote, ResponsiveSheet } from '../../ui'
import { joinChallenge, joinChallengeByClone, spaceOf, toggleCheckinTracker, updateTracker, useCheckinConfig, useTrackers } from '../../state/trackerStore.js'
import { useAuth } from '../../hooks/useAuth.js'
import { pushToast } from '../../state/toastStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useSpaceKind } from '../../hooks/useSpaceKind.js'
import { cardOf, checkinWords, joinModel, joinSentence, periodRule, pickOn, pickedTracker, ruleLine } from '../../utils/groups.js'
import { challengeOwner, trackersFullWords } from '../../utils/limits.js'
import { substrateOf } from '../../constants/kinds.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import DayTrackers from './DayTrackers.jsx'
import s from './Challenge.module.css'

export default function JoinSheet({ open, onClose, onJoined, challenge, displayName, color, current = null }) {
  const { trackers, room } = useTrackers()
  const { session } = useAuth()
  const config = useCheckinConfig()
  const v = challenge?.value || {}
  const inSpace = !!spaceOf(challenge)
  const kindOf = useSpaceKind()
  // A copy for your own challenge needs room under the free limit; for someone
  // else's it is outside it (D-43).
  const full = room.trackers === 0 && challengeOwner(challenge?.uri) === session?.did
  const model = joinModel(challenge, trackers, { spaceOf, checkins: config?.value?.checkins || [], kind: kindOf(spaceOf(challenge)) })
  const start = current || model.defaultValue
  const [choice, setChoice] = useState(start)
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
    if (busy || (choice === 'copy' && full)) return
    if (current && choice === current) {
      onClose?.()
      return
    }
    setBusy(true)
    try {
      if (choice === 'copy') {
        const tracker = await joinChallengeByClone(challenge, displayName)
        if (!tracker) {
          pushToast('This challenge can’t be joined with a copy.', 'error')
          return
        }
        // The copy wears the colour the challenge shows, so it looks the same once you're in.
        if (color && color !== 'grey' && !tracker.value?.color) await updateTracker(tracker, { color })
        if (ask && model.checkin && !inSpace) await toggleCheckinTracker(model.checkin.id, tracker.uri)
        pushToast(`You joined ${v.name || 'the challenge'} with a new tracker.`)
      } else {
        const t = pickedTracker(model.options, choice)
        if (!t) return
        const res = await joinChallenge({ challengeUri: challenge.uri, trackerUri: t.uri, substrate: substrateOf(t), joinedVia: 'bind', displayName })
        if (!res) return
        const counts = `${t.value?.name || 'Your tracker'} counts for`
        pushToast(current ? `${counts} ${v.name || 'the challenge'} now.` : `You joined ${v.name || 'the challenge'}. ${counts} it.`)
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
      title={current ? 'Count it with another tracker' : `Join ${v.name || 'this challenge'}`}
      description={[`${ruleLine(v)}.`, periodRule(v)].filter(Boolean).join(' ')}
      initialFocus={firstRef}
      showClose={false}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full onClick={join} busy={busy} busyLabel={current ? 'Saving' : 'Joining'} disabled={choice === 'copy' && full}>
            {current ? 'Save' : 'Join'}
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        <ChoiceGroup legend="Count it with" hideLegend={!!current} value={cardOf(model.options, choice)} onChange={(card) => setChoice(pickOn(model.options, card))}>
          {model.options.map((o, i) => (
            <ChoiceCard
              key={o.value}
              ref={i === 0 ? firstRef : undefined}
              value={o.value}
              title={o.title}
              description={o.description}
              color={o.tracker ? colorIdOf(o.tracker) : undefined}
              icon={o.tracker ? <TrackerGlyph tracker={o.tracker} size={13} /> : undefined}
            >
              {o.others && cardOf(model.options, choice) === o.value && <DayTrackers option={o} value={choice} onChange={setChoice} />}
            </ChoiceCard>
          ))}
          {!current && (
            <ChoiceCard ref={model.options.length ? undefined : firstRef} value="copy" title={model.copy.title} description={full ? trackersFullWords(room) : model.copy.description} disabled={full}>
              {model.checkin && !full && !inSpace && choice === 'copy' && (
                <Checkbox label={checkinWords(model.checkin)} checked={ask} onChange={(e) => setAsk(e.target.checked)} />
              )}
            </ChoiceCard>
          )}
        </ChoiceGroup>
        {current ? null : inSpace ? (
          <PrivacyNote kind="space" size="md" tone="ink" notEncrypted={SPACE_COPY.notEncrypted}>
            {joinSentence(challenge)}
          </PrivacyNote>
        ) : (
          <PrivacyNote kind="public" size="md" tone="ink">
            {joinSentence(challenge)}
          </PrivacyNote>
        )}
      </div>
    </ResponsiveSheet>
  )
}
