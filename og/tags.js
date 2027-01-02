// A page's title and tags for a link reader (api/page.js; D-44, docs/OG.md):
// the address a rewrite handed over, the tags a card's words make, and the
// app's shell wearing them. Pure, so scripts/check-sharing.mjs asserts it;
// api/page.js exports only its handler, as a Vercel function should.

import { APP_NAME, APP_DESCRIPTION } from '../src/constants/app.js'
import { canonicalPath } from '../src/utils/pagePreview.js'

const TITLE_MAX = 160
const DESCRIPTION_MAX = 300

const esc = (s) =>
  String(s == null ? '' : s)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')

const clip = (s, n) => {
  const v = String(s || '').replace(/\s+/g, ' ').trim()
  return v.length <= n ? v : `${v.slice(0, n - 1).trimEnd()}…`
}

// The address the reader asked for. Behind vercel.json's rewrite it arrives
// as `?path=`, with the address's own query (a group's `?group=`) beside it;
// a runtime that hands over the address as asked is read as it is.
export function addressOf(url) {
  if (!url.pathname.startsWith('/api/')) return `${url.pathname}${url.search}`
  const q = new URLSearchParams(url.search)
  const path = q.get('path') || '/'
  // `tail` is the rewrite's own name for the rest of the path, should it ride along.
  q.delete('path')
  q.delete('tail')
  const rest = q.toString()
  return `${path.startsWith('/') ? path : `/${path}`}${rest ? `?${rest}` : ''}`
}

/**
 * The tags a page carries: `{ title, tags }`, `title` the document's and
 * `tags` the description, canonical, og: and twitter: lines as HTML.
 * `got` is cardFor's answer (null when it threw).
 */
export function tagsFor(got, address, origin) {
  const card = got?.card
  const own = !!card && card.kind !== 'home'
  const path = canonicalPath(address)
  const name = own ? clip(card.meta?.title, TITLE_MAX) || APP_NAME : APP_NAME
  const description = own ? clip(card.meta?.description, DESCRIPTION_MAX) || APP_DESCRIPTION : APP_DESCRIPTION
  // A read that didn't finish leaves the words to the app's own and the
  // picture to api/og.js, which asks again; a page with nothing public to
  // show gets the home card outright.
  const image = own || (got && !got.settled) ? `${origin}/api/og?path=${encodeURIComponent(path)}` : `${origin}/api/og`
  const title = own && !name.includes(APP_NAME) ? `${name} · ${APP_NAME}` : name
  const lines = [
    `<meta name="description" content="${esc(description)}">`,
    ...(own ? [`<link rel="canonical" href="${esc(origin + path)}">`, `<meta property="og:url" content="${esc(origin + path)}">`] : []),
    // The records a page of the news stands for, as standard.site's readers look for them (D-68, docs/UPDATES.md).
    ...Object.entries((own && card.meta.records) || {}).map(([what, uri]) => `<link rel="site.standard.${what}" href="${esc(uri)}">`),
    `<meta property="og:type" content="website">`,
    `<meta property="og:site_name" content="${esc(APP_NAME)}">`,
    `<meta property="og:title" content="${esc(name)}">`,
    `<meta property="og:description" content="${esc(description)}">`,
    `<meta property="og:image" content="${esc(image)}">`,
    `<meta property="og:image:width" content="1200">`,
    `<meta property="og:image:height" content="630">`,
    `<meta property="og:image:alt" content="${esc(name)}">`,
    `<meta name="twitter:card" content="summary_large_image">`,
    `<meta name="twitter:title" content="${esc(name)}">`,
    `<meta name="twitter:description" content="${esc(description)}">`,
    `<meta name="twitter:image" content="${esc(image)}">`,
  ]
  return { title, tags: lines.join('\n    ') }
}

// The tags index.html carries by default, which a page's own replace.
const DEFAULTS = /[ \t]*<meta\s+(?:name="description"|property="og:[^"]*"|name="twitter:[^"]*")[^>]*>[ \t]*\r?\n?|[ \t]*<link\s+rel="canonical"[^>]*>[ \t]*\r?\n?/gi
const TITLE = /<title>[\s\S]*?<\/title>/i

/** The shell with a page's title and tags in place of its own. Replacers are functions: a stranger's words may hold `$&`. */
export function dress(shell, { title, tags }) {
  const head = `<title>${esc(title)}</title>\n    ${tags}`
  const bare = shell.replace(DEFAULTS, () => '')
  if (TITLE.test(bare)) return bare.replace(TITLE, () => head)
  return bare.replace(/<\/head>/i, () => `${head}\n  </head>`)
}

// With no shell to dress (it couldn't be read): the tags, and a way in for
// a person. `/` is never sent here, so the link always reaches the app.
export const barePage = ({ title, tags }) => `<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>${esc(title)}</title>
    ${tags}
    <link rel="icon" type="image/svg+xml" href="/favicon.svg">
  </head>
  <body>
    <p><a href="/">${esc(APP_NAME)}</a></p>
  </body>
</html>`
