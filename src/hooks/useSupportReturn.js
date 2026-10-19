import { useEffect, useState } from 'react'
import { pushToast } from '../state/toastStore.js'
import { recheckSupportAfterCheckout } from './useSupportInfo.js'

/**
 * The return from Stripe checkout (data-map §3.11). Stripe sends you back to
 * `/settings?support=success&session_id=…` or `?support=cancelled`; on mount
 * this reads the value, says so in a toast, and strips `support` and
 * `session_id` from the address (replaceState, so Back doesn't bring them
 * back). After a success it reads your supporter status again a few times
 * (hooks/useSupportInfo#recheckSupportAfterCheckout), since the webhook that
 * records it can land after the first read; the Support row says
 * "Supporter" once it has. Salvaged from `SupporterSection` (§7.2).
 *
 * Returns the value it found ('success', 'cancelled', another string, or
 * null).
 */
export function useSupportReturn() {
  const [support, setSupport] = useState(null)
  useEffect(() => {
    try {
      const url = new URL(window.location.href)
      const value = url.searchParams.get('support')
      if (value === 'success') {
        pushToast('Thank you for supporting the app. Your badge shows once the payment is confirmed.', 'info', 6000)
        // Not stopped on unmount: the reads are shared, and StrictMode's
        // second mount finds the address already cleaned.
        recheckSupportAfterCheckout()
      } else if (value === 'cancelled') {
        pushToast('Checkout cancelled. Nothing was charged.', 'info', 4000)
      }
      if (value) {
        url.searchParams.delete('support')
        url.searchParams.delete('session_id')
        window.history.replaceState(window.history.state, '', url.pathname + url.search + url.hash)
        setSupport(value)
      }
    } catch {
      /* no window or a malformed address: nothing to read */
    }
  }, [])
  return support
}
