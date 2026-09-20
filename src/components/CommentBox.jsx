import { useRef, useState } from 'react'
import Jot from './mt/Jot.jsx'
import { Line } from './mt/log/index.js'
import { postComment } from '../state/trackerStore.js'
import { timeLabel } from '../utils/format.js'
import { pushToast } from '../state/toastStore.js'
import { spaceOfUri } from '../utils/spaceUri.js'
import { SPACE_COPY } from '../constants/spaces.js'

// Notes on a subject (a league, a track). Your own show at once; other
// people's arrive through the AppView once the consumer is deployed (and the
// subject's author is notified either way).
//
// MULTITRACK §H: the notes are Lines and the composer is a Jot — a 44px stamp
// gutter and a line of words, Enter commits and clears. Enter is the path; the
// Post word beside it is the visible one, and it commits through the Jot's own
// handle rather than reading the DOM.
export default function CommentBox({ subjectUri, subjectDid, subjectCollection }) {
  const [posted, setPosted] = useState([])
  const [busy, setBusy] = useState(false)
  const jot = useRef(null)
  const space = spaceOfUri(subjectUri)

  const submit = async (text) => {
    const t = String(text || '').trim()
    if (!t || busy) return
    setBusy(true)
    try {
      await postComment({ subjectUri, subjectDid, subjectCollection, text: t })
      // The newest line sits at the BOTTOM, next to the line you type in —
      // the Log's own order (§F).
      setPosted((p) => [...p, { text: t, at: new Date().toISOString() }])
      pushToast('Note posted', 'success')
    } catch {
      pushToast('Couldn’t post the note', 'error')
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="mt-league-notes">
      {posted.length > 0 ? (
        <div className="mt-log" aria-live="polite">
          {posted.map((c, i) => (
            /* Every note here is yours (nobody else's are readable yet), so
               the line is the stamp and the words — "You" on each one would
               be noise, and `who` would push the words into the dim voice. */
            <Line key={i} time={timeLabel(c.at)} track={c.text} />
          ))}
        </div>
      ) : null}

      <Jot
        ref={jot}
        placeholder="Write a note…"
        ariaLabel="Write a note"
        disabled={busy}
        onCommit={submit}
        action={
          <button type="button" className="mt-btn mt-btn--text mt-btn--s" disabled={busy} onClick={() => jot.current?.commit()}>
            Post
          </button>
        }
      />

      {/* A note follows its subject: `to.atpota.tracker.comment` is in the
          group space's collections, so `trackerStore.inferSpace` writes it
          into the space rather than the public repo. "Anyone can read it"
          would be false there, which is the one thing this note must not be. */}
      {space ? (
        <p className="mt-note">
          A note here is saved in the same space as what it is about, so the group’s members can read it and nobody
          else. {SPACE_COPY.notEncrypted}
        </p>
      ) : (
        <p className="mt-note">
          Other people’s notes aren’t switched on yet. Anything you write here is public — anyone can read it.
        </p>
      )}
    </div>
  )
}
