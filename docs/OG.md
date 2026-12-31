# Open Graph share images (dynamic OG routes)

Shared links (accountability posts, challenge invites, referral links, board
and chart shares) unfurl with a card image generated on demand. Two Vercel
functions live on the **frontend** project (the app's own origin, where shared
links point):

- **`api/og.js`**: a Vercel **Edge Function** that renders a 1200×630 PNG with
  `@vercel/og` (Satori). Query params drive the card: `kind`
  (`challenge|log|goal|record|streak|referral|profile|invite`), `title`,
  `subtitle`, `value`, `unit`, `handle`. `value` and `unit` arrive formatted
  in the sharer's units (D-25: a run shared on imperial reads in miles); the
  card and `/s` convert nothing. `hue` is still accepted from older links
  and ignored. Cached a day. Served at `/api/og?…`. No private or
  off-your-profile figure (a form column's, D-26, P8.3) is ever put in a
  card's params: they come from the post's payload, which reads only public
  columns (`utils/shareText.js`, `utils/shareBoard.js`). Two more params draw
  a workout's route (P8.6, D-28 decision 3): `route` and `color` (The route,
  below).
- **`api/share.js`**: a landing page served at **`/s`** (via the `vercel.json`
  rewrite `"/s" → "/api/share"`, placed *before* the SPA catch-all). It returns
  route-specific `og:*` / `twitter:*` meta (so a pasted link unfurls anywhere:
  Slack, Twitter, Bluesky's card service for raw links), then redirects a human
  into the SPA, **preserving the `?ref=` referral code** so attribution still
  works. Its `og:image` points at `/api/og` built from the same params,
  `route` and `color` included.

The client builders are in **`src/utils/og.js`**: `ogImageUrl(params)` and
`shareUrl({ ref, ...params })`.

## The card

Concept D's light page (`docs/design/spec.md` §3, `src/ui/tokens.css`): a
white ground (`--page`), ink type (`--ink`) and `--dim` for what is secondary.
An image can't follow the reader's theme, so the card is the light one, the
page the welcome artboard (D0a) and the landing are drawn on.

- **Top row**, as D0a's: the brand mark (D-42: the tilted sheet on its ink
  tile, `src/ui/brandMark.js#markSvg`, drawn at 56px as an image of its SVG
  so the sheets keep their shadows) and the app's name on the left, the
  `@handle` on the right, cut with an ellipsis before it reaches the name.
  The handle is left off when the title already names it (a referral's
  "Join @handle on …"): one fact, one place.
- **Body**, at the foot: the kind's label (`Streak`, `Personal record`,
  `Invitation` for both `invite` and `referral`, …; an unknown kind reads
  `Progress`, and there is none when no `kind` is given), the title, the
  figure (`value`, with `unit` after it in dim, or under it when the figure
  takes the line) and the subtitle.
- **Fitting**: the body has 400px under the top row. Each block's lines are
  estimated from its words, and the largest sizes that fit are drawn: the
  title steps down first (76, 64, 56, 48px, and never to a size where its
  longest word, a handle, would split), then the subtitle gives up its
  second line, and the figure (116px down to 56) keeps its size longest. No
  block takes more lines than it was given (an ellipsis, or a cut for a
  balanced block), so nothing runs off the card, and a word too long for a
  line breaks. Text of two lines or more wraps balanced, except a block that
  must break a word: Satori (`@vercel/og` 0.6.8) never returns from a block
  that balances and breaks words at once. A balanced block is cut by a box
  of its lines' height, not by `lineClamp`: balancing a clamped block
  narrows it until the clamp cuts it.
- **Type**: Gabarito 800 for the name, the title and the figure; Rethink Sans
  500 for the rest (spec §3.4). The `.woff` files come from the
  `@fontsource/gabarito` and `@fontsource/rethink-sans` dependencies (Satori
  reads woff, not woff2), fetched with `new URL('../node_modules/…',
  import.meta.url)`, the pattern Vercel documents for an edge function's
  font. Satori keeps one file per name and weight, so the latin-ext files
  (Ł, ź, ą) are registered as `Gabarito Ext` and `Rethink Sans Ext` and each
  face is a list, latin first. If the files can't be read the card still
  renders, in `@vercel/og`'s bundled sans. Glyphs neither face has (emoji,
  other scripts) are fetched by Satori itself.
