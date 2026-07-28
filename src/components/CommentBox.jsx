import { useState } from 'react'
import Btn from './grain/Btn.jsx'
import { JotLine } from './grain/MarginJot.jsx'
import { postComment } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { hhmm } from '../utils/grain.js'

// Post a comment/reply on a subject (challenge/tracker). Your own posts show
// immediately; others' replies surface via the AppView once the consumer is
// deployed (and the subject's author gets a notification).
//
// GRAIN: the margin jot — a 44px gutter holds the clock so you only write
// words. Enter commits, and the same commit sits on a button for the thumb.
export default function CommentBox({ subjectUri, subjectDid, subjectCollection }) {
  const [text, setText] = useState('')
  const [posted, setPosted] = useState([])
  const [busy, setBusy] = useState(false)

  const submit = async () => {
    const t = text.trim()
    if (!t || busy) return
    setBusy(true)
    try {
      await postComment({ subjectUri, subjectDid, subjectCollection, text: t })
      setPosted((p) => [{ text: t }, ...p])
      setText('')
      pushToast('Comment posted', 'success')
    } catch {
      pushToast('Couldn’t post comment', 'error')
    } finally {
      setBusy(false)
    }
  }

  return (
    <div>
      <div className="g-label g-mb-2">Comments</div>

      <div className="g-jot">
        <div className="g-jot-gut">
          <span>{hhmm()}</span>
        </div>
        <input
          className="g-jot-in"
          type="text"
          placeholder="Write a comment…"
          value={text}
          disabled={busy}
          autoComplete="off"
          enterKeyHint="done"
          aria-label="Write a comment"
          onChange={(e) => setText(e.target.value)}
          onKeyDown={(e) => {
            if (e.key !== 'Enter') return
            e.preventDefault()
            submit()
          }}
        />
      </div>

      {posted.map((c, i) => (
        <JotLine key={i} time="You">
          {c.text}
        </JotLine>
      ))}

      <div className="g-inline g-mt-3">
        <Btn size="sm" variant="primary" onClick={submit} disabled={!text.trim() || busy}>
          Post comment
        </Btn>
      </div>

      <p className="g-lede g-mt-3">
        Other people’s replies aren’t switched on yet. Anything you write here is public — anyone can read it.
      </p>
    </div>
  )
}
