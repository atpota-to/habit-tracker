import { useEffect, useState } from 'react'
import { Section } from './mt/Row.jsx'
import Words from './mt/Words.jsx'
import Btn from './mt/Btn.jsx'
import { Field, TextInput } from './mt/Field.jsx'
import {
  useTrackers,
  saveShareConfig,
  previewTrackerShare,
  isAutoShareEnabled,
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
 * MULTITRACK: on/off is a pair of WORDS, the cadence is a short run of figures
 * with a typed fallback, the trigger is words, and the message is a plain
 * input. There is no switch and no stepper (§J).
 */
const TRIGGERS = {
  streak: [
    { value: 'cadence', label: 'Every N logs' },
    { value: 'streak', label: 'Streak milestones' },
  ],
  reach: [
    { value: 'cadence', label: 'Every N logs' },
    { value: 'goal', label: 'Hit the goal' },
    { value: 'record', label: 'New record' },
  ],
  number: [{ value: 'cadence', label: 'Every N logs' }],
  list: [{ value: 'cadence', label: 'Every N entries' }],
  project: [
    { value: 'cadence', label: 'Every milestone' },
    { value: 'goal', label: 'When complete' },
  ],
  // Time sessions: cadence counts sessions; streak/goal ride the same derived
  // machinery as number. 'record' is deliberately NOT offered — a time
  // personal best is a DAY TOTAL, and the store's record detection compares
  // one just-logged value against the prior per-entry max.
  time: [{ value: 'cadence', label: 'Every N sessions' }],
  timeStreak: [
    { value: 'cadence', label: 'Every N sessions' },
    { value: 'streak', label: 'Streak milestones' },
  ],
  timeReach: [
    { value: 'cadence', label: 'Every N sessions' },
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
  cadence: 'On a fixed cadence, as you log.',
  goal: 'Once, the moment you reach the goal.',
  record: 'When a log beats your all-time best.',
  streak: 'At 7 days, 30 days, 100 days…',
}

const EVERY_STEPS = [1, 3, 7, 30]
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

  const everyOptions = [
    ...EVERY_STEPS.map((n) => ({ id: String(n), label: String(n) })),
    ...(EVERY_STEPS.includes(everyN) ? [] : [{ id: String(everyN), label: String(everyN) }]),
  ]

  return (
    <Section label="Sharing" note="posts to your own Bluesky">
      <Field
        k="Auto-post"
        as="div"
        note={`Publishes to your own Bluesky account with a link back, so people can follow along.${
          globalOff ? ' Auto-sharing is paused for the whole app right now, so nothing will publish.' : ''
        } The first post per track opens a preview before anything goes out.`}
        top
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
        <>
          <Field k="Every" as="div" top note={`Posts once every ${everyN} ${everyN === 1 ? unitOne : unitMany}.`}>
            <Words
              ariaLabel={`Post every N ${unitMany}`}
              value={String(everyN)}
              onChange={(id) => commitEvery(id)}
              options={everyOptions}
            />
          </Field>
          <Field k="Or type one">
            <TextInput
              value={every}
              inputMode="numeric"
              label={`Post every how many ${unitMany}`}
              onChange={setEvery}
              onBlur={() => commitEvery(every)}
              onKeyDown={(e) => {
                if (e.key === 'Enter') {
                  e.preventDefault()
                  commitEvery(every)
                }
              }}
              placeholder="1"
            />
          </Field>
        </>
      ) : null}

      {enabled && trigger === 'cadence' && substrate !== 'project' ? (
        <Field
          k="Include"
          as="div"
          top
          note="Off posts the track's name alone, with no figure and no streak."
        >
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
        <>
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
          <div className="mt-mt-3">
            <Btn variant="line" onClick={() => previewTrackerShare(cur)}>
              Preview a post
            </Btn>
          </div>
        </>
      ) : null}
    </Section>
  )
}