- **Colour**: ink and grey only, plus the mark and a route's line (below).
  Any status stays off the card; no gradients. The colours are literals that
  copy `src/ui/tokens.css`, each commented with its token (the mark's are
  the `MARK` table, the `--brand-*` tokens).

## The route

A check-in summary's card may draw one workout's route (P8.6, D-28 decision
3): a line, no map, no tiles, no street names, nothing fetched. The summary
is the one source of a route on a card, and it is reached through an
import's link: a workout imported from a file answers that day's check-in
card when the check-in is opened (D-19), since the log sheet, the card and
a manual log never carry a route.

- **Params**: `route`, an encoded polyline (Google's algorithm) at precision
  4, and `color`, the route's tracker's colour: a label id (`brick`, `slate`,
  `mustard`, `moss`, `plum`, `kraft`) or, for a colour of the owner's own
  (D-37), its hex (`#C2267A`), drawn in the light mark
  `src/utils/customColor.js` derives for it, which holds 3:1 on the white
  card as the labels' do. Anything else reads `grey`.
- **Public only**: the summary's payload puts them in only when exactly one
  shared answer (a public tracker outside any space, no entry moved off your
  profile) carries a route, and that route is its PUBLIC entry's own
  (`utils/fieldPrivacy.js#broadcastRoute`: the tracker's routes Public in
  effect, never a part's private route). `utils/og.js#ogRouteParam` makes it
  coarse from the STORED line, whose first and last 500 m were cut off before
  it was written: at most 80 points, at most 600 characters
  (`utils/route.js#coarseRoute`, which cuts a little more off each end, so
  the coarser rounding stays clear of the trim). No route, or more than one,
  and the summary's params are exactly as before. No other payload carries
  one (accountability posts and auto-share, boards, charts, invites).
- **Bounded**: `api/og.js` takes `route` only as an encoded polyline's
  characters (ASCII 63 to 126), at most 1,200 of them, and never clamps it
  (a cut polyline would draw a wrong line); one that fails, or decodes to
  fewer than two points, or to one place, draws nothing, and the card is
  exactly the card without it.
- **Where it sits**: a 360×360 box right of the body, its foot level with
  the body's, the line projected into it (`utils/route.js#projectRoute`:
  equirectangular, north up, its aspect kept). The line is 8px with round
  caps and joins, the start a ring and the end a dot (they differ by shape,
  never colour, as the app's `RouteLine` draws them). The body's text wraps
  at the narrower width beside it (648px rather than 1,056: `layout()`,
  `linesOf()` and `text()` take the width).
- **Its colour**: the line is the tracker's colour, the light
  `--<label>-mark` value (3:1 on the white page), the one place a tracker's
  colour reaches the card. This is D-28 decision 3, later than the ink-only
  rule above; the text stays ink. The SVG is drawn with a helper whose
  attributes are props (`el()` puts its second argument in `style`).
- **`/s`** forwards `route` and `color` into its `og:image` with the others.

`api/share.js`'s page body (seen only for the moment before the redirect, or
with scripts and meta refresh off) is the page colour, the mark (the app's
`/favicon.svg`, which follows the scheme itself) and one link,
"Continue to Ethogram", in both themes by `prefers-color-scheme`. Its
redirect is always a path on the app's own origin: a `to` that resolves
elsewhere lands on Home, and leading slashes collapse to one (a path that
resolves to `//host/…` would be another site to the browser).

## The app's name

Every surface here takes the name and the tagline from
**`src/constants/app.js`** (`APP_NAME`, `APP_TAGLINE`): the card's wordmark,
the share page's `og:site_name`, `<title>` and link. The same file feeds the
PWA manifest (`vite.config.js`) and `index.html`'s title and description
(filled in by `vite.config.js`'s `appWords` plugin). The name is decision
D-14, Ethogram.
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
Try the longest fields too (an 80-character title, a figure with its window,
"1,234.5 of 2,000 km in the last 30 days", a 120-character subtitle, a
40-character handle) and a run of W's; a render that never finishes is the
Satori hang above. With a route, render each again with `route` (from
`ogRouteParam` over a stored public route) and `color`, and once with a
`route` that is too long or has a character outside the polyline's: that
PNG must be byte-identical to the one without. `scripts/check-sharing.mjs`
renders both.
