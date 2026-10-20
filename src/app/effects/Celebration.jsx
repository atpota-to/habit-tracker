// Celebration: a completion (state/celebrationStore.js, fed by GoalWatcher)
// becomes a haptic and a toast, so it is announced through the one polite
// live region and never blocks a tap (data-map §5.3). No confetti, no
// overlay. A completion taken back while its toast is up (`retracted`) takes
// the toast down with it, so "Goal reached" never sits beside "A change
// couldn't be saved and was reverted.". Renders nothing itself.
import { useEffect, useRef } from 'react'
import { clearCelebration, useCelebration } from '../../state/celebrationStore.js'
import { dismissToast, pushToast } from '../../state/toastStore.js'
import { haptic } from '../../utils/haptics.js'

export default function Celebration() {
  const { pending, retracted } = useCelebration()
  const handled = useRef(null)
  const shown = useRef(null) // { id, toast }: the last celebration said

  useEffect(() => {
    if (!pending || handled.current === pending.id) return
    handled.current = pending.id
    haptic('celebrate')
    shown.current = { id: pending.id, toast: pushToast(pending.title, 'success', 4000) }
    clearCelebration()
  }, [pending])

  useEffect(() => {
    if (retracted == null || shown.current?.id !== retracted) return
    dismissToast(shown.current.toast)
    shown.current = null
  }, [retracted])

  return null
}
