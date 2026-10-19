import { useCallback, useEffect, useState } from 'react'
import { useAuth } from './useAuth.js'
import { pushToast } from '../state/toastStore.js'
import {
  PATREON_URL,
  stripeEnabled,
  startCheckout,
  openBillingPortal,
  fetchSupportInfo,
} from '../services/supporterService.js'

/**
 * Your supporter status and the two ways to change it. Salvaged from
 * `SupporterSection` (data-map §7.2).
 *
 * - Reads the status from the backend when you are signed in, and again 3 s
 *   later (the Stripe webhook can lag a moment behind checkout).
 * - `stripeConfigured` is null while unknown: the Stripe path stays offered
 *   (`showStripe`) unless the backend says it is not set up.
 * - `support(plan)` ('monthly' | 'yearly') starts checkout, a full-page
 *   redirect; signed out it toasts instead. `manage()` opens the billing
 *   portal. Both toast an error rather than throw.
 *
 * Returns `{ supporter, isSupporter, stripeConfigured, showStripe,
 * patreonUrl, starting, support, manage }`. `supporter` is `{ active, tier,
 * source }` or null.
 */
export function useSupportInfo() {
  const { oauthClient, isAuthenticated } = useAuth()
  const [supporter, setSupporter] = useState(null)
  const [stripeConfigured, setStripeConfigured] = useState(null)
  const [starting, setStarting] = useState(false)

  useEffect(() => {
    if (!isAuthenticated) {
      setSupporter(null)
      return undefined
    }
    let alive = true
    const load = () =>
      fetchSupportInfo(oauthClient).then((info) => {
        if (!alive) return
        setSupporter(info.supporter)
        if (info.stripeConfigured != null) setStripeConfigured(info.stripeConfigured)
      })
    load()
    const t = setTimeout(load, 3000)
    return () => {
      alive = false
      clearTimeout(t)
    }
  }, [isAuthenticated, oauthClient])

  const support = useCallback(
    (plan = 'monthly') => {
      if (!isAuthenticated) {
        pushToast('Sign in first to become a supporter', 'info', 3000)
        return
      }
      try {
        setStarting(true)
        startCheckout(oauthClient, plan)
      } catch (e) {
        setStarting(false)
        pushToast(e?.message || 'Could not start checkout', 'error')
      }
    },
    [isAuthenticated, oauthClient],
  )

  const manage = useCallback(() => {
    try {
      openBillingPortal(oauthClient)
    } catch (e) {
      pushToast(e?.message || 'Could not open billing', 'error')
    }
  }, [oauthClient])

  return {
    supporter,
    isSupporter: !!supporter?.active,
    stripeConfigured,
    showStripe: stripeEnabled && stripeConfigured !== false,
    patreonUrl: PATREON_URL,
    starting,
    support,
    manage,
  }
}
