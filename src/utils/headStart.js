// A read begun before the part of a page that shows it is drawn.
//
// A challenge's page draws its board and its notes, and a check-in's its
// replies, only once the record itself has come back; but the address already
// says what to ask the index, so the page asks beside the record
// (`headStart`, through hooks/useHeadStart.js) and the part that shows the
// answer takes it (`pickUp`) instead of asking in its turn.
//
//   headStart(key, read)   begin `read()`, unless it is begun already; returns
//                          what lets go of it, for when the page has gone
//   pickUp(key, read)      the answer on its way or just in, else `read()`
//
// `read()` answers an object, with `failed` true where it didn't come back,
// and never throws. An answer is handed out once. What failed before anyone
// took it is let go of, and so is one nobody has taken in half a minute, so a
// reader that comes later, and every Try again, asks for itself. One still on
// its way after a moment (SHARE_MS) may never come: the reader asks beside it,
// and whichever comes first is the answer. The key names everything the answer
// depends on, whoever is asking included.
import { SHARE_MS } from './briefMemory.js'

const LIFE_MS = 30_000
const begun = new Map() // key → { answer, at, here }

const old = (e) => {
  const age = Date.now() - e.at
  return age < 0 || age > LIFE_MS
}

export function headStart(key, read) {
  for (const [k, e] of begun) if (old(e)) begun.delete(k)
  let mine = begun.get(key)
  const letGo = () => {
    if (begun.get(key) === mine) begun.delete(key)
  }
  if (mine) return letGo
  mine = { answer: read(), at: Date.now() }
  begun.set(key, mine)
  mine.answer.then((a) => {
    mine.here = true
    if (a?.failed) letGo()
  })
  return letGo
}

export function pickUp(key, read) {
  const e = begun.get(key)
  begun.delete(key)
  if (!e || old(e)) return read()
  return e.here || Date.now() - e.at < SHARE_MS ? e.answer : either(e.answer, read())
}

/** The first of two to come back, or the last where both failed. */
function either(a, b) {
  return new Promise((tell) => {
    let left = 2
    const heard = (x) => {
      left -= 1
      if (!x?.failed || !left) tell(x)
    }
    a.then(heard)
    b.then(heard)
  })
}
