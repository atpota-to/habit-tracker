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
// than PATIENCE_MS: its turns are then taken from it. Without the API, every
// turn is free.

/** The longest a turn is waited for: over the 30 s the server gives a write (backend/vercel.json). */
export const PATIENCE_MS = 35 * 1000

/** Waits for `name`'s turn and takes it. → the function that ends it (again: nothing). Never fails. */
export const takeTurn = (name, options) => takeTurns([name], options)

/**
 * The turn on each of `names`, for what writes them all in one request. Asked
 * for one after another, and in one order whoever asks: no two tabs each keep
 * what the other waits for. → the function that ends them all
 */
export async function takeTurns(names, { patience = PATIENCE_MS } = {}) {
  const locks = typeof navigator === 'undefined' ? null : navigator.locks
  if (!locks?.request) return () => {}
  const ends = []
  for (const name of [...names].sort()) ends.push(await take(locks, name, patience))
  return () => ends.forEach((end) => end?.())
}

async function take(locks, name, patience) {
  const giveUp = new AbortController()
  const timer = setTimeout(() => giveUp.abort(), patience)
  const end = await ask(locks, name, { signal: giveUp.signal })
  clearTimeout(timer)
  if (end) return end
  // The tab that keeps it is asleep, and so are its other turns, one for each
  // write of a request of many: they end with this one, or each would be
  // waited for as long.
  const held = (await locks.query?.().catch(() => null))?.held || []
  const its = held.find((l) => l.name === name)?.clientId
  const kind = name.slice(0, name.indexOf('::') + 2)
  for (const l of held) if (its && l.clientId === its && l.name !== name && l.name.startsWith(kind)) ask(locks, l.name, { steal: true }).then((done) => done?.())
  return ask(locks, name, { steal: true })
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
