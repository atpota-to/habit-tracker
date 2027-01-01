// Show older (Friends' feed, a profile's Check-ins): the cards it loads land
// above the button, out of sight of where focus is, so a hidden status says
// how many came ("18 older check-ins", WCAG 4.1.3), and when the last page
// takes the button away, focus moves to the first of them rather than
// <body>.
//
//   const older = useOlder({ count: cards.length, loading, load })
//   <ul ref={older.listRef}>…one <li> per card…</ul>
//   <Button onClick={older.load}>Show older</Button>
//   <span role="status" className="sr">
//     {older.said.text && <span key={older.said.n}>{older.said.text}</span>}
//   </span>
//
// `count` is the cards shown, `loading` true while a page is on its way,
// `load` asks for the next one. `said.n` makes the same words a new message.
// A row still closing up behind a card that left (ui/Presence) is not one of them.
import { useEffect, useRef, useState } from 'react'

export function useOlder({ count, loading, load }) {
  const before = useRef(null)
  const listRef = useRef(null)
  const [said, setSaid] = useState({ text: '', n: 0 })
  useEffect(() => {
    if (before.current == null || loading) return
    const from = before.current
    before.current = null
    const n = count - from
    if (n <= 0) return
    setSaid((x) => ({ text: `${n} older ${n === 1 ? 'check-in' : 'check-ins'}`, n: x.n + 1 }))
    const at = document.activeElement
    if (!at || at === document.body || !at.isConnected) [...(listRef.current?.children || [])].filter((el) => el.dataset.phase !== 'leaving')[from]?.querySelector('a[href], button')?.focus()
  }, [count, loading])
  return {
    listRef,
    said,
    load: (...args) => {
      before.current = count
      return load?.(...args)
    },
  }
}

export default useOlder
