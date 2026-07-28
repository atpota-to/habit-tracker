import { useState, useEffect } from 'react'
import { Send } from 'lucide-react'
import Section from './grain/Section.jsx'
import { Group } from './grain/Row.jsx'
import Toggle from './grain/Toggle.jsx'
import Field from './grain/Field.jsx'
import OptionList from './grain/OptionList.jsx'
import ScrubRow from './grain/ScrubRow.jsx'
import Btn from './grain/Btn.jsx'
import Banner from './grain/Banner.jsx'
import { useTrackers, saveShareConfig, previewTrackerShare, isAutoShareEnabled } from '../state/trackerStore.js'
import { hasConnection } from '../utils/connection.js'
import { substrateOf, goalOf } from '../constants/kinds.js'
import { pushToast } from '../state/toastStore.js'

// Auto-share triggers offered per tracker shape. "cadence" (every N) is
// universal; the event triggers depend on what the substrate + goal can measure.
// Each option states its consequence — that sentence IS the option.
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
  // machinery as number. 'record' is deliberately NOT offered — a Time personal
  // best is a DAY TOTAL, but the store's record detection compares the single
  // just-logged value against the prior per-entry max, which for time would be
  // one session's seconds. Needs store-side day-total plumbing first.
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

// Map a tracker's substrate + goal to its offered trigger set.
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

// One line each: these ride a `.g-sub`, which is a single line inside a 2u row.
const TRIGGER_HELP = {
  cadence: 'On a fixed cadence, as you log',
  goal: 'Once, the moment you reach your goal',
  record: 'When a log beats your all-time best',
  streak: 'At 7 days, 30 days, 100 days…',
}

// Per-tracker "auto cross-post to Bluesky" config, shown in the tracker detail
// sheet's Settings. Opt-in per tracker; connected (auto-tracked) trackers can't
// manual-log so sharing is disabled for them.
//
// GRAIN: rows all the way down. The switch is a row, the triggers are a radio
// group of rows, and the cadence is a scrub along the row with the typed
// fallback every scrub has.
export default function ShareSettings({ tracker }) {
  const { trackers } = useTrackers()
  const cur = trackers.find((t) => t.uri === tracker.uri) || tracker
  const share = cur.value?.share || {}
  const connected = hasConnection(cur)
  const triggers = triggersFor(cur)
  const trigger = share.trigger && triggers.some((t) => t.value === share.trigger) ? share.trigger : 'cadence'

  const [every, setEvery] = useState(String(share.every || 1))
  useEffect(() => {
    setEvery(String(cur.value?.share?.every || 1))
  }, [cur.value?.share?.every])

  const enabled = !!share.enabled
  const globalOff = !isAutoShareEnabled()
  const isLog = substrateOf(cur) === 'list'
  const isProject = substrateOf(cur) === 'project'
  const isTime = substrateOf(cur) === 'time'
  const unitWord = isLog ? 'entries' : isProject ? 'milestones' : isTime ? 'sessions' : 'logs'
  const unitOne = isLog ? 'entry' : isProject ? 'milestone' : isTime ? 'session' : 'log'
  const words = (n) => `${n} ${n === 1 ? unitOne : unitWord}`

  const setEnabled = (on) => {
    saveShareConfig(cur, { ...share, enabled: on, trigger, every: Math.max(1, Number(every) || 1) })
    if (on && globalOff) pushToast('Auto-sharing is paused app-wide. Turn it on in Settings.', 'info', 4000)
  }
  const setTrigger = (t) => saveShareConfig(cur, { ...share, trigger: t })
  const commitEvery = (n) => {
    const clamped = Math.max(1, Math.min(365, Math.floor(Number(n) || 1)))
    setEvery(String(clamped))
    if (enabled) saveShareConfig(cur, { ...share, every: clamped })
  }
  const setIncludeStreak = (v) => saveShareConfig(cur, { ...share, includeStreak: v })

  if (connected) {
    return (
      <Section label="Share to Bluesky">
        <p className="g-lede">
          This tracker auto-tracks from a connected lexicon, so there’s nothing to hand-log. Bluesky accountability
          posts aren’t available here.
        </p>
      </Section>
    )
  }

  return (
    <Section label="Share to Bluesky">
      <div className="g-stack">
        <p className="g-lede">
          Auto-post your progress to Bluesky, with a link back so friends can follow along and join. Your first post
          shows a preview before anything publishes.
        </p>

        <Group>
          <Toggle
            label="Auto-post"
            sub="Publishes to your own Bluesky account"
            checked={enabled}
            onChange={setEnabled}
            onLabel="On"
            offLabel="Off"
          />
        </Group>

        {/* The triggers are on screen once auto-post is on: a summary row that
            unfolded them carried no affordance, and its `.g-sub` was cut. */}
        {enabled && triggers.length > 1 && (
          <Field label="Post when">
            <OptionList
              ariaLabel="Post when"
              value={trigger}
              onChange={setTrigger}
              options={triggers.map((t) => ({ value: t.value, label: t.label, sub: TRIGGER_HELP[t.value] }))}
            />
          </Field>
        )}

        {enabled && trigger === 'cadence' && (
          <ScrubRow
            label="Post every"
            sub={`Drag to change — 1 ${unitOne} posts every time`}
            value={Math.max(1, Number(every) || 1)}
            min={1}
            max={365}
            step={1}
            fine
            top
            format={words}
            parse={(s) => {
              const n = Math.floor(Number(String(s).replace(/[^0-9.-]/g, '')))
              return Number.isFinite(n) ? n : null
            }}
            ariaLabel={`Post every N ${unitWord}`}
            onChange={(n) => setEvery(String(n))}
            onCommit={commitEvery}
          />
        )}

        {enabled && trigger === 'cadence' && !isProject && (
          <Group>
            <Toggle
              label={isLog ? 'Include a text snippet' : 'Include streak / value'}
              sub="Off posts the tracker’s name alone"
              checked={share.includeStreak !== false}
              onChange={setIncludeStreak}
              onLabel="Included"
              offLabel="Name only"
            />
          </Group>
        )}

        {enabled && (
          <>
            <Btn icon={<Send size={16} />} onClick={() => previewTrackerShare(cur)}>
              Preview a post
            </Btn>
            {globalOff && <Banner>Auto-sharing is paused for the whole app (see Settings → Share to Bluesky).</Banner>}
          </>
        )}
      </div>
    </Section>
  )
}
