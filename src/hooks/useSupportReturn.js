import { useEffect, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { pushToast } from '../state/toastStore.js'
import { openBillingPortal } from '../services/supporterService.js'
import { ALREADY_SUPPORTER, beginCheckout, recheckSupportAfterCheckout } from './useSupportInfo.js'

/**
 * The return from Stripe checkout, or from a support step the backend sent
 * back (data-map §3.11). Stripe sends you back to
 * `/settings?support=success&session_id=…` or `?support=cancelled`; the
 * backend's checkout and billing-portal endpoints, reached by a form POST,
 * send you back to `?support=error&reason=<code>&from=checkout|manage[&plan=…]`
 * when they can't go on to Stripe, or `?support=already` when checkout was
 * refused to an account that already pays (backend lib/stripe#supportReturnUrl).
 * On mount this reads the value, says so in a toast (with Try again where
 * trying again can help), and strips those params from the address
 * (replaceState, so Back doesn't bring them back). After a success it reads
 * your supporter status again a few times
 * (hooks/useSupportInfo#recheckSupportAfterCheckout), since the webhook that
 * records it can land after the first read; the Support row says
 * "Supporter" once it has. Salvaged from `SupporterSection` (§7.2).
 *
 * Returns the value it found ('success', 'cancelled', 'error', 'already',
 * another string, or null).
 */

const PLANS = ['monthly', 'yearly']
const RETURN_PARAMS = ['support', 'session_id', 'reason', 'from', 'plan']

/**
 * Pure: what a return address says, from its query (URLSearchParams). Null
 * without `support`; else `{ value, message, type, ttl, again, recheck }`,
 * where `message` is null for a value it doesn't know, `again` is what Try
 * again repeats (`{ from: 'checkout', plan }` or `{ from: 'manage' }`) or
 * null, and `recheck` asks for the status again after a success.
 */
export function supportReturnNote(params) {
  const value = params.get('support')
  if (!value) return null
  const note = (message, type = 'info', ttl = 4000, again = null, recheck = false) => ({ value, message, type, ttl, again, recheck })
  if (value === 'success') return note('Thank you for supporting the app. Your badge shows once the payment is confirmed.', 'info', 6000, null, true)
  if (value === 'cancelled') return note('Checkout cancelled. Nothing was charged.')
  if (value === 'already') return note(ALREADY_SUPPORTER, 'info', 5000)
  if (value !== 'error') return note(null)
  const reason = params.get('reason')
  if (params.get('from') === 'manage') {
    if (reason === 'signed_out') return note('Sign in again to manage your support.', 'error', 6000)
    if (reason === 'not_found') return note('This account has no Stripe billing to manage.', 'error', 6000)
    return note('Couldn’t open your billing.', 'error', 6000, { from: 'manage' })
  }
  if (reason === 'signed_out') return note('Sign in again to start checkout. Nothing was charged.', 'error', 6000)
  const plan = PLANS.includes(params.get('plan')) ? params.get('plan') : null
  return note('Couldn’t start checkout. Nothing was charged.', 'error', 6000, plan ? { from: 'checkout', plan } : null)
}

export function useSupportReturn() {
  const [support, setSupport] = useState(null)
  const { oauthClient } = useAuth() || {}
  // Try again runs later, with whatever client is current then.
  const clientRef = useRef(oauthClient)
  clientRef.current = oauthClient
  useEffect(() => {
    try {
      const url = new URL(window.location.href)
      const found = supportReturnNote(url.searchParams)
      if (!found) return
      if (found.message) {
        const { again } = found
        const action = again
          ? {
              label: 'Try again',
              onAction: () => {
                if (again.from === 'checkout') return beginCheckout(clientRef.current, again.plan)
                try {
                  openBillingPortal(clientRef.current)
                } catch (e) {
                  pushToast(e?.message || 'Couldn’t open your billing.', 'error')
                }
              },
            }
          : null
        pushToast(found.message, found.type, found.ttl, action)
      }
      // Not stopped on unmount: the reads are shared, and StrictMode's
      // second mount finds the address already cleaned.
      if (found.recheck) recheckSupportAfterCheckout()
      for (const name of RETURN_PARAMS) url.searchParams.delete(name)
      window.history.replaceState(window.history.state, '', url.pathname + url.search + url.hash)
      setSupport(found.value)
    } catch {
      /* no window or a malformed address: nothing to read */
    }
  }, [])
  return support
}
