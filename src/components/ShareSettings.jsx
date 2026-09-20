import { useEffect, useState } from 'react'
import { Section } from './mt/Row.jsx'
import Words from './mt/Words.jsx'
import Btn from './mt/Btn.jsx'
import Scrub from './mt/Scrub.jsx'
import { Field, TextInput } from './mt/Field.jsx'
import {
  useTrackers,
  saveShareConfig,
  previewTrackerShare,
  isAutoShareEnabled,
  spaceOf,
} from '../state/trackerStore.js'
import { hasConnection } from '../utils/connection.js'
import { substrateOf, goalOf } from '../constants/kinds.js'
import { pushToast } from '../state/toastStore.js'

/**
 * Auto cross-post this track's logs to your own Bluesky.
 *
 * Opt-in per track. The triggers a track can offer depend on what its
 * substrate and goal can measure; a connected (auto-tracked) track has nothing
 * hand-logged to announce, so it says so instead.
 *
 * MULTITRACK: on/off is a pair of WORDS, the trigger is words, the cadence is
 * a `Scrub` (drag along the row or tap it and type — one control, not a run of
 * figures with a spare input beside it), and the message is a plain input.
 * There is no switch and no stepper (§J).
 */
const TRIGGERS = {
  streak: [
    { value: 'cadence', label: 'As you log' },
    { value: 'streak', label: 'Streak milestones' },
  ],
  reach: [
    { value: 'cadence', label: 'As you log' },
    { value: 'goal', label: 'Hit the goal' },
    { value: 'record', label: 'New record' },
  ],
  number: [{ value: 'cadence', label: 'As you log' }],
  list: [{ value: 'cadence', label: 'As you write' }],
  project: [
    { value: 'cadence', label: 'Every milestone' },
    { value: 'goal', label: 'When complete' },
  ],
  // Time sessions: cadence counts sessions; streak/goal ride the same derived
  // machinery as number. 'record' is deliberately NOT offered — a time
  // personal best is a DAY TOTAL, and the store's record detection compares
  // one just-logged value against the prior per-entry max.
  time: [{ value: 'cadence', label: 'As you record' }],
  timeStreak: [
    { value: 'cadence', label: 'As you record' },
    { value: 'streak', label: 'Streak milestones' },
  ],
  timeReach: [
    { value: 'cadence', label: 'As you record' },
    { value: 'goal', label: 'Hit the goal' },
  ],
}

function triggersFor(tracker) {
  const substrate = substrateOf(tracker)
  if (substrate === 'project') return TRIGGERS.project
  if (substrate === 'list' || substrate === 'dataset') return TRIGGERS.list
  const gt = goalOf(tracker)?.type
  if (substrate === 'time') {
    if (gt === 'streak') return TRIGGERS.timeStreak
    if (gt === 'reach') return TRIGGERS.timeReach
    return TRIGGERS.time
  }
  if (gt === 'streak') return TRIGGERS.streak
  if (gt === 'reach') return TRIGGERS.reach
  return TRIGGERS.number
}

const TRIGGER_HELP = {
  cadence: 'On the cadence set below.',
  goal: 'Once, the moment you reach the goal.',
  record: 'When a log beats your all-time best.',
  streak: 'At 7 days, 30 days, 100 days…',
}

const ONOFF = [
  { id: 'off', label: 'Off' },
  { id: 'on', label: 'On' },
]

