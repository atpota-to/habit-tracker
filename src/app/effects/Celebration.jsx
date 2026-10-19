// Celebration: a completion (state/celebrationStore.js, fed by GoalWatcher)
// becomes a haptic and a toast, so it is announced through the one polite
// live region and never blocks a tap (data-map §5.3). No confetti, no
// overlay. Renders nothing itself.
import { useEffect, useRef } from 'react'
import { clearCelebration, useCelebration } from '../../state/celebrationStore.js'
import { pushToast } from '../../state/toastStore.js'
import { haptic } from '../../utils/haptics.js'

export default function Celebration() {
  const { pending } = useCelebration()
  const handled = useRef(null)

  useEffect(() => {
    if (!pending || handled.current === pending.id) return
    handled.current = pending.id
    haptic('celebrate')
    pushToast(pending.title, 'success', 4000)
    clearCelebration()
  }, [pending])

  return null
}
