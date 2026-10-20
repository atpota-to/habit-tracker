import { useEffect } from 'react'

/**
 * useEscapeClose(open, onClose): Escape folds an in-place expansion (a
 * picker, a confirm under a row) while `open`. It listens in the CAPTURE
 * phase on the document and stops the key there, so nothing underneath (a
 * sheet, a dialog, the shortcut layer) also reacts to it.
 *
 * Salvaged from the legacy `components/settings/useEscapeClose.js`.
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
