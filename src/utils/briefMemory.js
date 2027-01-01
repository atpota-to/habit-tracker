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
// none", so what went wrong is asked again the next time.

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
