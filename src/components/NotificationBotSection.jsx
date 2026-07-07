import { Bell, ExternalLink } from 'lucide-react'
import Segmented from './Segmented.jsx'
import { useTrackers, setNotifyEnabled, setNotifyChannel } from '../state/trackerStore.js'

// The bot's Bluesky handle, used for the follow link + DM instructions. Optional
// config — the section still works without it (it just omits the @handle).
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
              A private chat from the bot. Bluesky only lets the bot start a DM if your chat settings allow it —{' '}
              {BOT_HANDLE ? <>follow <strong>@{BOT_HANDLE}</strong></> : <>follow the bot</>} or set “Allow messages
              from” to everyone.
            </p>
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
              behind the app link).
            </p>
          </div>

          {!dm && !mention && (
            <p className="tiny muted">Pick at least one channel above to start receiving notifications.</p>
          )}

          {BOT_HANDLE && (
            <a
              className="btn"
              href={`https://bsky.app/profile/${BOT_HANDLE}`}
              target="_blank"
              rel="noreferrer noopener"
            >
              <ExternalLink size={16} /> Follow @{BOT_HANDLE}
            </a>
          )}
        </>
      )}
    </div>
  )
}
