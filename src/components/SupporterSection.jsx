import { useEffect, useState } from 'react'
import Row, { Group, Section } from './mt/Row.jsx'
import Words from './mt/Words.jsx'
import Btn from './mt/Btn.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { pushToast } from '../state/toastStore.js'
import {
  PATREON_URL,
  stripeEnabled,
  startCheckout,
  openBillingPortal,
  fetchSupportInfo,
} from '../services/supporterService.js'

// What a supporter gets. "Advanced features" is deliberately framed as coming
// soon — the copy stays honest about what exists today.
const PERKS = [
  ['Supporter badge', 'Beside your name'],
  ['Credit in the app', 'Among the people funding it'],
  ['Advanced features', 'Early access. Coming soon'],
]

const PLAN_WORDS = [
  { id: 'monthly', label: 'Monthly' },
  { id: 'yearly', label: 'Yearly' },
]

// Optional financial support. Two paths: a recurring Stripe subscription
// (through the BFF backend) and a Patreon link.
//
// MULTITRACK: rows and words. The billing period is a pair of words, the perks
// are rows, and there is exactly one ink button — the ask itself. The whole
// section degrades to a sentence when neither path is configured.
export default function SupporterSection() {
  const { oauthClient, isAuthenticated } = useAuth()
  const [plan, setPlan] = useState('monthly')
  const [supporter, setSupporter] = useState(null)
  // null = unknown (stay optimistic); false = the backend says Stripe is off.
  const [stripeConfigured, setStripeConfigured] = useState(null)
  const [loading, setLoading] = useState(false)

  // Handle the return from Stripe checkout (success/cancel), then refresh.
  useEffect(() => {
    try {
      const url = new URL(window.location.href)
      const support = url.searchParams.get('support')
      if (support === 'success') {
        pushToast('Thank you for supporting the app', 'success', 4000)
      } else if (support === 'cancelled') {
        pushToast('Checkout cancelled. No charge made.', 'info', 3000)
      }
      if (support) {
        url.searchParams.delete('support')
        url.searchParams.delete('session_id')
        window.history.replaceState({}, '', url.pathname + url.search + url.hash)
      }
    } catch {}
  }, [])

  // Load current supporter status (the webhook may lag a moment after
  // checkout, so re-check shortly after a successful return).
  useEffect(() => {
    if (!isAuthenticated) {
      setSupporter(null)
      return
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

  const isSupporter = supporter?.active
  // Show the Stripe path unless the backend explicitly reports it is not set up.
  const showStripe = stripeEnabled && stripeConfigured !== false

  const onSupport = () => {
    if (!isAuthenticated) {
      pushToast('Sign in first to become a supporter', 'info', 3000)
      return
    }
    try {
      setLoading(true)
      startCheckout(oauthClient, plan)
    } catch (e) {
      setLoading(false)
      pushToast(e.message || 'Could not start checkout', 'error')
    }
  }

  const onManage = () => {
    try {
      openBillingPortal(oauthClient)
    } catch (e) {
      pushToast(e.message || 'Could not open billing', 'error')
    }
  }

  return (
    <Section label="Support the app" note="optional, and cancellable anytime">
      <Group>
        {isSupporter ? (
          <Row k="Status" v={supporter?.tier ? `Supporter · ${supporter.tier}` : 'Supporter'} />
        ) : null}
        {PERKS.map(([k, v]) => (
          <Row key={k} k={k} v={v} />
        ))}
        {showStripe && !isSupporter ? (
          <Row>
            <span className="mt-row-k">Plan</span>
            <Words value={plan} onChange={setPlan} options={PLAN_WORDS} ariaLabel="Billing period" />
            <span className="mt-row-t" aria-hidden="true" />
          </Row>
        ) : null}
        {PATREON_URL ? (
          <Row
            k="Patreon"
            v="Support through Patreon instead"
            t={
              <a className="mt-word" href={PATREON_URL} target="_blank" rel="noreferrer">
                Open Patreon ›
              </a>
            }
          />
        ) : null}
      </Group>

      {isSupporter ? (
        <div className="mt-mt-3">
          <p className="mt-copy mt-dim">You are a supporter. Thank you.</p>
          {showStripe && supporter?.source === 'stripe' ? (
            <div className="mt-mt-2">
              <Btn variant="line" onClick={onManage}>
                Manage support
              </Btn>
            </div>
          ) : null}
        </div>
      ) : showStripe ? (
        <div className="mt-mt-3">
          <Btn onClick={onSupport} disabled={loading}>
            {loading ? 'Starting…' : `Support ${plan === 'yearly' ? 'yearly' : 'monthly'}`}
          </Btn>
        </div>
      ) : !PATREON_URL ? (
        <div className="mt-note">Support options are being set up. Check back soon.</div>
      ) : null}

      <div className="mt-note">
        One person builds this app. Support goes straight to running it, and you can change or cancel it at any
        time.
      </div>
    </Section>
  )
}
