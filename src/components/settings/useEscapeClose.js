import { useEffect } from 'react'

/**
 * Escape folds an IN-PLACE expansion — the emoji picker, the delete confirm
 * under Settings' Delete row — never the page it stands on (a page is left by
 * Back). Listening in the CAPTURE phase at the document keeps the key from
 * reaching anything under the expansion while it is open.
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
