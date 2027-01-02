// Share landing page (served at /s via a vercel.json rewrite), for the links the
// app made until 2027-01-01 and the posts that carry them: since then a link is
// the page's own address (src/utils/appLink.js, D-44). Returns
// route-specific Open Graph / Twitter meta so a pasted share link unfurls a rich
// card ANYWHERE (Slack, Twitter, Bluesky's own card service for raw links, …),
// then redirects a human visitor into the SPA, preserving the ?ref= referral
// code so attribution still works (and dropping the OAuth trip's own params,
// `session`, `did`, `signin` and `error`, from `to`). The og:image points at
// the dynamic /api/og card built from the same query params, a workout's
// public `route` and its `color` included (P8.6, D-28 decision 3: the link
// carries them only from src/utils/og.js#ogRouteParam, and api/og.js bounds
// what it draws).
//
// Frontend Edge Function (the app's own origin). No app data is read here: all
// display fields ride in the query string.
// The app's name and tagline come from src/constants/app.js (D-14).
//
// A person sees the body only for the moment before the redirect, or when
// scripts and meta refresh are off: the page colour, the mark and one link,
// in Concept D's tokens for both themes (src/ui/tokens.css, copied below
// since this page can't load the app's stylesheet).

import { APP_NAME, APP_TAGLINE } from '../src/constants/app.js'

export const config = { runtime: 'edge' }

// The page is its address and nothing else, and a deployment starts with an
// empty cache at the edge, so the edge keeps it a day, and for a week after
// that answers with the one it has while it asks for another: a link opened
// now and then doesn't wait for this function to start.
const KEPT = 'public, max-age=300, s-maxage=86400, stale-while-revalidate=604800'

const esc = (s) =>
  String(s == null ? '' : s)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')

// Light on :root, dark under prefers-color-scheme (this page has no theme
// setting to read). Token names from src/ui/tokens.css.
const STYLE = `
:root {
  color-scheme: light dark;
  --page: #FFFFFF;      /* --page */
  --ink: #17161D;       /* --ink */
}
@media (prefers-color-scheme: dark) {
  :root {
    --page: #131218;
    --ink: #F2F1F6;
  }
}
html, body { margin: 0; background: var(--page); color: var(--ink); }
body {
  min-height: 100vh; display: flex; flex-direction: column; align-items: center;
  justify-content: center; gap: 12px; padding: 0 16px; box-sizing: border-box;
  font: 600 16px/22px ui-sans-serif, system-ui, sans-serif;
}
.mark { display: block; width: 34px; height: 34px; }
a { display: inline-block; padding: 11px 8px; color: var(--ink); text-underline-offset: 3px; }
a:focus-visible { outline: 3px solid var(--ink); outline-offset: 2px; border-radius: 12px; }
`

export default function handler(req) {
  const url = new URL(req.url)
  const p = url.searchParams
  const origin = url.origin

  const title = p.get('title') || ''
  const subtitle = p.get('subtitle') || APP_TAGLINE
  const ref = (p.get('ref') || '').replace(/^@/, '')
  const to = p.get('to') || '/'

  // Rebuild the og:image URL from the display params we were given.
  const ogParams = new URLSearchParams()
  for (const key of ['kind', 'title', 'subtitle', 'value', 'unit', 'handle', 'route', 'color']) {
    const v = p.get(key)
    if (v) ogParams.set(key, v)
  }
  const ogImage = `${origin}/api/og?${ogParams.toString()}`

  // Where a human lands in the app (ref preserved for attribution capture).
  // Always a path on this origin: a `to` that resolves elsewhere ("/\\host")
  // lands on Home, as does one that is no address at all ("//"), and leading
  // slashes collapse to one, since a path that resolves to "//host/…"
  // ("/x/..//host") is another site to a browser.
  let dest = null
  try {
    dest = new URL(to.startsWith('/') ? to : '/', origin)
  } catch {}
  if (dest?.origin !== origin) dest = new URL('/', origin)
  // Never the OAuth trip's own params (oauth-client-backend.js
  // #CALLBACK_PARAMS): a share link must not carry a session into the app.
  for (const k of ['session', 'did', 'signin', 'error']) dest.searchParams.delete(k)
  if (ref) dest.searchParams.set('ref', ref)
  const destUrl = dest.pathname.replace(/^\/{2,}/, '/') + (dest.search || '')

  const ogTitle = title || APP_NAME
  const pageTitle = title ? `${title} · ${APP_NAME}` : APP_NAME

  const html = `<!doctype html><html lang="en"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light dark">
<meta name="referrer" content="strict-origin">
<title>${esc(pageTitle)}</title>
<meta name="description" content="${esc(subtitle)}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="${esc(APP_NAME)}">
<meta property="og:title" content="${esc(ogTitle)}">
<meta property="og:description" content="${esc(subtitle)}">
<meta property="og:image" content="${esc(ogImage)}">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="${esc(ogTitle)}">
<meta name="twitter:description" content="${esc(subtitle)}">
<meta name="twitter:image" content="${esc(ogImage)}">
<meta http-equiv="refresh" content="0; url=${esc(destUrl)}">
<link rel="icon" type="image/svg+xml" href="/favicon.svg">
<style>${STYLE}</style>
<script>location.replace(${JSON.stringify(destUrl)})</script>
</head><body>
<img class="mark" src="/favicon.svg" width="34" height="34" alt="">
<a href="${esc(destUrl)}">Continue to ${esc(APP_NAME)}</a>
</body></html>`

  return new Response(html, {
    status: 200,
    headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': KEPT },
  })
}
