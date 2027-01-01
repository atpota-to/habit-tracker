// What was read of somebody else, kept in memory for a few minutes, so a page
// that asks five things about one person looks them up once. In memory only: a
// reload, a sign-out and a switch of account start with none.
//
//   const people = briefMemory()
//   people.set(key, value)
//   people.get(key)          the value, or undefined once its time is up
//   people.drop(key, value)  forget it; only if it is still that one, when one
//                            is given (a newer answer may have taken its place)
//
// It holds answers alone. Whoever keeps one keeps no failure and no "there is
// none", so what went wrong is asked again the next time. A question still on
// its way is kept beside it, in `onTheWay()`.

/** A few minutes: long enough for a page and the next, short enough for a change to show. */
export const BRIEF_MS = 5 * 60_000

export function briefMemory({ life = BRIEF_MS, most = 1000, now = Date.now } = {}) {
  const held = new Map() // key → { value, at }, oldest first
  const fresh = (e) => {
    const age = now() - e.at
    // A clock set back makes no answer younger.
    return age >= 0 && age < life
  }
  return {
    get(key) {
      const e = held.get(key)
      if (!e) return undefined
      if (fresh(e)) return e.value
      held.delete(key)
      return undefined
    },
    set(key, value) {
      held.delete(key)
      held.set(key, { value, at: now() })
      if (held.size > most) held.delete(held.keys().next().value)
    },
    drop(key, value) {
      if (value === undefined || held.get(key)?.value === value) held.delete(key)
    },
  }
}

/** How long a question may be out and still be shared with whoever asks the same. */
export const SHARE_MS = 3000

/**
 * The questions on their way, so that parts of a page asking the same at once
 * ask it once: `set(key, answer)` keeps a promise until it settles, and
 * `get(key)` is it, or undefined. One out for longer than SHARE_MS is no
 * longer shared: the connection under it may have died, and a request nobody
 * will ever answer would take every later one with it, a Try again's and the
 * one made as the device comes back online included.
 */
export function onTheWay({ now = Date.now } = {}) {
  const out = new Map() // key → { answer, at }
  return {
    get(key) {
      const q = out.get(key)
      const age = q && now() - q.at
      return q && age >= 0 && age < SHARE_MS ? q.answer : undefined
    },
    set(key, answer) {
      const mine = { answer, at: now() }
      out.set(key, mine)
      const done = () => {
        if (out.get(key) === mine) out.delete(key)
      }
      answer.then(done, done)
    },
  }
}
