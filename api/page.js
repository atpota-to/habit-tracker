// A page's own address, answered for a link reader (D-44; docs/OG.md).
//
// vercel.json sends a request here instead of to index.html when its
// User-Agent is a crawler's or an unfurler's (Slack, Discord, Bluesky's card
// service, iMessage, a search engine) and the address is one a visitor can
// open signed out (a profile, a tracker, a challenge, an entry, a group, the
// updates, the legal pages, Create an account) or the feedback board's. Those readers don't run the app, so the page's title, description and
// picture have to be in the HTML they are handed.
//
// The answer is the app's own shell (this deployment's index.html) with the
// defaults' tags swapped for the page's: a reader that does run scripts, or a
// person whose browser the User-Agent rule caught by mistake, still gets the
// app, at the same address. Nothing here redirects.
//
// What a page says comes from og/read.js#cardFor, the same public reads and
// the same rules as the picture (api/og.js): anything that isn't public, or
// can't be read in time, gets the app's own words and the home card.
//
// Frontend Edge Function, as api/og.js and api/share.js are.

import { cardFor } from '../og/read.js'
import { addressOf, barePage, dress, tagsFor } from '../og/tags.js'

export const config = { runtime: 'edge' }

// How long the page's reads may take together. A link reader gives up on a
// page within a few seconds; a late answer is no preview at all, where the
// app's own words with the page's picture (which asks again) is one.
const READ_MS = 4000
const SHELL_MS = 3000

// This deployment's index.html, read once per instance (an instance serves
// one deployment, so it never goes stale).
let shell = null

async function shellOf(origin) {
  if (shell) return shell
  const stop = new AbortController()
  const timer = setTimeout(() => stop.abort(), SHELL_MS)
  try {
    const res = await fetch(new URL('/index.html', origin), { headers: { accept: 'text/html' }, signal: stop.signal })
    const html = res.ok ? await res.text() : ''
    // The app's shell and nothing else (a protected preview answers with a sign-in page).
    if (html.includes('id="root"')) shell = html
  } catch {
    /* the bare page answers */
  } finally {
    clearTimeout(timer)
  }
  return shell
}

export default async function handler(req) {
  const url = new URL(req.url)
  const address = addressOf(url)
  const [got, html] = await Promise.all([cardFor(address, { depth: 'words', budget: READ_MS }).catch(() => null), shellOf(url.origin)])
  const page = tagsFor(got, address, url.origin)
  return new Response(html ? dress(html, page) : barePage(page), {
    status: 200,
    headers: {
      'content-type': 'text/html; charset=utf-8',
      // Never kept at the edge: the same address answers a person with index.html.
      'cache-control': 'public, max-age=0, must-revalidate',
      vary: 'user-agent',
    },
  })
}
