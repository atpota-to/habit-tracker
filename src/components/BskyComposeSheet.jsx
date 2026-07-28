import { useState, useEffect, useMemo } from 'react'
import { Send, Copy, Check, X } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Section from './grain/Section.jsx'
import Row, { Group } from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import { TextField } from './grain/Field.jsx'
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

// Just the host of a link — never throws on a malformed uri.
function hostOf(uri) {
  try {
    return new URL(uri).host
  } catch {
    return uri
  }
}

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
    <div className="g-inline">
      <Btn className="g-grow" variant="quiet" onClick={onClose} disabled={posting}>
        Cancel
      </Btn>
      <Btn
        className="g-grow"
        variant="primary"
        icon={<Send size={16} />}
        onClick={post}
        disabled={posting || (!message.trim() && !mentions.length)}
      >
        {posting ? 'Posting…' : 'Post to Bluesky'}
      </Btn>
    </div>
  )

  return (
    <Sheet open={open} onClose={onClose} title={TITLE[p.kind] || 'Share to Bluesky'} footer={footer}>
      {p.firstRun && (
        <p className="g-lede g-mt-3">
          This tracker is set to auto-post for public accountability. Here’s the first post — after you send it,
          future ones go out automatically. You can turn this off any time in the tracker’s Settings.
        </p>
      )}

      <Section label={session?.handle ? `Post as @${session.handle}` : 'Post'}>
        <TextField
          value={message}
          onChange={setMessage}
          multiline
          rows={4}
          placeholder="Say something…"
          hint={`${Math.max(0, 300 - used)} characters left`}
          aria-label={session?.handle ? `Post as @${session.handle}` : 'Post'}
        />
      </Section>

      {mentions.length > 0 && (
        <Section label="Mentions">
          <ChipStrip>
            {mentions.map((m) => (
              <Chip
                key={m.did}
                icon={<X size={12} />}
                ariaLabel={`Remove @${m.handle}`}
                onClick={() => removeMention(m.did)}
              >
                @{m.handle}
              </Chip>
            ))}
          </ChipStrip>
          <p className="g-lede">They’ll be @-mentioned so they’re notified, a friendly nudge to join.</p>
        </Section>
      )}

      {external && (
        <Section label="Link card">
          <Group>
            <Row units={2} label={external.title} sub={external.description || undefined} />
            {/* The full URL never fit the value slot — it ran to the row's edge
                and was cut mid-query-string. The host is the part that answers
                "where does this go?"; the rest is the referral code. */}
            <Row label="Links to" value={hostOf(external.uri)} tone="quiet" />
          </Group>
        </Section>
      )}

      {p.link && (
        <Section label="Or just the link">
          <Btn block icon={copied ? <Check size={16} /> : <Copy size={16} />} onClick={copyLink}>
            {copied ? 'Copied' : 'Copy invite link instead'}
          </Btn>
        </Section>
      )}
    </Sheet>
  )
}
