# Open Graph share images (dynamic OG routes)

Shared links (accountability posts, challenge invites, referral links, widget/
report shares) unfurl with a branded card image, generated on demand. Two Vercel
functions live on the **frontend** project (the app's own origin, where shared
links point):

- **`api/og.js`** — a Vercel **Edge Function** that renders a 1200×630 PNG with
  `@vercel/og` (Satori). Query params drive the card: `kind`
  (`challenge|log|goal|record|streak|referral|profile|invite`), `title`,
  `subtitle`, `value`, `unit`, `handle`, `hue`. Cached a day. Served at
  `/api/og?…`.
- **`api/share.js`** — a landing page served at **`/s`** (via the `vercel.json`
  rewrite `"/s" → "/api/share"`, placed *before* the SPA catch-all). It returns
  route-specific `og:*` / `twitter:*` meta (so a pasted link unfurls anywhere —
  Slack, Twitter, Bluesky's card service for raw links), then redirects a human
  into the SPA, **preserving the `?ref=` referral code** so attribution still
  works. Its `og:image` points at `/api/og` built from the same params.

The client builders are in **`src/utils/og.js`**: `ogImageUrl(params)` and
`shareUrl({ ref, ...params })`.

## How the two channels use it

- **Bluesky posts we compose** attach the card as the embed **thumbnail**: AT
  Protocol `app.bsky.embed.external` records are self-contained, so the card
  service doesn't refetch the link's OG tags. `postService.sendComposedPost`
  therefore fetches the `/api/og` PNG (same-origin, no CORS) and uploads it as a
  blob (`agent.uploadBlob`, ≤ ~1 MB) into `external.thumb` — best-effort, never
  blocking the post.
- **Raw links pasted elsewhere** point at `/s?…`, which serves the meta tags for
  the scraper and redirects the human into the app.

## Deployment notes

- `@vercel/og` is a **frontend** dependency (used only by the edge function; it
  is not bundled into the Vite client build).
- Both functions are independent of the Vite build. Vercel deploys any `api/*`
  file as a function regardless of the `vite` framework preset; `/api/*` and the
  `/s` rewrite are matched before the SPA `/(.*) → /index.html` fallback.
- Everything **degrades gracefully**: if the functions aren't deployed yet, the
  image/landing simply 404 — composed posts still go out (without a thumbnail),
  and shared links still work (the redirect just isn't pretty). No app breakage.
- Optional `VITE_APP_URL` sets the origin used to build absolute image/share URLs
  when `window.location.origin` isn't available (normally it is).
