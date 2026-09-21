import { useState, useMemo } from 'react'
import { useLocation } from 'react-router-dom'
import PageFrame from './PageFrame.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Empty from './mt/Empty.jsx'
import { TextArea } from './mt/Field.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useClosePage } from '../hooks/useClosePage.js'
import { markTrackerShared } from '../state/trackerStore.js'
import { sendComposedPost } from '../services/postService.js'
import { pushToast } from '../state/toastStore.js'

// COMPOSE TO BLUESKY — docs/multitrack.md §H, the page at /compose.
//
// Opened through uiStore.openBskyCompose for a track's FIRST auto-post (so the
// user sees exactly what public accountability looks like before it goes out,
// then it is silent), for a league invite (with the invitees @-mentioned), and
// for a plain referral link. The payload is not serializable into an address,
// so it rides history.state as the `hint`; opened cold, without one, there is
// nothing to post and the page says so.
//
// The post is a textarea with its grapheme count under it; the mentions ride
// as facets appended at send time (so the byte offsets stay exact — see
// services/postService.js) and are listed here dim; the link card is a row.
// The verb is in the dock's action row, at the thumb.
const TITLE = { log: 'Share to Bluesky', challenge: 'Invite on Bluesky', invite: 'Invite friends' }

// Just the host of a link — never throws on a malformed uri.
function hostOf(uri) {
  try {
    return new URL(uri).host
  } catch {
    return uri
  }
}

export default function BskyComposeSheet() {
  const close = useClosePage('/')
  const { state } = useLocation()
  const payload = state?.hint?.payload || null
  const p = payload || {}
  const { session, oauthClient } = useAuth()
  // A page mounts fresh for every open (the shell keys it on the pathname), so
  // the draft seeds once, from the payload.
  const [message, setMessage] = useState(() => p.message || '')
  const [mentions, setMentions] = useState(() => p.mentions || [])
  const [posting, setPosting] = useState(false)
  const [copied, setCopied] = useState(false)

  const external = p.embed?.external || null
  // The remaining-grapheme budget (Bluesky caps at 300); the mention line eats
  // into it, and the composer clamps at send if it has to.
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
      if (p.trackerUri) markTrackerShared(p.trackerUri) // first-run track → silent after this
      pushToast('Posted to Bluesky', 'success', 2500)
      close()
    } catch {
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

  if (!payload) {
    return (
      <PageFrame title="Share to Bluesky" onClose={close}>
        <Empty
          title="Nothing to post"
          copy="A post is written from a mark, a league or your invite link. Open it from one of those."
          action={<Btn onClick={close}>Back</Btn>}
        />
      </PageFrame>
    )
  }

  return (
    <PageFrame
      title={TITLE[p.kind] || 'Share to Bluesky'}
      left={
        <button type="button" className="mt-s mt-dim" onClick={close}>
          Cancel
        </button>
      }
      onClose={close}
      tabs={false}
      foot={
        <>
          {/* Cancel is the bar's word. The row's quiet word only exists on a
              first run, where the post is offered rather than asked for and
              "skip" means something Cancel does not. */}
          {p.firstRun ? (
            <Btn variant="text" onClick={close} disabled={posting}>
              Skip this one
            </Btn>
          ) : (
            <span />
          )}
          <Btn onClick={post} disabled={posting || (!message.trim() && !mentions.length)}>
            {posting ? 'Posting…' : 'Post to Bluesky'}
          </Btn>
        </>
      }
    >
      {p.firstRun ? (
        <p className="mt-copy mt-mb-3">
          This track is set to auto-post for public accountability. Here’s the first post — after you send it, future
          ones go out on their own. You can turn it off any time in the track’s settings.
        </p>
      ) : null}

      {/* The label is a noun (§I); the handle is the quiet sentence beside it,
          not a shouted caps string. */}
      <Section label="Post" note={session?.handle ? `as @${session.handle}` : null}>
        <TextArea
          value={message}
          onChange={setMessage}
          rows={5}
          placeholder="Say something…"
          label={session?.handle ? `Post as @${session.handle}` : 'Post'}
        />
        <p className="mt-note" aria-live="polite">
          {Math.max(0, 300 - used)} characters left of 300
        </p>
      </Section>

      {mentions.length > 0 ? (
        <Section label="Mentions" note="they’ll be notified">
          <Group>
            {mentions.map((m) => (
              <Row key={m.did}>
                <span className="mt-row-k mt-ellipsis">@{m.handle}</span>
                <span className="mt-row-v mt-dim">mentioned in the post</span>
                <span className="mt-row-t">
                  <Btn variant="text" onClick={() => removeMention(m.did)} ariaLabel={`Remove @${m.handle}`}>
                    Remove
                  </Btn>
                </span>
              </Row>
            ))}
          </Group>
        </Section>
      ) : null}

      {external ? (
        <Section label="Link card">
          <Group>
            <Row k="Title" v={external.title} />
            {external.description ? <Row k="Says" v={external.description} /> : null}
            {/* The full URL never fits the value slot — the host answers "where
                does this go?"; the rest is the referral code. */}
            <Row k="Links to" v={hostOf(external.uri)} />
          </Group>
        </Section>
      ) : null}

      {p.link ? (
        <Section label="Or just the link">
          <Group>
            <Row
              onClick={copyLink}
              k="Invite link"
              v={hostOf(p.link)}
              t={copied ? 'Copied' : 'Copy'}
              ariaLabel="Copy the invite link"
            />
          </Group>
        </Section>
      ) : null}
    </PageFrame>
  )
}
