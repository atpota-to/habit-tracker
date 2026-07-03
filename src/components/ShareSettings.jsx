import { useState, useEffect } from 'react'
import { Share2, Send } from 'lucide-react'
import Segmented from './Segmented.jsx'
import { useTrackers, saveShareConfig, previewTrackerShare, isAutoShareEnabled } from '../state/trackerStore.js'
import { hasConnection } from '../utils/connection.js'
import { pushToast } from '../state/toastStore.js'

// Per-tracker "auto cross-post to Bluesky" config, shown in the tracker detail
// sheet's Settings. Opt-in per tracker: enabling it makes each Nth new log
// publish an accountability post to the user's Bluesky (the first previews).
// Connected (auto-tracked) trackers can't manual-log, so sharing is disabled
// for them.
export default function ShareSettings({ tracker }) {
  const { trackers } = useTrackers()
  const cur = trackers.find((t) => t.uri === tracker.uri) || tracker
  const share = cur.value?.share || {}
  const connected = hasConnection(cur)

  const [every, setEvery] = useState(String(share.every || 1))
  useEffect(() => {
    setEvery(String(cur.value?.share?.every || 1))
  }, [cur.value?.share?.every])

  const enabled = !!share.enabled
  const globalOff = !isAutoShareEnabled()

  const setEnabled = (on) => {
    saveShareConfig(cur, { ...share, enabled: on, every: Math.max(1, Number(every) || 1) })
    if (on && globalOff) pushToast('Auto-sharing is paused app-wide — turn it on in Settings', 'info', 4000)
  }
  const commitEvery = () => {
    const n = Math.max(1, Math.min(365, Math.floor(Number(every) || 1)))
    setEvery(String(n))
    if (enabled) saveShareConfig(cur, { ...share, every: n })
  }
  const setIncludeStreak = (v) => saveShareConfig(cur, { ...share, includeStreak: v })

  const isLog = cur.kind === 'logbook'
  const unitWord = isLog ? 'entries' : 'logs'

  return (
    <div className="card stack">
      <div className="row" style={{ gap: 8 }}>
        <Share2 size={16} className="muted" />
        <div className="small strong secondary">Share to Bluesky</div>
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
