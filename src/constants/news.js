// Updates (D-68): where the news about the app lives and the names of the
// records it is made of.
//
// The records are standard.site's shared lexicons (`site.standard.*`), not
// ours: one publication in the repo of the app's own account, and a document
// there for every update. So the news is not only this app's to show: any
// reader of standard.site documents can. In the code it is "news", since an
// "update" here is a new build of the app (utils/updateGate.js).
//
// No imports and plain values only: the check scripts, the preview harness
// and Vercel's edge bundle (og/read.js) import this file by a relative path.

// A build's own settings (Vite's; absent in Node and at the edge).
const env = (typeof import.meta !== 'undefined' && import.meta.env) || {}
const didOr = (value, fallback) => (/^did:[a-z]+:[A-Za-z0-9._:%-]+$/.test(String(value || '')) ? String(value) : fallback)

/**
 * The account the updates are published by: ethogram.app. A build's
 * VITE_NEWS_OWNER_DID wins (a staging deployment with news of its own; the
 * preview harness, whose sample account then publishes).
 */
export const NEWS_OWNER_DID = didOr(env.VITE_NEWS_OWNER_DID, 'did:plc:t6nrcpfchakxdkz7zzeahgkd')
export const NEWS_OWNER_HANDLE = 'ethogram.app'

/** The collections, by what each is. Always go through the keys. */
export const STANDARD = Object.freeze({
  publication: 'site.standard.publication',
  document: 'site.standard.document',
})
// What a document's `content` is: its text in Markdown (markpub.at's lexicon).
export const MARKDOWN = Object.freeze({ content: 'at.markpub.markdown', text: 'at.markpub.text' })

// The publication's record key, fixed, so every update can name it and the
// app's address can vouch for it (public/.well-known/, docs/UPDATES.md). A
// TID, as the lexicon asks.
export const NEWS_PUBLICATION_RKEY = '3n64nzjig2246'
export const NEWS_PUBLICATION_URI = `at://${NEWS_OWNER_DID}/${STANDARD.publication}/${NEWS_PUBLICATION_RKEY}`

// Where the updates are read: the page in the app, and the publication's own
// address, which a document's `path` (`/<its key>`) goes on from. Never the
// address a preview or a dev server happens to run at: it is in the records.
export const NEWS_PATH = '/updates'
export const NEWS_URL = 'https://ethogram.app/updates'

// What publishing writes. Sign-in asks for neither (backend/lib/scopes.js's
// INTEGRATIONS): the account's server is asked when the updates are set up.
export const NEWS_WRITES = Object.freeze([STANDARD.publication, STANDARD.document])

// The publication as Set up updates writes it.
export const NEWS_PUBLICATION = Object.freeze({
  name: 'Ethogram updates',
  description: 'New features, changes and news about Ethogram.',
})

// In characters a person would count (graphemes). The lexicon takes more of
// each: a title is one line in a list and a notification, and a summary is
// what a link's card and the list say.
export const NEWS_LIMITS = Object.freeze({ title: 120, summary: 300, body: 20000 })

/** How many updates a page reads, and how many a launch does. */
export const NEWS_PAGE = 30
export const NEWS_FEW = 10
