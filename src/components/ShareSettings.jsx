import { useState, useEffect } from 'react'
import { Share2, Send } from 'lucide-react'
import Segmented from './Segmented.jsx'
import { useTrackers, saveShareConfig, previewTrackerShare, isAutoShareEnabled } from '../state/trackerStore.js'
import { hasConnection } from '../utils/connection.js'
import { substrateOf, goalOf } from '../constants/kinds.js'
import { pushToast } from '../state/toastStore.js'

// Auto-share triggers offered per tracker shape. "cadence" (every N) is
// universal; the event triggers depend on what the substrate + goal can measure.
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

const TRIGGER_HELP = {
  cadence: 'Posts on a fixed cadence as you log.',
  goal: 'Posts once, the moment you reach your goal.',
  record: 'Posts when a log beats your all-time best.',
  streak: 'Posts when you hit a streak milestone (7, 30, 100 days…).',
}

// Per-tracker "auto cross-post to Bluesky" config, shown in the tracker detail
// sheet's Settings. Opt-in per tracker; connected (auto-tracked) trackers can't
// manual-log so sharing is disabled for them.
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

  const setEnabled = (on) => {
    saveShareConfig(cur, { ...share, enabled: on, trigger, every: Math.max(1, Number(every) || 1) })
    if (on && globalOff) pushToast('Auto-sharing is paused app-wide — turn it on in Settings', 'info', 4000)
  }
  const setTrigger = (t) => saveShareConfig(cur, { ...share, trigger: t })
  const commitEvery = () => {
    const n = Math.max(1, Math.min(365, Math.floor(Number(every) || 1)))
    setEvery(String(n))
    if (enabled) saveShareConfig(cur, { ...share, every: n })
  }
  const setIncludeStreak = (v) => saveShareConfig(cur, { ...share, includeStreak: v })

  return (
    <div className="card stack">
      <div className="row" style={{ gap: 8 }}>
        <Share2 size={16} className="muted" />
        <div className="sec-label">Share to Bluesky</div>
      </div>

      {connected ? (
        <p className="tiny muted">
          This tracker auto-tracks from a connected lexicon, so there’s nothing to hand-log — Bluesky accountability
          posts aren’t available here.
        </p>
      ) : (
        <>
          <p className="tiny muted" style={{ marginTop: -4 }}>
            Auto-post your progress to your Bluesky account for public accountability, with a link back so friends can
            follow along (and join). Your first post shows a preview before anything is published.
          </p>

          <div className="field">
            <Segmented
              value={enabled ? 'on' : 'off'}
              onChange={(v) => setEnabled(v === 'on')}
              options={[
                { value: 'off', label: 'Off' },
                { value: 'on', label: 'Auto-post' },
              ]}
            />
          </div>

          {enabled && (
            <>
              {triggers.length > 1 && (
                <div className="field">
                  <label>Post when</label>
                  <Segmented value={trigger} onChange={setTrigger} options={triggers} />
                  <p className="tiny muted">{TRIGGER_HELP[trigger]}</p>
                </div>
              )}

              {trigger === 'cadence' && (
                <div className="field">
                  <label>Post every</label>
                  <div className="row" style={{ gap: 8, alignItems: 'center' }}>
                    <input
                      className="input tnum"
                      type="number"
                      min="1"
                      max="365"
                      style={{ width: 90 }}
                      value={every}
                      onChange={(e) => setEvery(e.target.value)}
                      onBlur={commitEvery}
                    />
                    <span className="small muted">{unitWord} (1 = every time)</span>
                  </div>
                </div>
              )}

              {trigger === 'cadence' && !isProject && (
                <div className="field">
                  <label>{isLog ? 'Include a text snippet' : 'Include streak / value'}</label>
                  <Segmented
                    value={share.includeStreak === false ? 'no' : 'yes'}
                    onChange={(v) => setIncludeStreak(v === 'yes')}
                    options={[
                      { value: 'yes', label: 'Yes' },
                      { value: 'no', label: 'Just the name' },
                    ]}
                  />
                </div>
              )}

              <button className="btn" onClick={() => previewTrackerShare(cur)}>
                <Send size={16} /> Preview a post
              </button>
              {globalOff && (
                <p className="tiny muted">Note: auto-sharing is currently paused for the whole app (see Settings → Share to Bluesky).</p>
              )}
            </>
          )}
        </>
      )}
    </div>
  )
}
