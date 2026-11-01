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
//   - Each note someone else left has a More menu: report it (the one report
//     sheet, "Report this note") and block whoever left it.
//   - Signed out (a visitor, P6.19) the notes are read only, with no More
//     menu and no line under them: the public bar is the way in.
//   - A read that didn't come back says so over the notes it has, with Try
//     again (screens/friends/ReadFailed.jsx), never as a challenge nobody
//     left a note on: the card stays even for someone who can't post.
//   - In a group closed to you (`closed`, the page's spaceStore
//     #isSpaceClosed, or the read's own refusal), a read that didn't come
//     back says why (spacesView#closedGroupWords), a definite no: no Try
//     again, and no note field (the store would refuse the note). Said once
//     on the page (spec §7): where the standings or the foot already said
//     it (`closedSaid`), the notes say nothing of it, and with no note to
//     show there is no Notes at all.
//   - While the first read is on its way, a note's place (an avatar and a
//     line, as the thread's replies have) holds the field where it lands.
//
// Phone: a Section under the standings. Desktop: a Card in the main column.
import { useRef, useState } from 'react'
import { Card, FeedReplies, Icons, Loading, Menu, Section, Skeleton, initialsOf } from '../../ui'
import { TRACKER_COLLECTIONS } from '../../services/trackerService.js'
import { personWords } from '../../utils/moderation.js'
import { reportItem } from '../moderation/items.jsx'
import { useModeration } from '../profile/Moderation.jsx'
import { useAuth } from '../../hooks/useAuth.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { spaceOf } from '../../state/trackerStore.js'
import { useSync } from '../../state/syncStore.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useChallengeNotes } from '../../hooks/useChallengeNotes.js'
import { noteAuthor, notesPrivacy } from '../../utils/groupsNotes.js'
import { closedGroupWords } from '../../utils/spacesView.js'
import { CLOSED_SPACE_CODES } from '../../constants/spaces.js'
import ReadFailed from '../friends/ReadFailed.jsx'
import s from './Challenge.module.css'

export default function Notes({ challenge, canPost = false, readOnlyLine = '', closed = null, closedSaid = false, desk = false }) {
  const { online } = useSync()
  const v = challenge?.value || {}
  const space = !!spaceOf(challenge)
  const { notes, loading, busy, post, failed, refused, retry, retrying } = useChallengeNotes(challenge)
  // A group closed to you: the read's own refusal, or what the page's spaces
  // store says of the group (a refused board read, the cache), once this
  // read didn't come back. Its words, not "couldn't load".
  const shut = space && failed ? (CLOSED_SPACE_CODES.has(refused) ? refused : closed) || null : null
  // The page already said the group is closed to you: not again here.
  const said = !!shut && closedSaid
  const profiles = useProfiles([...new Set(notes.filter((n) => !n.mine && n.did).map((n) => n.did))])
  const byDid = new Map((profiles || []).map((p) => [p.did, p]))
  const [value, setValue] = useState('')
  const box = useRef(null)
  const { session } = useAuth()
  const signedOut = useSignedOut()
  const poster = canPost && !signedOut && !shut
  // Yours reads "You", with your own initials on the avatar.
  const myInitials = initialsOf(session?.displayName || session?.handle || '')
  const mod = useModeration()
  const rows = notes.map((n) => {
    const name = noteAuthor(n, byDid.get(n.did), { space })
    const more = n.mine || signedOut ? null : noteMenu(n, byDid.get(n.did), session?.did || null, mod)
    return { id: n.id, name, initials: n.mine && myInitials ? myInitials : undefined, text: n.text, ...(more ? { more } : {}) }
  })

  if (!poster && !rows.length && (!failed || said)) return null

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
  const trouble = shut ? (
    said ? null : <p className={s.note}>{closedGroupWords(shut)}</p>
  ) : failed ? (
    <ReadFailed onRetry={retry} busy={retrying} offline="The notes load when you’re back online." className={s.notesFailed}>
      Couldn’t load the notes.
    </ReadFailed>
  ) : loading && poster ? (
    <Loading label="Loading the notes" className={s.noteSkeleton}>
      <Skeleton circle size={32} />
      <Skeleton width="60%" height={14} />
    </Loading>
  ) : null
  const body = poster ? (
    <div className={s.notes} ref={box}>
      {trouble}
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
      {trouble}
      <FeedReplies readOnly replies={rows} />
      {readOnlyLine && !signedOut && !shut && <p className={s.note}>{readOnlyLine}</p>}
    </div>
  )
  return (
    <>
      {desk ? (
        <Card title="Notes" pad="lg">
          {body}
        </Card>
      ) : (
        <Section title="Notes" className={[s.standings, s.afterSection].join(' ')}>
          {body}
        </Section>
      )}
      {!signedOut && mod.dialogs}
    </>
  )
}

/**
 * The More menu on a note someone else left: report it, block its author.
 * Only once it names a record (a note read back, not one still on its way).
 */
function noteMenu(note, profile, viewerDid, mod) {
  if (!note?.did || note.did === viewerDid) return null
  const person = { did: note.did, handle: profile?.handle || undefined, name: profile?.displayName || undefined }
  const who = personWords(person)
  const report = reportItem(
    { type: 'comment', noun: 'note', uri: note.uri, did: note.did, collection: TRACKER_COLLECTIONS.comment, handle: person.handle, name: person.name, label: note.text },
    viewerDid,
    'Report this note',
  )
  const items = [report, { label: `Block ${who}`, icon: <Icons.block size={18} />, onSelect: () => mod.block(person) }].filter(Boolean)
  return <Menu label={`More: ${who}’s note`} items={items} />
}
