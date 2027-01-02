// The updates' fakes (shoot.mjs --news [mode]; D-68): the app's own account
// and its host, holding a standard.site publication and a document for each
// update, and the device they are written from.
//
// Every run has the account, with a publication and nothing in it, since the
// app asks about updates a few seconds after a launch. What --news adds:
//
//   open    five updates, two of them signed by someone; the account in use
//           only reads them (so does a visitor, --logged-out)
//   writer  the same, with @ethogram.app signed in on this device too, so the
//           account in use can write, sign as itself and delete
//   switch  `writer`, where @ethogram.app's sign-in may not write updates
//           yet: publishing offers the switch to it
//   owner   the account in use is the one that publishes (the dev server is
//           started with VITE_NEWS_OWNER_DID)
//   setup   `owner`, before the publication is made
//   ask     `setup`, with a sign-in that may not write updates yet: the Allow
//           sheet, and a fake /oauth/step-up that grants it in place
//   empty   `writer` with nothing published
//   error   the account's host doesn't answer
//
// The records are built by the app's own builders (src/utils/newsEdit.js), so
// a fixture can't hold a shape the app wouldn't write. What a click path
// writes lands in the same repo, and reads back.

import { NEWS_OWNER_DID, NEWS_PUBLICATION_RKEY, NEWS_WRITES, STANDARD } from '../../src/constants/news.js'
import { documentRecord, publicationRecord } from '../../src/utils/newsEdit.js'
import { TRACKER_COLLECTIONS } from '../../src/services/trackerService.js'
import { tidFrom } from '../../src/utils/tid.js'
import { FEEDBACK_PDS } from './feedback.mjs'
import { OWN_PDS, didDoc, repoAnswer } from './socialNet.mjs'

export const NEWS_MODES = ['open', 'writer', 'switch', 'owner', 'setup', 'ask', 'empty', 'error']
/** The modes in which the sample account is the one that publishes. */
export const NEWS_OWNER_MODES = ['owner', 'setup', 'ask']
/** The modes in which the app's account is signed in on this device beside the sample's. */
export const NEWS_BESIDE_MODES = ['writer', 'switch', 'empty']

/** `--news [mode]`: the mode, `open` for the bare flag. */
export function parseNews(spec) {
  const mode = spec == null || spec === true || spec === '' ? 'open' : String(spec)
  if (!NEWS_MODES.includes(mode)) throw new Error(`--news ${spec}: want one of ${NEWS_MODES.join(', ')}`)
  return mode
}

/** The app's account, and the session it has on this device beside the sample's. */
export const NEWS_ACCOUNT = Object.freeze({ did: NEWS_OWNER_DID, handle: 'ethogram.app', displayName: 'Ethogram' })
export const NEWS_TOKEN = 'preview-account-ethogram'
export const NEWS_PDS = 'https://news.preview.test'
const NEWS_HOST = new URL(NEWS_PDS).host
const FEEDBACK_HOST = new URL(FEEDBACK_PDS).host

const CHALLENGE = TRACKER_COLLECTIONS.challenge
const DAY = 24 * 3600 * 1000
const COVER = { $type: 'blob', ref: { $link: 'bafkreipreviewnewscover' }, mimeType: 'image/jpeg', size: 48210 }

