// Notes on a challenge (data-map §6.11): what the people in it say to each
// other ("Rained all week, still out there"). hooks/useChallengeNotes reads
// and posts; names come from Bluesky (useProfiles), yours reads "You".
//
//   - The people in it (and whoever made it) add a note: the field and its
//     Post button, then the one privacy sentence (a public challenge's;
//     a group's is the one under its standings, which names the notes too).
//   - Anyone else reads them, with `readOnlyLine` under them when they could
//     join ("Join it to add a note."); with no notes there is nothing to show.
//   - Offline a note waits in the outbox and the line under the field says
//     so. A public challenge shows only your own notes until the AppView is
//     online; a group's are read across its members today.
//
// Phone: a Section under the standings. Desktop: a Card in the main column.
import { useRef, useState } from 'react'
import { Avatar, Card, FeedReplies, Section, initialsOf } from '../../ui'
import { useAuth } from '../../hooks/useAuth.js'
import { spaceOf } from '../../state/trackerStore.js'
import { useSync } from '../../state/syncStore.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useChallengeNotes } from '../../hooks/useChallengeNotes.js'
import { noteAuthor, notesPrivacy } from '../../utils/groupsNotes.js'
import s from './Challenge.module.css'

export default function Notes({ challenge, canPost = false, readOnlyLine = '', desk = false }) {
  const { online } = useSync()
  const v = challenge?.value || {}
  const space = !!spaceOf(challenge)
  const { notes, busy, post } = useChallengeNotes(challenge)
  const profiles = useProfiles([...new Set(notes.filter((n) => !n.mine && n.did).map((n) => n.did))])
  const byDid = new Map((profiles || []).map((p) => [p.did, p]))
  const [value, setValue] = useState('')
  const box = useRef(null)
  const { session } = useAuth()
  // Yours reads "You", with your own initials on the avatar.
  const myInitials = initialsOf(session?.displayName || session?.handle || '')
  const rows = notes.map((n) => ({ id: n.id, name: noteAuthor(n, byDid.get(n.did), { space }), initials: n.mine && myInitials ? myInitials : undefined, text: n.text }))

  if (!canPost && !rows.length) return null

  const send = async (text) => {
    if (!(await post(text))) return
    setValue('')
    // The new note lands above the field and pushes it down: keep the field
    // you're typing in clear of the foot (the page's scroll padding).
    requestAnimationFrame(() => {
      const el = document.activeElement
      if (el && box.current?.contains(el)) el.scrollIntoView?.({ block: 'nearest' })
    })
  }
  const privacy = notesPrivacy(v, { space })
  const waits = online === false ? 'Yours goes when you’re back online.' : ''
  const body = canPost ? (
    <div className={s.notes} ref={box}>
      <FeedReplies
        replies={rows}
        value={value}
        onChange={setValue}
        onSend={send}
        fieldLabel="Add a note"
        sendLabel={busy ? 'Posting' : 'Post'}
        note={[privacy, waits].filter(Boolean).join(' ')}
      />
    </div>
  ) : (
    <div className={s.notes}>
      <ul role="list" className={s.noteList}>
        {rows.map((r) => (
          <li key={r.id} className={s.noteRow}>
            <Avatar name={r.name} initials={r.initials} size={32} />
            <p className={s.noteText}>
              <strong className={s.noteName}>{r.name}</strong> {r.text}
            </p>
          </li>
        ))}
      </ul>
      {readOnlyLine && <p className={s.note}>{readOnlyLine}</p>}
    </div>
  )
  return desk ? (
    <Card title="Notes" pad="lg">
      {body}
    </Card>
  ) : (
    <Section title="Notes" className={[s.standings, s.afterSection].join(' ')}>
      {body}
    </Section>
  )
}
