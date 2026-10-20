// LevelWatcher: says so in a toast when the level genuinely rises
// ("Level 7 · Committed", with See it opening achievements), never a modal
// (data-map §5.3). Renders nothing.
//
// The derived level is unstable right after launch (the local derivation
// settles first, then the AppView XP can raise it), so it waits 1.5 s for the
// level to hold, and it never lowers `claimedLevel` from a transient reading.
// The first time (no claimedLevel) it adopts the level silently, and only
// after a load in this session came back complete (`loadedAt`): adopting from
// a snapshot or a failed read could write a progress record built on nothing
// (data-map §2.16). While a screen holds celebrations (the check-in cards,
// state/celebrationStore.js) a rise waits, and is said when the hold ends.
import { useEffect, useRef } from 'react'
import { useLeveling } from '../../hooks/useLeveling.js'
import { getTrackerState, markLevelClaimed } from '../../state/trackerStore.js'
import { useCelebrationsHeld } from '../../state/celebrationStore.js'
import { pushToast } from '../../state/toastStore.js'
import { titleForLevel, titleUnlockedBetween } from '../../utils/leveling.js'
import { openAchievements } from '../nav.js'

export default function LevelWatcher() {
  const { status, level, claimedLevel } = useLeveling()
  const held = useCelebrationsHeld()
  const claimedRef = useRef(claimedLevel)
  claimedRef.current = claimedLevel

  useEffect(() => {
    if (status !== 'ready' || typeof level !== 'number') return undefined
    // Held: wait (the first-time adoption is silent, so it needn't).
    if (held && claimedRef.current != null) return undefined
    const t = setTimeout(() => {
      if (!getTrackerState().loadedAt) return
      const claimed = claimedRef.current
      if (claimed == null) {
        markLevelClaimed(level)
        return
      }
      if (level > claimed) {
        const rank = titleUnlockedBetween(claimed, level) || titleForLevel(level)
        pushToast(`Level ${level} · ${rank}`, 'info', 8000, { label: 'See it', onAction: openAchievements })
        markLevelClaimed(level)
      }
    }, 1500)
    return () => clearTimeout(t)
  }, [status, level, held])

  return null
}