// Made up, as every fixture's words are: nothing here is said to have shipped.
const UPDATES = [
  {
    id: 'challenges',
    ago: 1,
    by: 'mira',
    cover: true,
    title: 'Challenges you can win on weeks',
    summary: 'Three days a week, ten days a month: a challenge can now be won by how many of them you keep.',
    body: [
      'A challenge used to count one thing: how much. Now it can count **how steadily**.',
      '## What’s new',
      '- Pick a streak in days, weeks or months\n- Win by the longest run, or by how many weeks count\n- Once it ends, the page says who won, and anyone in it can *do it again*',
      'Joining works as before: bring [a tracker you have](https://ethogram.app/trackers) or start a fresh one.',
      '> Three days a week is a promise I can keep. Every day never was.',
      '## What’s next',
      '1. Average and total challenges on the same page\n2. A reminder on the last day',
      'The picture shows a grid of eight weeks, with the ones that count filled in. Questions go to [the feedback board](https://ethogram.app/feedback), or read more about [the format these updates are kept in](https://standard.site).',
    ].join('\n\n'),
  },
  {
    id: 'insights',
    ago: 6,
    title: 'Insights, a third view of your trackers',
    summary: '',
    body: 'Trackers has a third view beside the list and the board. It shows what changed this week, month or year, held against the one before **up to the same day**, so a Tuesday is never compared with a whole week.\n\nIt is worked out on your device and nobody else sees it.',
  },
  {
    id: 'files',
    ago: 15,
    by: 'me',
    title: 'Bring in your runs from a file',
    summary: 'GPX and FIT files, several at once, with the route if you want it.',
    body: 'Open a workout tracker and press **Import**. Pick the files your watch or your old app gave you, and each workout becomes a row with its distance, its time and its heart rate.\n\nRoutes stay off until you turn them on.',
  },
  {
    id: 'colours',
    ago: 34,
    title: 'Any emoji, any colour',
    summary: 'Every tracker has an emoji now, and its colour can be one of your own.',
    body: 'Pick an emoji from the whole set, and a colour by its hex code.',
  },
  {
    id: 'welcome',
    ago: 60,
    title: 'This is where updates go',
    summary: 'New features, changes and news about the app, in one place.',
    body: 'From now on, what changes in the app is written down here.',
  },
]

const tid = (t, n) => tidFrom(t * 1000, n)

/**
 * The publication and the updates for `mode`, as `{ mode, rows, items, cover }`:
 * `rows` is `[{ collection, rkey, value }]` for the repo of whoever publishes,
 * `items` `{ [id]: { rkey, title } }` for a target's shortcut. `me`: the
 * sample account, who signs one of them; `mira`: someone it follows. In an
 * owner mode the sample account is the one that publishes, so the records name
 * it where they would name the app's.
 */
export function buildNewsFixture({ me, mira, now, mode = null }) {
  const out = { mode, rows: [], items: {} }
  if (mode === 'setup' || mode === 'ask') return out
  const owner = NEWS_OWNER_MODES.includes(mode) ? me : NEWS_OWNER_DID
  const put = (collection, rkey, value) => out.rows.push({ collection, rkey, value: JSON.parse(JSON.stringify(value).replaceAll(NEWS_OWNER_DID, owner)) })
  put(STANDARD.publication, NEWS_PUBLICATION_RKEY, publicationRecord(null))
  if (!mode || mode === 'empty') return out
  UPDATES.forEach((u, i) => {
    const at = now.getTime() - u.ago * DAY - 2 * 3600 * 1000
    const rkey = tid(at, i + 1)
    const by = u.by === 'me' && owner !== me ? me : u.by === 'mira' ? mira : undefined
    put(STANDARD.document, rkey, documentRecord({ title: u.title, summary: u.summary, body: u.body, by }, { rkey, now: new Date(at), cover: u.cover ? COVER : undefined }))
    out.items[u.id] = { rkey, title: u.title }
  })
  return out
}

/** A target's shortcut: `news:<id or title>` is that update's page. */
export function newsPath(news, label) {
  const want = String(label || '').trim().toLowerCase()
  const hit = news?.items?.[want] || Object.values(news?.items || {}).find((i) => i.title.toLowerCase() === want)
  if (!hit) throw new Error(`No update "${label}" in the fixture (--news ${news?.mode || 'none'}). Have: ${Object.entries(news?.items || {}).map(([id, i]) => `${id} (${i.title})`).join(', ') || 'none'}`)
  return `/updates/${hit.rkey}`
}

