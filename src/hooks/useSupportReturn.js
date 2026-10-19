import { useEffect, useState } from 'react'
import { pushToast } from '../state/toastStore.js'

/**
 * The return from Stripe checkout. On mount it reads `?support=success` or
 * `?support=cancelled` off the address, says so in a toast, and strips
 * `support` and `session_id` from the address (replaceState, so Back doesn't
 * bring them back). Salvaged from `SupporterSection` (data-map §7.2).
 *
 * Returns the value it found ('success', 'cancelled', another string, or
 * null), so a caller can re-check supporter status after a success.
 */
export function useSupportReturn() {
  const [support, setSupport] = useState(null)
  useEffect(() => {
    try {
      const url = new URL(window.location.href)
      const value = url.searchParams.get('support')
      if (value === 'success') {
        pushToast('Thank you for supporting the app', 'success', 4000)
      } else if (value === 'cancelled') {
        pushToast('Checkout cancelled. No charge made.', 'info', 3000)
      }
      if (value) {
        url.searchParams.delete('support')
        url.searchParams.delete('session_id')
        window.history.replaceState({}, '', url.pathname + url.search + url.hash)
        setSupport(value)
      }
    } catch {
      /* no window or a malformed address: nothing to read */
    }
  }, [])
  return support
}
