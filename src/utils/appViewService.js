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

// Finding people by name or handle: a community-run index of every Atmosphere
// account, which answers Bluesky's own search method at its own address, needs
// no key and takes 60 questions a minute from one person
// (https://typeahead.waow.tech/docs).
const PEOPLE_SEARCH = 'https://typeahead.waow.tech'

/**
 * Whom a search for people asks, in order: the index, then the AppView. An
 * AppView chosen on this device is the only one asked.
 */
export function peopleSearchHosts() {
  const appView = getAppViewUrl()
  return appView === DEFAULT_APPVIEW ? [PEOPLE_SEARCH, appView] : [appView]
}

// Build an XRPC URL against the configured AppView (used for public reads like
// resolveHandle / getProfile), or against `base`.
export function buildXrpcUrl(method, params = {}, base = getAppViewUrl()) {
  const qs = new URLSearchParams(
    Object.fromEntries(Object.entries(params).filter(([, v]) => v != null)),
  ).toString()
  return `${base}/xrpc/${method}${qs ? `?${qs}` : ''}`
}

// atproto-proxy header value for routing authed reads to the AppView.
export function getAppViewProxyHeader() {
  return 'did:web:api.bsky.app#bsky_appview'
}