export default function ShareSettings({ tracker }) {
  const { trackers } = useTrackers()
  const cur = trackers.find((t) => t.uri === tracker.uri) || tracker
  const share = cur.value?.share || {}
  const connected = hasConnection(cur)
  const triggers = triggersFor(cur)
  const trigger = share.trigger && triggers.some((t) => t.value === share.trigger) ? share.trigger : 'cadence'

  const [every, setEvery] = useState(String(share.every || 1))
  const [message, setMessage] = useState(share.message || '')
  useEffect(() => {
    setEvery(String(cur.value?.share?.every || 1))
  }, [cur.value?.share?.every])
  useEffect(() => {
    setMessage(cur.value?.share?.message || '')
  }, [cur.value?.share?.message])

  const enabled = !!share.enabled
  const globalOff = !isAutoShareEnabled()
  const substrate = substrateOf(cur)
  const unitOne =
    substrate === 'list' ? 'entry' : substrate === 'project' ? 'milestone' : substrate === 'time' ? 'session' : 'log'
  const unitMany =
    substrate === 'list' ? 'entries' : substrate === 'project' ? 'milestones' : substrate === 'time' ? 'sessions' : 'logs'

  const everyN = Math.max(1, Math.min(365, Math.floor(Number(every) || 1)))

  const setEnabled = (id) => {
    const on = id === 'on'
    saveShareConfig(cur, { ...share, enabled: on, trigger, every: everyN })
    if (on && globalOff) pushToast('Auto-sharing is paused for the whole app. Turn it on in Settings.', 'info', 4000)
  }
  const setTrigger = (t) => saveShareConfig(cur, { ...share, trigger: t })
  const commitEvery = (n) => {
    const clamped = Math.max(1, Math.min(365, Math.floor(Number(n) || 1)))
    setEvery(String(clamped))
    saveShareConfig(cur, { ...share, every: clamped })
  }
  const commitMessage = () => {
    const next = message.trim()
    if ((cur.value?.share?.message || '') === next) return
    saveShareConfig(cur, { ...share, message: next || undefined })
  }

  // A track saved in a permissioned space never auto-posts: `maybeAutoShare`
  // stops on it in the store, and a post is a PUBLIC record that would link to
  // one nobody outside the space can open. Rule 5 says print the reason rather
  // than offer a control that does nothing (docs/SPACES.md, the leak rule).
  if (spaceOf(cur)) {
    return (
      <Section label="Sharing" note="posts to your own Bluesky">
        <p className="mt-copy mt-dim">
          This track is saved in a space, so it is never posted to Bluesky. An accountability post is public and
          would link to a record nobody outside the space can open.
        </p>
      </Section>
    )
  }

  if (connected) {
    return (
      <Section label="Sharing" note="posts to your own Bluesky">
        <p className="mt-copy mt-dim">
          This track reads from a connected collection, so there is nothing hand-logged to announce. Accountability
          posts are not offered here.
        </p>
      </Section>
    )
  }

  return (
    <Section label="Sharing" note="posts to your own Bluesky">
      <div className="mt-group mt-tset-group">
        <Field
          k="Auto-post"
          as="div"
          top
          note={`Publishes to your own Bluesky account with a link back, so people can follow along.${
            globalOff ? ' Auto-sharing is paused for the whole app right now, so nothing will publish.' : ''
          } The first post per track opens a preview before anything goes out.`}
        >
          <Words ariaLabel="Auto-post" value={enabled ? 'on' : 'off'} onChange={setEnabled} options={ONOFF} />
        </Field>

        {enabled && triggers.length > 1 ? (
          <Field k="Post when" as="div" top note={TRIGGER_HELP[trigger]}>
            <Words
              ariaLabel="Post when"
              value={trigger}
              onChange={setTrigger}
              options={triggers.map((t) => ({ id: t.value, label: t.label }))}
            />
          </Field>
        ) : null}

        {enabled && trigger === 'cadence' ? (
          <Field k="Every" as="div" note={`Posts once every ${everyN} ${everyN === 1 ? unitOne : unitMany}.`}>
            <Scrub
              value={everyN}
              min={1}
              max={60}
              step={1}
              tape={cur}
              format={(n) => `${n} ${n === 1 ? unitOne : unitMany}`}
              parse={(t) => {
                const n = Math.floor(Number(String(t).replace(/[^0-9]/g, '')))
                return Number.isFinite(n) && n > 0 ? Math.min(365, n) : null
              }}
              hint="drag or type"
              ariaLabel={`Post every how many ${unitMany}`}
              onChange={(n) => setEvery(String(n))}
              onCommit={commitEvery}
            />
          </Field>
        ) : null}

        {enabled && trigger === 'cadence' && substrate !== 'project' ? (
          <Field k="Include" as="div" top note="Off posts the track's name alone, with no figure and no streak.">
            <Words
              ariaLabel="What the post says"
              value={share.includeStreak === false ? 'name' : 'full'}
              onChange={(id) => saveShareConfig(cur, { ...share, includeStreak: id === 'full' })}
              options={[
                { id: 'full', label: substrate === 'list' ? 'A snippet' : 'The figure' },
                { id: 'name', label: 'Name only' },
              ]}
            />
          </Field>
        ) : null}

        {enabled ? (
          <Field k="Message" note="Optional. Written above the link in every post from this track.">
            <TextInput
              value={message}
              onChange={setMessage}
              onBlur={commitMessage}
              onKeyDown={(e) => {
                if (e.key === 'Enter') {
                  e.preventDefault()
                  commitMessage()
                }
              }}
              label="Message"
              maxLength={200}
              placeholder="Still going."
            />
          </Field>
        ) : null}
      </div>

      {enabled ? (
        <div className="mt-mt-3">
          <Btn variant="line" onClick={() => previewTrackerShare(cur)}>
            Preview a post
          </Btn>
        </div>
      ) : null}
    </Section>
  )
}
