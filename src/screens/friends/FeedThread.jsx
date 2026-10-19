// The reply thread of one entry (DD5's inline thread on a desktop card, and
// the activity page on any size): the replies, a Reply field and the one
// privacy sentence ("Replies are public, like the check-in.", or, on your
// own entry kept off your profile, the card's own sentence: "This check-in
// is off your profile. Replies are public.").
//
// hooks/useThread owns the reads and the gate: the AppView's replies with
// blocked accounts left out, your own replies held for the session until
// they're indexed, and whether you may reply at all. Names come from
// Bluesky (useProfiles); a reply from someone it doesn't know reads as
// their handle.
//
// `onState` hears what the thread knows that its card shows too (whether you
// may respond and why not, the like and its count, how many replies, and
// whether the AppView's read has landed), so the card above it never prints
// a stale figure beside a fresh thread. A read that holds a like or a reply
// proves the AppView answers (hooks/useFriendsAppView), so the card's
// figures can print.
import { useEffect, useState } from 'react'
import { FeedReplies } from '../../ui'
import { useAuth } from '../../hooks/useAuth.js'
import { useThread } from '../../hooks/useThread.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { markAppViewLive } from '../../hooks/useFriendsAppView.js'
import { useSync } from '../../state/syncStore.js'
import s from './Friends.module.css'

export function replyRows(comments, profiles, me) {
  const byDid = new Map((profiles || []).map((p) => [p.did, p]))
  return (comments || []).map((c, i) => {
    const p = byDid.get(c.did)
    const name = c.did && me?.did === c.did ? me.name || 'You' : p?.displayName || (p?.handle || c.handle ? `@${p?.handle || c.handle}` : 'Someone')
    return { id: c.uri || `${c.did || 'me'}-${c.createdAt || i}`, name, text: c.text }
  })
}

const PUBLIC_NOTE = 'Replies are public, like the check-in.'

/** `privacy` replaces the privacy sentence (your own entry kept off your profile). */
export default function FeedThread({ id, item, replyTo, onCount, onState, readOnlyNote, privacy }) {
  const { session } = useAuth()
  const { online } = useSync()
  const thread = useThread(item?.uri, item)
  const [value, setValue] = useState('')
  const profiles = useProfiles([...new Set(thread.comments.map((c) => c.did).filter(Boolean))])
  const me = { did: session?.did, name: session?.displayName || (session?.handle ? `@${session.handle}` : 'You') }
  const rows = replyRows(thread.comments, profiles, me)

  useEffect(() => {
    onCount?.(thread.comments.length)
    // onCount is a setter from the parent
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [thread.comments.length])

  const { allowed, ready, reason, liked, likeCount, loaded, found } = thread
  const replies = thread.comments.length
  useEffect(() => {
    onState?.({ allowed, ready, reason, liked, likeCount, replies, loaded })
    // onState is a setter from the parent
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [allowed, ready, reason, liked, likeCount, replies, loaded])
  useEffect(() => {
    if (found) markAppViewLive()
  }, [found])

  // postComment rides the outbox, so a reply written offline goes when the
  // connection is back; the note under the field says so.
  const send = async (text) => {
    const ok = await thread.reply(text)
    if (ok) setValue('')
  }

  if (!thread.allowed) {
    // Read only: the replies so far, and why you can't add one.
    return (
      <div id={id} className={s.threadReadOnly}>
        {rows.length > 0 && (
          <ul role="list" className={s.replyList}>
            {rows.map((r) => (
              <li key={r.id} className={s.replyRow}>
                <strong className={s.replyName}>{r.name}</strong> {r.text}
              </li>
            ))}
          </ul>
        )}
        {(thread.reason || readOnlyNote) && <p className={s.gateNote}>{thread.reason || readOnlyNote}</p>}
      </div>
    )
  }

  const base = privacy || PUBLIC_NOTE
  return (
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
}
