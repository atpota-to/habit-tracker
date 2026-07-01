// Financial support for the app: recurring Stripe subscriptions (through the BFF
// backend) plus an optional Patreon link. The backend owns the Stripe price ids
// and supporter status (see backend/api/stripe/*), so the frontend just kicks
// off checkout/portal via form POST and reads status via the session token.

const BACKEND_URL = (import.meta.env.VITE_BACKEND_URL || '').replace(/\/+$/, '')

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
// Stripe price ("monthly" | "yearly"). Redirects to Stripe Checkout.
export function startCheckout(oauthClient, plan) {
  if (!BACKEND_URL) throw new Error('Support is not configured (VITE_BACKEND_URL).')
  const session = oauthClient?.session
  postForm(`${BACKEND_URL}/api/stripe/create-checkout-session`, {
    plan,
    user_did: session?.did || '',
    user_handle: session?.handle || '',
  })
}

// Open the Stripe billing portal to manage/cancel support. The session token
// goes in a form field (a form POST can't set an Authorization header).
export function openBillingPortal(oauthClient) {
  if (!BACKEND_URL) throw new Error('Support is not configured (VITE_BACKEND_URL).')
  const token = oauthClient?.sessionToken
  if (!token) throw new Error('Not signed in.')
  postForm(`${BACKEND_URL}/api/stripe/create-portal-session`, { session_token: token })
}

// Read the signed-in user's support info. Returns
//   { supporter: { active, tier, source } | null, stripeConfigured: bool | null }
// stripeConfigured is null when unknown (call failed) so the UI can stay
// optimistic rather than hiding Stripe on a transient error.
export async function fetchSupportInfo(oauthClient) {
  const token = oauthClient?.sessionToken
  if (!BACKEND_URL || !token) return { supporter: null, stripeConfigured: null }
  try {
    const res = await fetch(`${BACKEND_URL}/api/stripe/status`, {
      headers: { Authorization: `Bearer ${token}` },
    })
    if (!res.ok) return { supporter: null, stripeConfigured: null }
    const data = await res.json().catch(() => ({}))
    return {
      supporter: data?.supporter || null,
      stripeConfigured: typeof data?.stripeConfigured === 'boolean' ? data.stripeConfigured : null,
    }
  } catch {
    return { supporter: null, stripeConfigured: null }
  }
}
