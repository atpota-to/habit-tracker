# Open Graph share images (dynamic OG routes)

Shared links (accountability posts, challenge invites, referral links, board
and chart shares) unfurl with a card image generated on demand. Two Vercel
functions live on the **frontend** project (the app's own origin, where shared
links point):

- **`api/og.js`**: a Vercel **Edge Function** that renders a 1200×630 PNG with
  `@vercel/og` (Satori). Query params drive the card: `kind`
  (`challenge|log|goal|record|streak|referral|profile|invite`), `title`,
  `subtitle`, `value`, `unit`, `handle`. `hue` is still accepted from older
  links and ignored. Cached a day. Served at `/api/og?…`.
- **`api/share.js`**: a landing page served at **`/s`** (via the `vercel.json`
  rewrite `"/s" → "/api/share"`, placed *before* the SPA catch-all). It returns
  route-specific `og:*` / `twitter:*` meta (so a pasted link unfurls anywhere:
  Slack, Twitter, Bluesky's card service for raw links), then redirects a human
  into the SPA, **preserving the `?ref=` referral code** so attribution still
  works. Its `og:image` points at `/api/og` built from the same params.

The client builders are in **`src/utils/og.js`**: `ogImageUrl(params)` and
`shareUrl({ ref, ...params })`.

## The card

Concept D's light page (`docs/design/spec.md` §3, `src/ui/tokens.css`): a
white ground (`--page`), ink type (`--ink`) and `--dim` for what is secondary.
An image can't follow the reader's theme, so the card is the light one, the
page the welcome artboard (D0a) and the landing are drawn on.

- **Top row**, as D0a's: the brand mark (the ink tile with the white dot and
  its halo, `src/screens/auth/Brand.jsx`) and the app's name on the left, the
  `@handle` on the right.
- **Body**, at the foot: the kind's label (`Streak`, `Personal record`, …;
  none when no `kind` is given), the title, the figure (`value`, with `unit`
  after it in dim) and the subtitle. A title over 40 characters and a figure
  over 14 step down a size; both wrap balanced.
- **Type**: Gabarito 800 for the name, the title and the figure; Rethink Sans
  500 for the rest (spec §3.4). The `.woff` files come from the
  `@fontsource/gabarito` and `@fontsource/rethink-sans` dependencies (Satori
  reads woff, not woff2), fetched with `new URL('../node_modules/…',
  import.meta.url)`, the pattern Vercel documents for an edge function's
  font. If they can't be read the card still renders, in `@vercel/og`'s
  bundled sans. Glyphs neither face has (emoji, other scripts) are fetched by
  Satori itself.
- **Colour**: ink and grey only, plus the mark. A tracker's colour and any
  status stay off the card; no gradients. The colours are literals that copy
  `src/ui/tokens.css`, each commented with its token.

`api/share.js`'s page body (seen only for the moment before the redirect, or
with scripts and meta refresh off) is the page colour, the mark and one link,
"Continue to [App name]", in both themes by `prefers-color-scheme`.

## The app's name

Every surface here takes the name and the tagline from
**`src/constants/app.js`** (`APP_NAME`, `APP_TAGLINE`): the card's wordmark,
the share page's `og:site_name`, `<title>` and link. The same file feeds the
PWA manifest (`vite.config.js`) and `index.html`'s title and description
(filled in by `vite.config.js`'s `appWords` plugin). The name is decision
D-14, still the placeholder `[App name]`; naming the app is an edit there.
Both functions import it by a relative path, which Vercel's edge bundler
follows; the file has no imports of its own.

## How the two channels use it

- **Bluesky posts we compose** attach the card as the embed **thumbnail**: AT
  Protocol `app.bsky.embed.external` records are self-contained, so the card
  service doesn't refetch the link's OG tags. `postService.sendComposedPost`
  therefore fetches the `/api/og` PNG (same-origin, no CORS) and uploads it as a
  blob (`agent.uploadBlob`, ≤ ~1 MB) into `external.thumb`: best-effort, never
  blocking the post.
- **Raw links pasted elsewhere** point at `/s?…`, which serves the meta tags for
  the scraper and redirects the human into the app.

## Deployment notes

- `@vercel/og` and the two `@fontsource` packages are **frontend**
  dependencies; the edge function uses them, and the fonts are also the app's
  own (`src/ui/fonts.css`).
- Both functions are independent of the Vite build. Vercel deploys any `api/*`
  file as a function regardless of the `vite` framework preset; `/api/*` and the
  `/s` rewrite are matched before the SPA `/(.*) → /index.html` fallback, and
  the service worker never answers them (`navigateFallbackDenylist` in
  `vite.config.js`).
- Everything **degrades gracefully**: if the functions aren't deployed yet, the
  image/landing simply 404. Composed posts still go out (without a thumbnail),
  and shared links still work (the redirect just isn't pretty). No app breakage.
- Optional `VITE_APP_URL` sets the origin used to build absolute image/share URLs
  when `window.location.origin` isn't available (normally it is).

## Checking a change locally

The handler runs in Node 22 with `@vercel/og`'s node entry: import `api/og.js`,
call its default export with a `Request`, and write the response body to a
PNG. Node's `fetch` can't read `file:` URLs, which the edge bundle serves, so
shim that one case (read the file) or the card falls back to the bundled sans.
