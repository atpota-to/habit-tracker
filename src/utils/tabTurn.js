// One tab at a time on one name (the Web Locks API). The outbox's drain takes
// a record's turn before it sends one of its writes and keeps it until the
// answer: a newer write another tab queued waits for it, so the two reach the
// host in the order they were made.
//
//   const done = await takeTurn('tracker-write::…')
//   try { … } finally { done() }
//
// A tab the system put to sleep keeps its turn and may never end it (iOS
// freezes one in the background with its request out), so nobody waits longer
// than PATIENCE_MS: the turn is then taken from it. Without the API, every
// turn is free.

/** The longest a turn is waited for: over the 30 s the server gives a write (backend/vercel.json). */
export const PATIENCE_MS = 35 * 1000

/** Waits for `name`'s turn and takes it. → the function that ends it (again: nothing). Never fails. */
export async function takeTurn(name, { patience = PATIENCE_MS } = {}) {
  const locks = typeof navigator === 'undefined' ? null : navigator.locks
  if (!locks?.request) return () => {}
  const giveUp = new AbortController()
  const timer = setTimeout(() => giveUp.abort(), patience)
  const done = (await ask(locks, name, { signal: giveUp.signal })) || (await ask(locks, name, { steal: true }))
  clearTimeout(timer)
  return done || (() => {})
}

// Resolves with what ends the turn once it is given, or null when it isn't.
function ask(locks, name, options) {
  return new Promise((resolve) => {
    const held = () => new Promise((end) => resolve(() => end()))
    // Refused, given up on, or later taken from this tab.
    Promise.resolve()
      .then(() => locks.request(name, options, held))
      .catch(() => resolve(null))
  })
}
