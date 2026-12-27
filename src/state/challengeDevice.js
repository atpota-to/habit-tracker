// What this device keeps of challenges, for each account (localStorage by DID):
// the notes you posted that no read has returned yet, and the public
// challenges read, so a joined one opens offline. They say whom you do things
// with, so they go when the account signs out here or is taken off the device
// (trackerStore's resetTrackers and forgetAccountOnDevice).
export const CHALLENGE_DEVICE_KEYS = {
  notes: (did) => `tracker-challenge-notes-${did}`,
  reads: (did) => `tracker-challenges-read-${did}`,
}

// The accounts forgotten since the page opened: a read or a post still on its
// way must not put theirs back. Signing in again opens the page anew.
const forgotten = new Set()

/** What is kept under `kind`, by challenge uri; {} for nothing. */
export function keptChallenges(kind, did) {
  if (!did) return {}
  try {
    const raw = JSON.parse(localStorage.getItem(CHALLENGE_DEVICE_KEYS[kind](did)) || '{}')
    return raw && typeof raw === 'object' ? raw : {}
  } catch {
    return {}
  }
}

export function keepChallenges(kind, did, all) {
  if (!did || forgotten.has(did)) return
  try {
    localStorage.setItem(CHALLENGE_DEVICE_KEYS[kind](did), JSON.stringify(all))
  } catch {}
}

export function forgetChallengesOnDevice(did) {
  if (!did) return
  forgotten.add(did)
  try {
    for (const key of Object.values(CHALLENGE_DEVICE_KEYS)) localStorage.removeItem(key(did))
  } catch {}
}
