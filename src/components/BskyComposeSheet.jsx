import { useState, useEffect, useMemo } from 'react'
import { Send, Copy, Check, X, Link2 } from 'lucide-react'
import Sheet from './Sheet.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { markTrackerShared } from '../state/trackerStore.js'
import { sendComposedPost } from '../services/postService.js'
import { pushToast } from '../state/toastStore.js'

// The Bluesky composer / preview. Opened via uiStore.openBskyCompose for:
//   • a tracker's FIRST auto-post (firstRun) — so the user sees exactly what
//     public accountability looks like before it goes out, then it's silent;
//   • sharing a challenge invite (with @mention chips of the invitees);
//   • sharing a plain referral invite link.
// The message is a plain-text textarea; @mentions ride as chips appended at send
// time (so facet byte-offsets stay exact — see services/postService.js). The
// link card is fixed and always attached.
const TITLE = { log: 'Share to Bluesky', challenge: 'Invite on Bluesky', invite: 'Invite friends' }

export default function BskyComposeSheet({ open, payload, onClose }) {
  const { session, oauthClient } = useAuth()
  const p = payload || {}
  const [message, setMessage] = useState('')
  const [mentions, setMentions] = useState([])
  const [posting, setPosting] = useState(false)
  const [copied, setCopied] = useState(false)

  useEffect(() => {
    if (!open) return
    setMessage(p.message || '')
    setMentions(p.mentions || [])
    setPosting(false)
    setCopied(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, p.message])

  const external = p.embed?.external || null
  // Rough remaining-character budget (Bluesky caps at 300 graphemes); the mention
  // line eats into it, and the composer clamps at send if needed.
  const used = useMemo(() => {
    const m = mentions.reduce((n, x) => n + (x.handle?.length || 0) + 2, 0)
    return Array.from(message).length + (mentions.length ? m + 2 : 0)
  }, [message, mentions])

  const removeMention = (did) => setMentions((list) => list.filter((m) => m.did !== did))

  async function post() {
    const agent = oauthClient?.agent
    if (!agent || !session?.did || posting) return
    setPosting(true)
    try {
      await sendComposedPost(agent, session.did, { message, mentions, embed: p.embed, ogImageUrl: p.ogImageUrl })
      if (p.trackerUri) markTrackerShared(p.trackerUri) // first-run tracker → silent after this
      pushToast('Posted to Bluesky', 'success', 2500)
      onClose()
    } catch (e) {
      pushToast('Couldn’t post to Bluesky. Please try again', 'error')
      setPosting(false)
    }
  }

  async function copyLink() {
    if (!p.link) return
    try {
      await navigator.clipboard.writeText(p.link)
      setCopied(true)
      pushToast('Invite link copied', 'success', 2000)
      setTimeout(() => setCopied(false), 2000)
    } catch {
      pushToast('Couldn’t copy the link', 'error')
    }
  }

  const footer = (
    <>
      <button className="btn btn-ghost grow" onClick={onClose} disabled={posting}>
        Cancel
      </button>
      <button className="btn btn-primary grow" onClick={post} disabled={posting || (!message.trim() && !mentions.length)}>
        <Send size={16} /> {posting ? 'Posting…' : 'Post to Bluesky'}
      </button>
    </>
  )

  return (
    <Sheet open={open} onClose={onClose} title={TITLE[p.kind] || 'Share to Bluesky'} footer={footer}>
      <div className="stack gap-16">
        {p.firstRun && (
          <p className="tiny muted" style={{ marginTop: -4 }}>
            This tracker is set to auto-post for public accountability. Here’s the first post — after you send it, future
            ones go out automatically. You can turn this off any time in the tracker’s Settings.
          </p>
        )}

        <div className="field">
          <label>Post{session?.handle ? ` as @${session.handle}` : ''}</label>
          <textarea
            className="textarea"
            style={{ minHeight: 96 }}
            value={message}
            onChange={(e) => setMessage(e.target.value)}
            placeholder="Say something…"
          />
          <div className="tiny muted" style={{ textAlign: 'right' }}>{Math.max(0, 300 - used)} left</div>
        </div>

        {mentions.length > 0 && (
          <div className="field">
            <label>Mentions</label>
            <div className="row wrap" style={{ gap: 6 }}>
              {mentions.map((m) => (
                <span key={m.did} className="chip">
                  @{m.handle}
                  <button type="button" className="chip-x" aria-label={`Remove @${m.handle}`} onClick={() => removeMention(m.did)}>
                    <X size={12} />
                  </button>
                </span>
              ))}
            </div>
            <p className="tiny muted">They’ll be @-mentioned so they’re notified, a friendly nudge to join.</p>
          </div>
        )}

        {external && (
          <div className="bsky-card">
            <Link2 size={14} className="muted" />
            <div className="grow" style={{ minWidth: 0 }}>
              <div className="small strong truncate">{external.title}</div>
              {external.description && <div className="tiny muted bsky-card-desc">{external.description}</div>}
              <div className="tiny muted truncate">{external.uri}</div>
            </div>
          </div>
        )}

        {p.link && (
          <button type="button" className="btn" onClick={copyLink}>
            {copied ? <Check size={16} /> : <Copy size={16} />} {copied ? 'Copied' : 'Copy invite link instead'}
          </button>
        )}
      </div>
    </Sheet>
  )
}
