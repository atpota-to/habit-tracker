import { useEffect, useState } from 'react'
import { Heart, BadgeCheck, Sparkles, Star, ExternalLink, Settings2 } from 'lucide-react'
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

// What a supporter gets — shown as a perks list. "Advanced features" is
// deliberately framed as coming soon.
const PERKS = [
  { icon: BadgeCheck, title: 'A supporter badge', body: 'A special badge on your profile — and your name and avatar stand out in feeds.' },
  { icon: Star, title: 'Credit in the app', body: 'A thank-you and a place among the people keeping this going.' },
  { icon: Sparkles, title: 'Advanced features', body: 'Early access to power-user features as they land.', soon: true },
]

// Top-of-settings section inviting optional financial support. Two paths:
// a recurring Stripe subscription (through the BFF backend) and a Patreon link.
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
        pushToast('Thank you for supporting the app 💛', 'success', 4000)
      } else if (support === 'cancelled') {
        pushToast('Checkout cancelled — no charge made', 'info', 3000)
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
      pushToast(e.message || 'Could not start checkout')
    }
  }

  const onManage = () => {
    try {
      openBillingPortal(oauthClient)
    } catch (e) {
      pushToast(e.message || 'Could not open billing')
    }
  }

  return (
    <div className="card stack support-card">
      <div className="row" style={{ gap: 8 }}>
        <Heart size={16} className="support-heart" />
        <div className="small strong secondary">Support the app</div>
        {isSupporter && (
          <span className="support-badge">
            <BadgeCheck size={13} /> Supporter
          </span>
        )}
      </div>

      <p className="tiny muted" style={{ marginTop: -4 }}>
        This is an independent app made by one indie creator. Supporting it is optional — but if you do, your
        contribution goes directly to running the app and its ongoing growth. Here’s what you’ll get:
      </p>

      <ul className="support-perks">
        {PERKS.map(({ icon: Icon, title, body, soon }) => (
          <li key={title}>
            <Icon size={16} className="support-perk-icon" />
            <div>
              <div className="support-perk-title">
                {title}
                {soon && <span className="support-soon">Coming soon</span>}
              </div>
              <div className="tiny muted">{body}</div>
            </div>
          </li>
        ))}
      </ul>

      {isSupporter ? (
        <>
          <p className="tiny muted">
            You’re a supporter — thank you 💛 {supporter?.tier ? `(${supporter.tier})` : ''}
          </p>
          {showStripe && supporter?.source === 'stripe' && (
            <button className="btn" onClick={onManage}>
              <Settings2 size={16} /> Manage support
            </button>
          )}
        </>
      ) : (
        <div className="stack" style={{ gap: 10 }}>
          {showStripe && (
            <div className="field">
              <Segmented
                value={plan}
                onChange={setPlan}
                options={[
                  { value: 'monthly', label: 'Monthly' },
                  { value: 'yearly', label: 'Yearly' },
                ]}
              />
              <button className="btn btn-primary" onClick={onSupport} disabled={loading}>
                <Heart size={16} /> {loading ? 'Starting…' : 'Support with Stripe'}
              </button>
            </div>
          )}

          {PATREON_URL && (
            <a className="btn" href={PATREON_URL} target="_blank" rel="noreferrer">
              <Star size={16} /> Support on Patreon <ExternalLink size={13} className="muted" />
            </a>
          )}

          {!showStripe && !PATREON_URL && (
            <p className="tiny muted">Support options are being set up — check back soon.</p>
          )}
        </div>
      )}

      {(showStripe || PATREON_URL) && (
        <p className="tiny muted">
          {showStripe && 'Recurring support is handled securely by Stripe; you can change or cancel anytime. '}
          {PATREON_URL && (showStripe ? 'Patreon is an alternative if you already have an account there.' : 'Support is handled through Patreon.')}
        </p>
      )}
    </div>
  )
}
