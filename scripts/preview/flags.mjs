// The harness's run-wide flags beyond the fixture (README.md "Flags"): the
// file-name suffix they add, the fake BFF's answers they change, the writes
// they record, and the `choose:` step. Kept out of shoot.mjs so that file
// only gains the calls.

import { createHash } from 'node:crypto'

/** --stripe <mode>: what the fake BFF's /api/stripe/status says. */
export const STRIPE_MODES = ['off', 'configured', 'supporter']

/** --bsky-profile: the account's own Bluesky bio, on the record and the public profile. */
export const BSKY_BIO = 'Runner, lifter, slow gardener.'

/**
 * --bsky-profile: the app.bsky.actor.profile record (rkey self) the harness
 * puts in the account's repo, so first run offers Use Bluesky and Import and
 * edit. No avatar or banner: the harness serves no image bytes.
 */
export function bskyProfileRecord(fixture) {
  return { $type: 'app.bsky.actor.profile', displayName: fixture.displayName, description: BSKY_BIO, createdAt: '2025-03-02T09:00:00.000Z' }
}

/**
 * What a run-wide flag appends to a file name, so shots with and without it
 * never overwrite each other: -social, -referral, -stripe-<mode>,
 * -bsky-profile, -offline. '' when none is on.
 */
export function flagSuffix(sc = {}) {
  return [sc.social && 'social', sc.referral && 'referral', sc.stripe && `stripe-${sc.stripe}`, sc.bskyProfile && 'bsky-profile', sc.offline && 'offline']
    .filter(Boolean)
    .map((w) => `-${w}`)
    .join('')
}

const json = (body, status = 200, headers = {}) => ({
  status,
  contentType: 'application/json',
  headers: { 'cache-control': 'no-store', ...headers },
  body: body === undefined ? '' : JSON.stringify(body),
})

/**
 * The BFF routes these flags own, or null for shoot.mjs#handleBff's own:
 *   /api/stripe/status                with --stripe: off (not configured),
 *                                     configured (no subscription) or
 *                                     supporter (an active monthly one)
 *   /api/stripe/create-checkout-session, /api/stripe/create-portal-session
 *                                     a form POST the app navigates with:
 *                                     answered 204, so the page stays put
 *                                     (the dummy Stripe URL is only recorded)
 *   /oauth/upload-blob                a blob ref with a CID of its own per
 *                                     upload (two photos never share one)
 * `state` is per browser context ({ blobs: 0 }).
 */
export function bffExtra(route, { http, postData, stripe, state }) {
  if (route === '/api/stripe/status' && stripe) {
    return json({
      success: true,
      authenticated: true,
      stripeConfigured: stripe !== 'off',
      supporter: stripe === 'supporter' ? { active: true, tier: 'monthly', source: 'stripe' } : null,
    })
  }
  if ((route === '/api/stripe/create-checkout-session' || route === '/api/stripe/create-portal-session') && http === 'POST') {
    return { status: 204, contentType: 'text/plain', headers: { 'x-preview-redirect': stripeUrl(route, postData) }, body: '' }
  }
  if (route === '/oauth/upload-blob') {
    let b = {}
    try {
      b = JSON.parse(postData || '{}')
    } catch {}
    const n = ++state.blobs
    const bytes = Buffer.from(String(b.blob || ''), 'base64')
    const digest = createHash('sha256').update(bytes).update(`#${n}`).digest('hex')
    return json({ success: true, data: { blob: { $type: 'blob', ref: { $link: `bafkreipreview${digest.slice(0, 40)}` }, mimeType: b.encoding || 'image/jpeg', size: bytes.length || 1 } } })
  }
  return null
}

function stripeUrl(route, postData) {
  const plan = new URLSearchParams(postData || '').get('plan') || 'monthly'
  return route.endsWith('create-checkout-session') ? `https://checkout.stripe.test/c/pay/preview_${plan}` : 'https://billing.stripe.test/p/session/preview'
}

const clip = (s, n = 300) => (s.length > n ? `${s.slice(0, n)}…` : s)

/**
 * One line for a write the app made through the fake BFF, or null for a read:
 * a PDS write (create/put/delete, a space write, applyWrites), an upload, a
 * report, a Stripe hand-off, a reminder.
 */
export function describeWrite(route, { http, xrpc, postData }) {
  let body = {}
  try {
    body = JSON.parse(postData || '{}')
  } catch {}
  if (route === '/oauth/proxy' && xrpc) {
    if (/^com\.atproto\.(repo|space)\.(createRecord|putRecord|deleteRecord|applyWrites)$/.test(xrpc) || /^com\.atproto\.simplespace\./.test(xrpc)) {
      const where = [body.space, body.collection && `${body.collection}/${body.rkey || '(new)'}`].filter(Boolean).join(' ')
      return clip(`${xrpc} ${where}${body.record ? ` ${JSON.stringify(body.record)}` : ''}`)
    }
    return null
  }
  if (route === '/oauth/upload-blob') return `uploadBlob ${body.encoding || ''} (${Math.floor((String(body.blob || '').length * 3) / 4)} bytes)`
  if (route.startsWith('/moderation/')) return clip(`report ${JSON.stringify(body)}`)
  if (route.startsWith('/api/stripe/create-')) return `stripe ${route.slice('/api/stripe/'.length)} -> ${stripeUrl(route, postData)} (not followed)`
  if (route.startsWith('/push/') && http !== 'GET') return clip(`push ${http} ${route} ${postData || ''}`)
  return null
}

/**
 * The `choose:<label>=<option>` step: pick `option` (its text, else its
 * value, either ignoring case) in the native <select> labelled `label`.
 */
export async function chooseOption(page, arg, nth = 0) {
  const eq = arg.indexOf('=')
  if (eq < 0) throw new Error(`choose:${arg}: want choose:<label>=<option>`)
  const label = arg.slice(0, eq).trim()
  const option = arg.slice(eq + 1).trim()
  let select = page.getByLabel(label, { exact: true })
  if ((await select.count()) <= nth) select = page.getByRole('combobox', { name: label })
  if ((await select.count()) <= nth) select = page.getByLabel(label)
  if ((await select.count()) <= nth) throw new Error(`no <select> labelled "${label}"`)
  const target = select.nth(nth)
  const value = await target.evaluate((el, want) => {
    const w = want.toLowerCase()
    const opts = [...(el.options || [])]
    const hit = opts.find((o) => o.text.trim().toLowerCase() === w) || opts.find((o) => o.value.toLowerCase() === w) || opts.find((o) => o.text.trim().toLowerCase().includes(w))
    return hit ? hit.value : null
  }, option)
  if (value == null) throw new Error(`"${label}" has no option "${option}"`)
  await target.selectOption(value, { timeout: 4000 })
}
