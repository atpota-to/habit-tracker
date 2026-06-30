// AppView selection. Public/unauthenticated reads default to Bluesky's AppView.
// User-configurable via localStorage so an alternate/custom AppView can be set
// later without code changes — never hardcode the AppView at call sites.

const DEFAULT_APPVIEW = 'https://public.api.bsky.app'
const APPVIEW_KEY = 'tracker-appview-url'

export function getAppViewUrl() {
  try {
    const v = localStorage.getItem(APPVIEW_KEY)
    if (v) return v.replace(/\/+$/, '')
  } catch {}
  return DEFAULT_APPVIEW
}

export function setAppViewUrl(url) {
  try {
    if (url) localStorage.setItem(APPVIEW_KEY, url.replace(/\/+$/, ''))
    else localStorage.removeItem(APPVIEW_KEY)
  } catch {}
}

// Build an XRPC URL against the configured AppView (used for public reads like
// resolveHandle / getProfile).
export function buildXrpcUrl(method, params = {}) {
  const base = getAppViewUrl()
  const qs = new URLSearchParams(
    Object.fromEntries(Object.entries(params).filter(([, v]) => v != null)),
  ).toString()
  return `${base}/xrpc/${method}${qs ? `?${qs}` : ''}`
}

// atproto-proxy header value for routing authed reads to the AppView.
export function getAppViewProxyHeader() {
  return 'did:web:api.bsky.app#bsky_appview'
}
