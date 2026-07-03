import { useEffect, useRef } from 'react'
import { useLeveling } from '../hooks/useLeveling.js'
import { markLevelClaimed } from '../state/trackerStore.js'
import { openLevelUp } from '../state/levelStore.js'
import { schemesUnlockedBetween, titleUnlockedBetween, titleForLevel } from '../utils/leveling.js'

// Watches the derived level against the persisted `claimedLevel` and fires the
// level-up celebration when it genuinely advances. Renders nothing — a
// side-effect bridge.
//
// The derived level is UNSTABLE right after a launch: the local derivation
// settles first, then the authoritative AppView XP (and referral XP) load and can
// bump it up. So we DEBOUNCE — only act once the level has held steady briefly —
// and we NEVER lower `claimedLevel` from a transient reading. (The old auto-lower
// branch did exactly that: a momentary low reading dropped claimedLevel, and when
// the real level loaded back it read as a fresh level-up and replayed the popup on
// every open.) First-run (no claimedLevel) adopts the settled level silently. Only
// a real forward crossing celebrates; a genuine dip is left alone.
export default function LevelWatcher() {
  const { status, level, claimedLevel } = useLeveling()
  // Read the latest claimedLevel without re-arming the debounce when our own
  // markLevelClaimed write flows back through the store.
  const claimedRef = useRef(claimedLevel)
  claimedRef.current = claimedLevel

  useEffect(() => {
    if (status !== 'ready' || typeof level !== 'number') return
    const t = setTimeout(() => {
      const claimed = claimedRef.current
      if (claimed == null) {
        markLevelClaimed(level) // adopt the settled level silently, once
        return
      }
      if (level > claimed) {
        openLevelUp({
          from: claimed,
          to: level,
          title: titleForLevel(level),
          newTitle: titleUnlockedBetween(claimed, level),
          schemes: schemesUnlockedBetween(claimed, level),
        })
        markLevelClaimed(level)
      }
      // Deliberately no `else if (level < claimed)` — never lower claimedLevel
      // from a (possibly transient) dip; that replayed the celebration on launch.
    }, 1500)
    return () => clearTimeout(t)
  }, [status, level])

  return null
}
