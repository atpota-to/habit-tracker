import { useState } from 'react'
import { Send } from 'lucide-react'
import { postComment } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'

// Post a comment/reply on a subject (challenge/tracker). Your own posts show
// immediately; others' replies surface via the AppView once the consumer is
// deployed (and the subject's author gets a notification).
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
    <div className="field">
      <label>Comments</label>
      <div className="comment-compose">
        <input
          className="input"
          placeholder="Write a comment…"
          value={text}
          onChange={(e) => setText(e.target.value)}
          onKeyDown={(e) => e.key === 'Enter' && submit()}
        />
        <button className="btn btn-primary" onClick={submit} disabled={!text.trim() || busy} aria-label="Post comment">
          <Send size={16} />
        </button>
      </div>
      {posted.map((c, i) => (
        <div key={i} className="comment-mine">
          <span className="tiny strong secondary">You</span> {c.text}
        </div>
      ))}
      <p className="tiny muted">Replies from others appear here once the AppView is live. Comments are public AT Protocol records.</p>
    </div>
  )
}
