import { useEffect } from 'react'

/**
 * Escape closes the TOP sheet, not the one underneath it.
 *
 * `Layout`'s shared backdrop owns Escape for every sheet in the uiStore
 * registry at once (mt/Sheet.jsx's docblock). A settings sub-sheet — the goal
 * editor, the fields editor, the emoji picker — is opened from inside a screen
 * and is not in that registry, so without this the key would close the screen
 * it is standing on. Listening in the CAPTURE phase at the document puts this
 * handler ahead of the shell's bubble-phase one, and stopping propagation
 * there keeps the event from ever reaching it.
 *
 * @param {boolean} open
 * @param {Function} onClose
 */
export function useEscapeClose(open, onClose) {
  useEffect(() => {
    if (!open) return undefined
    const onKey = (ev) => {
      if (ev.key !== 'Escape') return
      ev.stopPropagation()
      ev.preventDefault()
      if (onClose) onClose()
    }
    document.addEventListener('keydown', onKey, true)
    return () => document.removeEventListener('keydown', onKey, true)
  }, [open, onClose])
}

export default useEscapeClose
