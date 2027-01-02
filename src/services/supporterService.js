// Financial support for the app: recurring Stripe subscriptions (through the BFF
// backend) plus an optional Patreon link. The backend owns the Stripe price ids
// and supporter status (see backend/api/stripe/*), so the frontend just kicks
// off checkout/portal via form POST and reads status via the session token.

import { supabase } from './supabase.js'
import { cleanPrices } from '../utils/supportPitch.js'
import { cleanInvites } from '../utils/invites.js'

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

// The token those forms carry. The page leaves for whatever answers them, so a
// launch still asking about its session is heard out first, and one that has
// ended goes nowhere.
async function tokenForForm(oauthClient) {
  await oauthClient?.settled?.()
  const token = oauthClient?.signInReason === 'expired' ? null : oauthClient?.sessionToken
  if (!token) throw new Error('Not signed in.')
  return token
}

// Begin a supporter subscription. `plan` is a plan name the backend maps to a
// Stripe price ("monthly" | "yearly"). Redirects to Stripe Checkout. The
// session token goes in a form field (a form POST can't set an Authorization
// header): the backend takes the account from the session, never from the
// form.
export async function startCheckout(oauthClient, plan) {
  if (!BACKEND_URL) throw new Error('Support is not configured (VITE_BACKEND_URL).')
  postForm(`${BACKEND_URL}/api/stripe/create-checkout-session`, { plan, session_token: await tokenForForm(oauthClient) })
}

// Open the Stripe billing portal to manage/cancel support. The session token
// goes in a form field (a form POST can't set an Authorization header).
export async function openBillingPortal(oauthClient) {
  if (!BACKEND_URL) throw new Error('Support is not configured (VITE_BACKEND_URL).')
  postForm(`${BACKEND_URL}/api/stripe/create-portal-session`, { session_token: await tokenForForm(oauthClient) })
}

// Read the signed-in user's support info. Returns
//   { ok, supporter: { active, tier, source, sources, endedAt } | null, stripeConfigured: bool | null,
//     limits: { trackers, boards } | null, groups: { free, supporters } | null }
// `ok` is true only for a status the backend actually answered (a 200 with a
// JSON body): then `supporter: null` means "not a supporter". A failed read
// (no backend or session, offline, a non-2xx such as a 503, a thrown fetch, a
// body that isn't JSON) is `ok: false`, and its `supporter: null` means
// unknown, so a caller keeps what it knew rather than reading "not a
// supporter". stripeConfigured is null when unknown for the same reason, so
// the UI can stay optimistic rather than hiding Stripe on a transient error.
// `billing` is every support that isn't over, whatever it came through
// (docs/design/account-deletion.md §9.2: `[{ provider, renews, until }]`), or
// null when it couldn't be read or the backend is too old to say.
// `limits` is what the app allows without supporting it (D-43), and
// `supporter.endedAt` when support that is over ended (utils/limits.js).
// `groups` is how many groups one may have on the app's own host without and
// with support (D-73), or null where groups can't be started.
// `admin` is whether this account keeps the list of people with full access
// (D-55): it only decides what is drawn, since the server asks again each time.
// `prices` is what the plans cost at Stripe now, `{ monthly, yearly }` as
// utils/supportPitch.js#cleanPrices reads them, or null when the backend sent
// none (an older one, Stripe not set up, a failed read): the Support sheet
// then says that Checkout shows the price.
// `invites` is how the friends this account invited stand and what they earn
// (D-77, utils/invites.js#cleanInvites), or null when the backend doesn't say:
// then nothing promises anything for an invite.
export async function fetchSupportInfo(oauthClient) {
  await oauthClient?.settled?.() // a launch may still be asking about the session
  const token = oauthClient?.sessionToken
  const unknown = { ok: false, supporter: null, stripeConfigured: null, billing: null, limits: null, groups: null, prices: null, admin: false, invites: null }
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
      billing: Array.isArray(data.billing) ? data.billing : null,
      limits: data.limits || null,
      groups: data.groups || null,
      prices: cleanPrices(data.prices),
      admin: data.admin === true,
      invites: cleanInvites(data.invites),
    }
  } catch {
    return unknown
  }
}

// The active supporters among `dids` (the public trackerapp_supporters view,
// did and status only, sql/027; it lists current supporters alone), as a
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
