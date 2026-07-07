import { Sun, Maximize2, Minimize2 } from 'lucide-react'
import { useScreen, toggleKeepAwake, toggleFocus } from '../state/screenStore.js'
import { isWakeLockSupported } from '../utils/device.js'
import { pushToast } from '../state/toastStore.js'
import { haptic } from '../utils/haptics.js'

// The two screen toggles that sit in a tracker sheet's header (before the close
// X): keep-screen-awake (device-remembered) and focus / full-screen mode. Shared
// across the detail sheet and the game scorecard sheet via Sheet's `headerActions`.
// The actual wake lock is held by useWakeLock() in the host sheet, keyed on
// `keepAwake || focus`; these buttons only flip the store.
export default function SheetScreenControls() {
  const { keepAwake, focus } = useScreen()
  const wakeSupported = isWakeLockSupported()

  const onKeepAwake = () => {
    const on = toggleKeepAwake()
    haptic('medium')
    pushToast(on ? 'Screen will stay awake' : 'Screen can sleep again', 'info', 1800)
  }

  const onFocus = () => {
    const on = toggleFocus()
    haptic(on ? 'medium' : 'light')
  }

  return (
    <>
      {wakeSupported && (
        <button
          type="button"
          className={`btn btn-icon btn-ghost${keepAwake ? ' is-on' : ''}`}
          onClick={onKeepAwake}
          aria-pressed={keepAwake}
          aria-label={keepAwake ? 'Let the screen sleep' : 'Keep the screen awake'}
          title={keepAwake ? 'Keep awake: on' : 'Keep screen awake'}
        >
          <Sun size={18} />
        </button>
      )}
      <button
        type="button"
        className={`btn btn-icon btn-ghost${focus ? ' is-on' : ''}`}
        onClick={onFocus}
        aria-pressed={focus}
        aria-label={focus ? 'Exit focus mode' : 'Enter focus mode'}
        title={focus ? 'Exit focus' : 'Focus mode'}
      >
        {focus ? <Minimize2 size={18} /> : <Maximize2 size={18} />}
      </button>
    </>
  )
}
