import { useEffect } from 'react'
import { useLeveling } from '../hooks/useLeveling.js'
import { markLevelClaimed } from '../state/trackerStore.js'
import { openLevelUp } from '../state/levelStore.js'
import { schemesUnlockedBetween, titleUnlockedBetween, titleForLevel } from '../utils/leveling.js'

// Watches the derived level against the persisted `claimedLevel` and fires the
// level-up celebration when it advances. Renders nothing — a side-effect bridge.
//
// First-run (no claimedLevel yet, e.g. an existing account adopting the feature)
// silently initializes claimedLevel to the current level so we don't retroactively
// celebrate a level the user "already had". A shrinking level (records deleted)
// lowers claimedLevel quietly. Only a genuine forward crossing celebrates.
export default function LevelWatcher() {
  const { status, level, claimedLevel } = useLeveling()

  useEffect(() => {
    if (status !== 'ready') return
    if (claimedLevel == null) {
      markLevelClaimed(level) // adopt current level silently
      return
    }
    if (level > claimedLevel) {
      openLevelUp({
        from: claimedLevel,
        to: level,
        title: titleForLevel(level),
        newTitle: titleUnlockedBetween(claimedLevel, level),
        schemes: schemesUnlockedBetween(claimedLevel, level),
      })
      markLevelClaimed(level)
    } else if (level < claimedLevel) {
      markLevelClaimed(level)
    }
  }, [status, level, claimedLevel])

  return null
}
