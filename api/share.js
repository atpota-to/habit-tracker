// Share landing page (served at /s via a vercel.json rewrite). Returns
// route-specific Open Graph / Twitter meta so a pasted share link unfurls a rich
// card ANYWHERE (Slack, Twitter, Bluesky's own card service for raw links, …),
// then redirects a human visitor into the SPA — preserving the ?ref= referral
// code so attribution still works. The og:image points at the dynamic /api/og
// card built from the same query params.
//
// Frontend Edge Function (the app's own origin). No app data is read here — all
// display fields ride in the query string (built by src/utils/og.js#shareUrl).

export const config = { runtime: 'edge' }

const esc = (s) =>
  String(s == null ? '' : s)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')

export default function handler(req) {
  const url = new URL(req.url)
  const p = url.searchParams
  const origin = url.origin

  const title = p.get('title') || 'tracker'
  const subtitle = p.get('subtitle') || 'Track your habits & goals on the AT Protocol — your data, your account.'
  const ref = (p.get('ref') || '').replace(/^@/, '')
  const to = p.get('to') || '/'

  // Rebuild the og:image URL from the display params we were given.
  const ogParams = new URLSearchParams()
  for (const key of ['kind', 'title', 'subtitle', 'value', 'unit', 'handle', 'hue']) {
    const v = p.get(key)
    if (v) ogParams.set(key, v)
  }
  const ogImage = `${origin}/api/og?${ogParams.toString()}`

  // Where a human lands in the app (ref preserved for attribution capture).
  const dest = new URL(to.startsWith('/') ? to : '/', origin)
  if (ref) dest.searchParams.set('ref', ref)
  const destUrl = dest.pathname + (dest.search || '')

  const html = `<!doctype html><html lang="en"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)} · tracker</title>
<meta name="description" content="${esc(subtitle)}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="tracker">
<meta property="og:title" content="${esc(title)}">
<meta property="og:description" content="${esc(subtitle)}">
<meta property="og:image" content="${esc(ogImage)}">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="${esc(title)}">
<meta name="twitter:description" content="${esc(subtitle)}">
<meta name="twitter:image" content="${esc(ogImage)}">
<meta http-equiv="refresh" content="0; url=${esc(destUrl)}">
<script>location.replace(${JSON.stringify(destUrl)})</script>
</head><body style="font-family:system-ui,sans-serif;background:#0a0a0c;color:#f6f6f8;display:flex;min-height:100vh;align-items:center;justify-content:center;margin:0">
<a href="${esc(destUrl)}" style="color:hsl(245 90% 72%);text-decoration:none;font-size:18px">Continue to tracker →</a>
</body></html>`

  return new Response(html, {
    status: 200,
    headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'public, max-age=300' },
  })
}
