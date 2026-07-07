import { useState, useEffect } from 'react'
import { Bell, ExternalLink, Check, UserPlus } from 'lucide-react'
import Segmented from './Segmented.jsx'
import {
  useTrackers,
  setNotifyEnabled,
  setNotifyChannel,
  followBluesky,
  isFollowingBluesky,
} from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'

// The bot's Bluesky handle, used for the follow action + DM instructions. Optional
// config — the section still works without it (it just omits the @handle and the
// one-tap follow, which needs a target).
const BOT_HANDLE = (import.meta.env.VITE_BOT_HANDLE || '').replace(/^@/, '').trim()

// Settings card: opt in to receiving tracker notifications through the companion
// Bluesky bot account — the same notifications as the header bell (challenge
// invites/joins, replies, likes, follows, referrals), delivered to your OWN
// Bluesky identity as a private DM and/or a public @-mention reply. It's an
// opt-in switchboard synced via the `notify` singleton record (offline-first),
// which the delivery bot reads. Absent/off ⇒ the bot delivers nothing.
export default function NotificationBotSection() {
  const { notifyPrefs } = useTrackers()
  const value = notifyPrefs?.value || {}
  const enabled = value.enabled === true
  const dm = value.dm === true
  const mention = value.mention === true

  // Follow state for the DM channel: null = unknown/checking, true/false known.
  const [following, setFollowing] = useState(null)
  const [busy, setBusy] = useState(false)

  // When the DM channel is on, check whether the user already follows the bot
  // (under Bluesky's default "people you follow" chat setting, that's what lets
  // the bot DM them). Best-effort — null stays "unknown" and we just show the
  // follow button. Re-checks when the DM channel is toggled on.
  useEffect(() => {
    let live = true
    if (enabled && dm && BOT_HANDLE) {
      setFollowing(null)
      isFollowingBluesky(BOT_HANDLE).then((r) => {
        if (live) setFollowing(r)
      })
    }
    return () => {
      live = false
    }
  }, [enabled, dm])

  async function onFollow() {
    if (busy || !BOT_HANDLE) return
    setBusy(true)
    const res = await followBluesky(BOT_HANDLE)
    setBusy(false)
    if (res.ok) {
      setFollowing(true)
      pushToast(res.already ? `You already follow @${BOT_HANDLE}.` : `Following @${BOT_HANDLE} — DMs will arrive.`, 'success')
    } else {
      pushToast('Could not follow the bot. Try again, or open Bluesky to follow it.', 'error')
    }
  }

  return (
    <div className="card stack">
      <div className="row" style={{ gap: 8 }}>
        <Bell size={16} className="muted" />
        <div className="sec-label">Bluesky notifications</div>
      </div>
      <p className="tiny muted" style={{ marginTop: -4 }}>
        Get your tracker notifications on Bluesky from our companion bot
        {BOT_HANDLE ? <> account <strong>@{BOT_HANDLE}</strong></> : null} — challenge invites and joins, replies,
        likes, follows and referrals — so you can stay on top of things without opening the app.
      </p>

      <div className="field">
        <Segmented
          value={enabled ? 'on' : 'off'}
          onChange={(v) => setNotifyEnabled(v === 'on')}
          options={[
            { value: 'on', label: 'Enabled' },
            { value: 'off', label: 'Off' },
          ]}
        />
      </div>

      {enabled && (
        <>
          <div className="field">
            <label>Direct message</label>
            <Segmented
              value={dm ? 'on' : 'off'}
              onChange={(v) => setNotifyChannel('dm', v === 'on')}
              options={[
                { value: 'on', label: 'On' },
                { value: 'off', label: 'Off' },
              ]}
            />
            <p className="tiny muted">
              A private chat from the bot. Bluesky only lets the bot start a DM once you follow it — one tap below, no
              privacy settings to change.
            </p>

            {dm && (
              following === true ? (
                <p className="tiny" style={{ display: 'flex', alignItems: 'center', gap: 6, color: 'var(--color-success)' }}>
                  <Check size={14} /> You follow {BOT_HANDLE ? <>@{BOT_HANDLE}</> : 'the bot'} — DMs will arrive.
                </p>
              ) : BOT_HANDLE ? (
                <div className="row" style={{ gap: 8, flexWrap: 'wrap' }}>
                  <button className="btn" onClick={onFollow} disabled={busy}>
                    <UserPlus size={16} /> {busy ? 'Following…' : `Follow @${BOT_HANDLE}`}
                  </button>
                  <a
                    className="btn btn-ghost"
                    href={`https://bsky.app/profile/${BOT_HANDLE}`}
                    target="_blank"
                    rel="noreferrer noopener"
                  >
                    <ExternalLink size={16} /> Open on Bluesky
                  </a>
                </div>
              ) : (
                <p className="tiny muted">Follow the bot on Bluesky (or set “Allow messages from” to everyone) so it can message you.</p>
              )
            )}
          </div>

          <div className="field">
            <label>Public mention</label>
            <Segmented
              value={mention ? 'on' : 'off'}
              onChange={(v) => setNotifyChannel('mention', v === 'on')}
              options={[
                { value: 'on', label: 'On' },
                { value: 'off', label: 'Off' },
              ]}
            />
            <p className="tiny muted">
              A public post that @-mentions you. Anyone can see the bot mentioned you (the notification detail stays
              behind the app link). No follow needed.
            </p>
          </div>

          {!dm && !mention && (
            <p className="tiny muted">Pick at least one channel above to start receiving notifications.</p>
          )}
        </>
      )}
    </div>
  )
}
