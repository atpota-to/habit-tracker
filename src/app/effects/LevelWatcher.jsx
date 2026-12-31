// LevelWatcher: says so in a toast when the level genuinely rises
// ("Level 7 · Committed", with See it opening achievements), never a modal
// (data-map §5.3). Renders nothing.
//
// The derived level is unstable right after launch (the local derivation
// settles first, then the AppView XP can raise it), so it waits 1.5 s for the
// level to hold. What is said, what is taken without a word and what is kept
// of it is utils/levelClaim.js, and nothing happens until a load in this
// session came back complete (`loadedAt`): a mark made from a snapshot or a
// failed read could write a progress record built on nothing (data-map §2.16).
// While a screen holds celebrations (the check-in cards,
// state/celebrationStore.js) a rise waits, and is said when the hold ends.
import { useEffect, useRef } from 'react'
import { useLeveling } from '../../hooks/useLeveling.js'
import { getTrackerState, markLevelClaimed, markLevelSaid } from '../../state/trackerStore.js'
import { useCelebrationsHeld } from '../../state/celebrationStore.js'
import { pushToast } from '../../state/toastStore.js'
import { titleForLevel, titleUnlockedBetween } from '../../utils/leveling.js'
import { claimStep } from '../../utils/levelClaim.js'
import { openAchievements } from '../nav.js'

export default function LevelWatcher() {
  const { status, level, publicLevel, claimedLevel, levelSaid } = useLeveling()
  const held = useCelebrationsHeld()
  const marks = useRef(null)
  marks.current = { record: claimedLevel ?? null, device: levelSaid ?? null }

  useEffect(() => {
    if (status !== 'ready' || typeof level !== 'number') return undefined
    // Held: wait (the first-time adoption is silent, so it needn't).
    if (held && (marks.current.record != null || marks.current.device != null)) return undefined
    const t = setTimeout(() => {
      const step = claimStep({ level, publicLevel, ...marks.current, loaded: !!getTrackerState().loadedAt })
      if (step.say) {
        const rank = titleUnlockedBetween(step.from, level) || titleForLevel(level)
        pushToast(`Level ${level} · ${rank}`, 'info', 8000, { label: 'See it', onAction: openAchievements })
      }
      if (step.device != null) markLevelSaid(step.device)
      if (step.record != null) markLevelClaimed(step.record)
    }, 1500)
    return () => clearTimeout(t)
  }, [status, level, publicLevel, held])

  return null
}
