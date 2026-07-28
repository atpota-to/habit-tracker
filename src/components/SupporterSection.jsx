import { useEffect, useState } from 'react'
import { Heart, ExternalLink, Settings2 } from 'lucide-react'
import Section from './grain/Section.jsx'
import Row, { Group } from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { pushToast } from '../state/toastStore.js'
import Segmented from './Segmented.jsx'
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
  { title: 'Supporter badge', body: 'A badge on your profile; your name stands out in feeds.' },
  { title: 'Credit in the app', body: 'A place among the people keeping this going.' },
  { title: 'Advanced features', body: 'Early access to new power-user features. Coming soon.' },
]

// Top-of-settings section inviting optional financial support. Two paths:
// a recurring Stripe subscription (through the BFF backend) and a Patreon link.
//
// GRAIN: a labelled section of hairline rows. The perks are rows, not a card
// with tinted icons, and the one primary action is a bordered rectangle.
export default function SupporterSection() {
  const { oauthClient, isAuthenticated } = useAuth()
  const [plan, setPlan] = useState('monthly')
  const [supporter, setSupporter] = useState(null)
  // null = unknown (stay optimistic); false = backend says Stripe is off.
  const [stripeConfigured, setStripeConfigured] = useState(null)
  const [loading, setLoading] = useState(false)

  // Handle the return from Stripe checkout (success/cancel), then refresh status.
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

  // Load current supporter status (the webhook may lag a moment after checkout,
  // so re-check shortly after a successful return).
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
    // The webhook can lag a beat behind a fresh checkout, so re-check once.
    const t = setTimeout(load, 3000)
    return () => {
      alive = false
      clearTimeout(t)
    }
  }, [isAuthenticated, oauthClient])

  const isSupporter = supporter?.active
  // Show the Stripe path unless the backend explicitly reports it's not set up.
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
    <Section label="Support the app">
      <p className="g-lede g-mb-4">
        One person builds this app. Support is optional and goes straight to running it.
      </p>

      <Group>
        {isSupporter && <Row label="Status" value={supporter?.tier ? `Supporter · ${supporter.tier}` : 'Supporter'} />}
        {PERKS.map((p) => (
          <Row key={p.title} units={2} label={p.title} sub={p.body} />
        ))}
      </Group>

      {isSupporter ? (
        <div className="g-mt-4">
          <p className="g-lede">You’re a supporter. Thank you.</p>
          {showStripe && supporter?.source === 'stripe' && (
            <div className="g-mt-3">
              <Btn icon={<Settings2 size={16} />} onClick={onManage}>
                Manage support
              </Btn>
            </div>
          )}
        </div>
      ) : (
        <div className="g-stack g-mt-4">
          {showStripe && (
            <>
              <Segmented
                value={plan}
                onChange={setPlan}
                ariaLabel="Billing period"
                block
                options={[
                  { value: 'monthly', label: 'Monthly' },
                  { value: 'yearly', label: 'Yearly' },
                ]}
              />
              <Btn variant="primary" block icon={<Heart size={16} />} onClick={onSupport} disabled={loading} loading={loading}>
                {loading ? 'Starting…' : 'Support with Stripe'}
              </Btn>
            </>
          )}

          {PATREON_URL && (
            <Btn block href={PATREON_URL} target="_blank" rel="noreferrer" icon={<ExternalLink size={16} />}>
              Support on Patreon
            </Btn>
          )}

          {!showStripe && !PATREON_URL && (
            <p className="g-lede">Support options are being set up. Check back soon.</p>
          )}
        </div>
      )}

      {(showStripe || PATREON_URL) && (
        <p className="g-lede g-mt-3">
          {showStripe && 'Stripe handles recurring support; change or cancel anytime. '}
          {PATREON_URL && (showStripe ? 'Patreon works too if you have an account there.' : 'Support runs through Patreon.')}
        </p>
      )}
    </Section>
  )
}
