// The reply thread of one entry (DD5's inline thread on a desktop card, and
// the activity page on any size): the replies, a Reply field and the one
// privacy sentence ("Replies are public, like the check-in.", or, on your
// own entry kept off your profile, the card's own sentence: "This check-in
// is off your profile. Replies are public.").
//
// hooks/useThread owns the reads and the gate: the AppView's replies with
// blocked accounts left out, your own replies held for the session until
// they're indexed, and whether you may reply at all. Names and pictures come
// from Bluesky (useProfiles), yours from your own profile (useMyFace); a reply
// from someone it doesn't know reads as their handle. A supporter's reply carries the supporter badge after the
// name (one batched read per thread, hooks/useSupporters).
//
// `onState` hears what the thread knows that its card shows too (whether you
// may respond and why not, the like and its count, how many replies, and
// whether the AppView's read has landed, and online), so the card above it
// never prints a stale figure beside a fresh thread. A read that holds a
// like or a reply proves the AppView answers (hooks/useFriendsAppView), so
// the card's figures can print.
//
// Until the read lands a reply-shaped row holds the replies' place, so the
// Reply field doesn't jump down when they arrive; a read that failed says
// so above the field, with Try again, never as a thread nobody answered.
// A reply sent says so in a polite status (WCAG 4.1.3): "Reply sent.", or
// offline that it goes when you're back online.
//
// Signed out (a public page, P6.19) it reads only: the replies, with no
// field, no privacy sentence, no line about who may respond and no More on
// a reply. A thread nobody has answered says "No replies yet." once the
// AppView has proven live this session (hooks/useFriendsAppView; before
// that an empty answer proves nothing), else draws nothing, so the card
// draws no rule over it (ui/FeedCard).
import { useEffect, useState } from 'react'
import { FeedReplies, Icons, Loading, Menu, Skeleton } from '../../ui'
import { useAuth } from '../../hooks/useAuth.js'
import { useThread } from '../../hooks/useThread.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useMyFace } from '../../hooks/useMyFace.js'
import { useSupporterSet } from '../../hooks/useSupporters.js'
import { markAppViewLive, useFriendsAppView } from '../../hooks/useFriendsAppView.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { useOnline } from '../../state/syncStore.js'
import SupporterBadge from '../you/SupporterBadge.jsx'
import { TRACKER_COLLECTIONS } from '../../services/trackerService.js'
import { moderatorItems, reportItem } from '../moderation/items.jsx'
import { useModerator } from '../../hooks/useModerator.js'
import { personWords } from '../../utils/moderation.js'
import { isSpaceUri } from '../../utils/spaceUri.js'
import ReadFailed from './ReadFailed.jsx'
import s from './Friends.module.css'

export function replyRows(comments, profiles, me) {
  const byDid = new Map((profiles || []).map((p) => [p.did, p]))
  return (comments || []).map((c, i) => {
    const p = byDid.get(c.did)
    const mine = !!c.did && me?.did === c.did
    const name = mine ? me.name || 'You' : p?.displayName || (p?.handle || c.handle ? `@${p?.handle || c.handle}` : 'Someone')
    return { id: c.uri || `${c.did || 'me'}-${c.createdAt || i}`, did: c.did || null, name, avatarSrc: (mine ? me.avatarSrc : p?.avatar) || undefined, text: c.text }
  })
}

const PUBLIC_NOTE = 'Replies are public, like the check-in.'

const NONE_YET = 'No replies yet.'

/**
 * The More menu on a reply someone else wrote, once it has a record to
 * name (an indexed reply): report it (the one report sheet) and block its
 * author. None on your own, with nothing it could do, or signed out (both
 * need an account).
 */
function replyMenu(comment, name, handle, viewerDid, mod, staff) {
  if (!viewerDid || !comment?.did || comment.did === viewerDid) return null
  const person = { did: comment.did, handle: handle || comment.handle || undefined, name: name && !name.startsWith('@') && name !== 'Someone' ? name : undefined }
  const report = reportItem(
    { type: 'comment', uri: comment.uri, did: comment.did, collection: TRACKER_COLLECTIONS.comment, handle: person.handle, name: person.name, label: comment.text },
    viewerDid,
    'Report this reply',
  )
  const who = personWords(person)
  const block = mod ? { label: `Block ${who}`, icon: <Icons.block size={18} />, onSelect: () => mod.block(person) } : null
  // A moderator: hide the reply for everyone, or keep its author off feeds (D-66).
  const staffItems = moderatorItems(staff, { type: 'comment', uri: comment.uri, did: comment.did, handle: person.handle, name: person.name, label: comment.text })
  const items = [report, block, ...staffItems].filter(Boolean)
  if (!items.length) return null
  return <Menu label={`More: ${who}’s reply`} items={items} />
}

