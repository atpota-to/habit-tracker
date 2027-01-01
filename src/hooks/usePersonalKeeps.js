// Can these records be kept in your private space (D-47)? `keys` name them in
// TRACKER_COLLECTIONS. False where spaces don't work here, and for a sign-in
// whose permission doesn't list them yet (state/spaceStore.js#personalKeeps).
// Whether the space has been made is another question: make it first.
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { personalKeeps, useSpaces } from '../state/spaceStore.js'

export function usePersonalKeeps(...keys) {
  const { supported } = useSpaces()
  return !!supported && personalKeeps(...keys.map((k) => TRACKER_COLLECTIONS[k]))
}

export default usePersonalKeeps