/** What the fake /oauth/session says an `ask` sign-in may write: nothing of these, until the fake step-up (`state.newsAllowed`). */
export function newsGrants(mode, state) {
  if (mode !== 'ask') return null
  return { scope: 'atproto', generic: false, anyCollection: false, collections: state?.newsAllowed ? [...NEWS_WRITES] : [], missingAppCollections: [] }
}

/** The real proxy's refusal of a write the grant doesn't cover, or null where it does. */
export function newsRefusal({ mode, state, xrpc, collection, beside }) {
  const asks = (mode === 'ask' && !beside && !state?.newsAllowed) || (mode === 'switch' && beside)
  if (!asks || !/^com\.atproto\.repo\.(putRecord|createRecord|deleteRecord)$/.test(xrpc) || !NEWS_WRITES.includes(collection)) return null
  return { success: false, error: `This sign-in can't write ${collection} records yet.`, code: 'SCOPE_MISSING', collection, actions: ['create'], base: false }
}

const answer = (body, status = 200) => ({ status, contentType: 'application/json', headers: { 'access-control-allow-origin': '*', 'cache-control': 'no-store' }, body: JSON.stringify(body) })

// A drawing for every picture the account holds: eight weeks as a grid, some of them filled.
function picture() {
  const cells = Array.from({ length: 56 }, (_, i) => `<rect x="${180 + (i % 8) * 108}" y="${70 + Math.floor(i / 8) * 78}" width="88" height="58" rx="12" fill="${[0, 3, 4, 6].includes(i % 7) ? '#3F7D5C' : '#DDE7DF'}"/>`).join('')
  return { status: 200, contentType: 'image/svg+xml', headers: { 'access-control-allow-origin': '*' }, body: `<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="675" viewBox="0 0 1200 675"><rect width="1200" height="675" fill="#F3F1EA"/>${cells}</svg>` }
}

/**
 * The account's host over `repo` (shoot.mjs#makeRepo, live: what is written is
 * read back), for `owner` its DID. `under`: the run's other fakes, asked for
 * everything that isn't this account's news. The same account hosts the
 * community challenges, from the same repo: `community` is their mode
 * (community.mjs), `error` for reads of them that fail.
 */
export function makeNewsNet({ mode, repo, owner, community = null, under = null }) {
  const own = owner !== NEWS_OWNER_DID
  function handle(url, resourceType) {
    const xrpc = url.pathname.startsWith('/xrpc/') ? url.pathname.slice('/xrpc/'.length) : null
    const q = url.searchParams
    const ours = (url.host === NEWS_HOST || url.host === FEEDBACK_HOST) && xrpc
    if (ours && q.get('repo') === owner && (url.host === NEWS_HOST || String(q.get('collection')).startsWith('site.standard.'))) {
      if (mode === 'error' && q.get('collection') !== CHALLENGE) return answer({ error: 'InternalServerError', message: 'The host did not answer (preview --news error)' }, 502)
      if (community === 'error' && q.get('collection') === CHALLENGE) return answer({ error: 'InternalServerError', message: 'The host did not answer (preview --community error)' }, 502)
      const said = repoAnswer(xrpc, q, { did: owner, rows: (c) => repo.list(c), afterAll: true })
      if (said) return said
    }
    if (ours && xrpc === 'com.atproto.sync.getBlob') return picture()
    const theirs = under?.handle(url, resourceType) || null
    if (theirs && theirs.status < 400) return theirs
    // Who they are, where no other fake of the run has said it.
    if (url.host === 'plc.directory' && decodeURIComponent(url.pathname.slice(1)) === owner) return answer(didDoc({ did: owner, handle: NEWS_ACCOUNT.handle }, own ? OWN_PDS : NEWS_PDS))
    return theirs
  }
  return { handle, held: (url, resourceType) => !!under?.held(url, resourceType), find: (actor) => under?.find?.(actor) || null }
}
