import { useState } from 'react'
import Jot from './mt/Jot.jsx'
import { Line } from './mt/log/index.js'
import { postComment } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'

// Notes on a subject (a league, a track). Your own show at once; other
// people's arrive through the AppView once the consumer is deployed (and the
// subject's author is notified either way).
//
// MULTITRACK §H: the notes are Lines and the composer is a Jot — a 44px stamp
// gutter and a line of words, Enter commits and clears. The Jot IS the typed
// path, so there is no send button beside it (docs/multitrack.md §B.4).
export default function CommentBox({ subjectUri, subjectDid, subjectCollection }) {
  const [posted, setPosted] = useState([])
  const [busy, setBusy] = useState(false)

  const submit = async (text) => {
    const t = String(text || '').trim()
    if (!t || busy) return
    setBusy(true)
    try {
      await postComment({ subjectUri, subjectDid, subjectCollection, text: t })
      setPosted((p) => [{ text: t }, ...p])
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
            <Line key={i} time="You" track={c.text} />
          ))}
        </div>
      ) : null}

      <Jot placeholder="Write a note…" ariaLabel="Write a note" disabled={busy} onCommit={submit} />

      <p className="mt-note">
        Other people’s notes aren’t switched on yet. Anything you write here is public — anyone can read it.
      </p>
    </div>
  )
}
