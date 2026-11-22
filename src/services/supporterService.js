// Financial support for the app: recurring Stripe subscriptions (through the BFF
// backend) plus an optional Patreon link. The backend owns the Stripe price ids
// and supporter status (see backend/api/stripe/*), so the frontend just kicks
// off checkout/portal via form POST and reads status via the session token.

import { supabase } from './supabase.js'

const BACKEND_URL = (import.meta.env.VITE_BACKEND_URL || '').replace(/\/+$/, '')
const SUPPORTER_TABLE = 'trackerapp_supporters'

// Optional Patreon page. When unset, the section hides the Patreon option.
export const PATREON_URL = import.meta.env.VITE_PATREON_URL || ''

// Whether the Stripe path is wired up at all (needs a backend to POST to).
export const stripeEnabled = !!BACKEND_URL

// Submit a hidden form so the browser follows Stripe's 303 redirect. `fields`
// values are strings.
function postForm(action, fields) {
  const form = document.createElement('form')
  form.method = 'POST'
  form.action = action
  for (const [name, value] of Object.entries(fields)) {
    if (value == null) continue
    const input = document.createElement('input')
    input.type = 'hidden'
    input.name = name
    input.value = String(value)
    form.appendChild(input)
  }
  document.body.appendChild(form)
  form.submit()
}

// Begin a supporter subscription. `plan` is a plan name the backend maps to a
// Stripe price ("monthly" | "yearly"). Redirects to Stripe Checkout. The
// session token goes in a form field (a form POST can't set an Authorization
// header): the backend takes the DID that will wear the badge from the
// session, never from the form. The handle is only a label in Stripe.
// `user_did` is sent for a backend older than that rule, which read the DID
// from the form and would otherwise take a payment it couldn't attribute.
export function startCheckout(oauthClient, plan) {
  if (!BACKEND_URL) throw new Error('Support is not configured (VITE_BACKEND_URL).')
  const token = oauthClient?.sessionToken
  if (!token) throw new Error('Not signed in.')
  const session = oauthClient?.session
  postForm(`${BACKEND_URL}/api/stripe/create-checkout-session`, {
    plan,
    session_token: token,
    user_did: session?.did || '',
    user_handle: session?.handle || '',
  })
}

// Open the Stripe billing portal to manage/cancel support. The session token
// goes in a form field, as above.
export function openBillingPortal(oauthClient) {
  if (!BACKEND_URL) throw new Error('Support is not configured (VITE_BACKEND_URL).')
  const token = oauthClient?.sessionToken
  if (!token) throw new Error('Not signed in.')
  postForm(`${BACKEND_URL}/api/stripe/create-portal-session`, { session_token: token })
}

// Read the signed-in user's support info. Returns
//   { ok, supporter: { active, tier, source, sources } | null, stripeConfigured: bool | null }
// `supporter` is passed through as the backend sends it (support through any
// provider: Stripe, the iOS app's App Store subscription, Patreon; `sources`
// lists the ones active now).
// `ok` is true only for a status the backend actually answered (a 200 with a
// JSON body): then `supporter: null` means "not a supporter". A failed read
// (no backend or session, offline, a non-2xx such as a 503, a thrown fetch, a
// body that isn't JSON) is `ok: false`, and its `supporter: null` means
// unknown, so a caller keeps what it knew rather than reading "not a
// supporter". stripeConfigured is null when unknown for the same reason, so
// the UI can stay optimistic rather than hiding Stripe on a transient error.
export async function fetchSupportInfo(oauthClient) {
  const token = oauthClient?.sessionToken
  const unknown = { ok: false, supporter: null, stripeConfigured: null }
  if (!BACKEND_URL || !token) return unknown
  try {
    const res = await fetch(`${BACKEND_URL}/api/stripe/status`, {
      headers: { Authorization: `Bearer ${token}` },
    })
    if (!res.ok) return unknown
    const data = await res.json().catch(() => null)
    if (!data || typeof data !== 'object' || data.success === false) return unknown
    return {
      ok: true,
      supporter: data.supporter || null,
      stripeConfigured: typeof data.stripeConfigured === 'boolean' ? data.stripeConfigured : null,
    }
  } catch {
    return unknown
  }
}

// The active supporters among `dids` (the public badge: a view of `did` and
// `status` since sql/025, whatever the support was bought through), as a
// Set, or null when it couldn't be asked (no AppView configured, an error
// answer, a thrown fetch), so a caller can tell "not a supporter" from "don't
// know" and ask again later (hooks/useSupporters). feedService#loadSupporterSet
// is the lenient twin, an empty Set on any error, that feed enrichment uses.
export async function readSupporterSet(dids = []) {
  const unique = [...new Set((dids || []).filter((d) => typeof d === 'string' && d))]
  if (!supabase) return null
  if (!unique.length) return new Set()
  try {
    const { data, error } = await supabase.from(SUPPORTER_TABLE).select('did').eq('status', 'active').in('did', unique)
    if (error) return null
    return new Set((data || []).map((r) => r.did))
  } catch {
    return null
  }
}
