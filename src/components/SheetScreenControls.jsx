import { useScreen, toggleKeepAwake, toggleFocus } from '../state/screenStore.js'
import { isWakeLockSupported } from '../utils/device.js'
import { pushToast } from '../state/toastStore.js'
import { haptic } from '../utils/haptics.js'

/**
 * The two screen words in a solo head's right slot — MULTITRACK §4 (words,
 * not widgets): "Keep awake" and "Focus". Both are real buttons carrying
 * `aria-pressed`; the chosen state is the ink underline `.mt-word--on` draws,
 * never a colour and never an icon.
 *
 * The wake lock itself is held by `useWakeLock()` in the host (keyed on
 * `keepAwake || focus`); these words only flip `state/screenStore.js`. Focus
 * sets `html.focus-mode`, which the chrome partial uses to get the top bar,
 * the clock strip and the dock out of the way.
 */
export default function SheetScreenControls() {
  const { keepAwake, focus } = useScreen()
  const wakeSupported = isWakeLockSupported()

  const onKeepAwake = () => {
    const on = toggleKeepAwake()
    haptic('medium')
    pushToast(on ? 'The screen will stay awake' : 'The screen can sleep again', 'info', 1800)
  }

  const onFocus = () => {
    const on = toggleFocus()
    haptic(on ? 'medium' : 'light')
  }

  return (
    <span className="mt-words mt-solo-screen">
      {wakeSupported ? (
        <button
          type="button"
          className={keepAwake ? 'mt-word mt-word--on' : 'mt-word'}
          aria-pressed={keepAwake}
          onClick={onKeepAwake}
        >
          Keep awake
        </button>
      ) : null}
      <button
        type="button"
        className={focus ? 'mt-word mt-word--on' : 'mt-word'}
        aria-pressed={focus}
        onClick={onFocus}
      >
        Focus
      </button>
    </span>
  )
}