/**
 * `privacy` replaces the privacy sentence (your own entry kept off your
 * profile). `mod` (profile/Moderation.jsx#useModeration) puts a More menu on
 * each reply someone else wrote: report the reply, block its author.
 */
export default function FeedThread({ id, item, replyTo, onCount, onState, readOnlyNote, privacy, mod }) {
  const { session } = useAuth()
  const online = useOnline()
  const signedOut = useSignedOut()
  const staff = useModerator()
  const av = useFriendsAppView()
  const thread = useThread(item?.uri, item)
  const [value, setValue] = useState('')
  // What the last reply did, for the status; `n` makes the same words a new message.
  const [said, setSaid] = useState({ text: '', n: 0 })
  const dids = [...new Set(thread.comments.map((c) => c.did).filter(Boolean))]
  const profiles = useProfiles(dids)
  // The supporter badge beside a reply's name: one batched read for the thread.
  const supporters = useSupporterSet(dids)
  const me = useMyFace()
  const byDid = new Map((profiles || []).map((p) => [p.did, p]))
  const rows = replyRows(thread.comments, profiles, me).map((r, i) => {
    const out = r.did && supporters.has(r.did) ? { ...r, badge: <SupporterBadge size="xs" name={r.name} own={!!me.did && r.did === me.did} /> } : r
    const more = replyMenu(thread.comments[i], out.name, byDid.get(r.did)?.handle, me.did, mod, staff)
    return more ? { ...out, more } : out
  })

  useEffect(() => {
    onCount?.(thread.comments.length)
    // onCount is a setter from the parent
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [thread.comments.length])

  const { allowed, ready, reason, liked, likeCount, loaded, found, failed, readOnline } = thread
  const replies = thread.comments.length
  useEffect(() => {
    onState?.({ allowed, ready, reason, liked, likeCount, replies, loaded, failed, readOnline })
    // onState is a setter from the parent
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [allowed, ready, reason, liked, likeCount, replies, loaded, failed, readOnline])
  useEffect(() => {
    if (found) markAppViewLive()
  }, [found])

  // postComment rides the outbox, so a reply written offline goes when the
  // connection is back; the note under the field says so.
  const send = async (text) => {
    const ok = await thread.reply(text)
    if (!ok) return
    setValue('')
    setSaid((x) => ({ text: online === false ? 'Reply saved. It goes when you’re back online.' : 'Reply sent.', n: x.n + 1 }))
  }

  // A running clock and a space are never read; anything else waits for its read.
  const reads = !!item?.uri && !item.live && !isSpaceUri(item.uri)
  const state =
    reads && !loaded ? (
      <Loading label="Loading the replies" className={s.replySkeleton}>
        <Skeleton circle size={32} />
        <Skeleton width="60%" height={14} />
      </Loading>
    ) : reads && failed ? (
      <ReadFailed onRetry={thread.retry} busy={thread.retrying} offline="The replies load when you’re back online." className={s.replyFailed}>
        Couldn’t load the replies.
      </ReadFailed>
    ) : null

  if (signedOut) {
    // Read only for a visitor: the replies so far, or that there are none.
    const none = !state && !rows.length && loaded && !failed && av.live
    if (!state && !rows.length && !none) return null
    return (
      <div id={id} className={s.threadReadOnly}>
        {state}
        {rows.length > 0 && <FeedReplies readOnly replies={rows} />}
        {none && <p className={s.gateNote}>{NONE_YET}</p>}
      </div>
    )
  }

  if (!thread.allowed) {
    // Read only: the replies so far, and why you can't add one.
    return (
      <div id={id} className={s.threadReadOnly}>
        {state}
        <FeedReplies readOnly replies={rows} />
        {(thread.reason || readOnlyNote) && <p className={s.gateNote}>{thread.reason || readOnlyNote}</p>}
      </div>
    )
  }

  const base = privacy || PUBLIC_NOTE
  // Always in the page beside the field, so what it says next is announced.
  const status = (
    <span role="status" className="sr">
      {said.text && <span key={said.n}>{said.text}</span>}
    </span>
  )
  const field = (
    <FeedReplies
      id={id}
      replies={rows}
      replyTo={replyTo}
      value={value}
      onChange={setValue}
      onSend={send}
      sendLabel={thread.busy ? 'Sending' : 'Reply'}
      note={online === false ? `${base} Yours goes when you’re back online.` : base}
    />
  )
  if (!state) {
    return (
      <>
        {field}
        {status}
      </>
    )
  }
  return (
    <div className={s.threadReadOnly}>
      {state}
      {field}
      {status}
    </div>
  )
}
