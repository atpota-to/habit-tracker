// The one privacy sentence where an entry is written (the log sheet, a
// match's sheets): utils/trackerPageLog.js#privacyFor, told the group the
// tracker is in, as spaceStore has it (groupRowFor: your list, or a group
// opened from a link), so a group host's group its admins opened to anyone
// says anyone can read the entry rather than that only its members can.
//
//   const pv = useEntryPrivacy(tracker, 'match')   // { kind, text, open? }
import { spaceOf } from '../../state/trackerStore.js'
import { groupRowFor, useSpaces } from '../../state/spaceStore.js'
import { privacyFor } from '../../utils/trackerPageLog.js'

export function useEntryPrivacy(tracker, what) {
  const sp = useSpaces()
  const space = tracker ? spaceOf(tracker) : null
  const group = space ? groupRowFor(space, sp) : null
  return privacyFor(tracker, what, { group })
}
