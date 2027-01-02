// Publishing updates (D-68): who may from this device, and every write.
//
// Everything is written to one account, the app's own (constants/news.js#
// NEWS_OWNER_DID), and only its own sign-in can write there. So nobody has to
// be named as a writer anywhere: whoever has that account signed in on this
// device may publish, from it or from any other account here
// (oauth-client-backend.js#agentFor), and an update signed by a person names
// them in the record.
//
//   publishUpdate(client, draft, { cover })       a new one
//   saveUpdate(client, update, draft, { cover })  an edit, over the version
//                                                 the form was made from
//   deleteUpdate(client, rkey)
//   setUpNews(client)             the publication, in that account alone
//   loadPublication()             is it there? { publication } or { error }
//   draftFor, keepDraft, dropDraft   what was written and not yet sent,
//                                 kept on this device (a trip to the
//                                 account's server reloads the page)
//
// Each write resolves `{ ok, error }` and, when it landed, lays what the host
// answered into newsStore.js. Over the network, never the outbox (rules 23
// and 27); both the account in use and the one written to are asked about
// first (rule 17). Loaded by the screens that publish, never the shell.
import { NEWS_OWNER_DID, NEWS_PUBLICATION_RKEY, STANDARD } from '../constants/news.js'
import { deleteNews, putNews, readDocument, readPublication } from '../services/newsService.js'
import { uploadBlobImage } from '../utils/images.js'
import { newsUri } from '../utils/news.js'
import { blankDraft, cleanDraft, documentRecord, editedDocument, publicationRecord, sameDraft } from '../utils/newsEdit.js'
import { generateTid } from '../utils/tid.js'
import { mayWrite } from './deletionStore.js'
import { laidPublication, layIn, takeOut } from './newsStore.js'
import { networkAccount } from './trackerStore.js'

const isOnline = () => typeof navigator === 'undefined' || navigator.onLine !== false
const refuse = (code, message) => Object.assign(new Error(message), { code })

// The agent that writes to the app's account, or a refusal.
function publisher(client) {
  const acct = networkAccount()
  if (!acct || !mayWrite(acct.did) || !mayWrite(NEWS_OWNER_DID)) throw refuse('OAUTH_SESSION_MISSING', 'Signed out')
  if (!isOnline()) throw refuse('OFFLINE', 'Offline')
  const agent = client?.agentFor?.(NEWS_OWNER_DID)
  if (!agent) throw refuse('FRONTEND_SESSION_INVALID', 'The app’s account is not signed in here')
  return agent
}

// A swap the host refused, by whichever words it says so.
const named = (e) => (e?.code !== 'InvalidSwap' && e?.status === 400 && /record was at/i.test(String(e?.message || '')) ? Object.assign(e, { code: 'InvalidSwap' }) : e)

async function attempt(fn) {
  try {
    return { ok: true, ...(await fn()) }
  } catch (e) {
    return { ok: false, error: named(e) }
  }
}

// A picked file is uploaded; null (taken away) and undefined (as it was) are as they are.
const uploaded = (agent, cover) => (cover instanceof Blob ? uploadBlobImage({ agent }, cover) : cover)

/** Publish a new update: `{ ok, rkey }`. */
export const publishUpdate = (client, draft, { cover } = {}) =>
  attempt(async () => {
    const agent = publisher(client)
    const picture = await uploaded(agent, cover)
    const rkey = generateTid()
    const record = documentRecord(draft, { rkey, cover: picture || undefined })
    layIn(await putNews(agent, { collection: STANDARD.document, rkey, record, swap: null }))
    return { rkey }
  })

/** Save an edit of `update` (utils/news.js#updateOf's), made from its `cid`. */
export const saveUpdate = (client, update, draft, { cover } = {}) =>
  attempt(async () => {
    const agent = publisher(client)
    const { rkey } = update
    const held = await readDocument(rkey, { fresh: true })
    if (!held) throw refuse('RecordNotFound', 'Deleted')
    if (held.cid !== update.cid) throw refuse('InvalidSwap', 'Changed meanwhile')
    const picture = await uploaded(agent, cover)
    const record = editedDocument(held.value, draft, { rkey, cover: picture })
    layIn(await putNews(agent, { collection: STANDARD.document, rkey, record, swap: held.cid || undefined }))
    return { rkey }
  })

export const deleteUpdate = (client, rkey) =>
  attempt(async () => {
    await deleteNews(publisher(client), rkey)
    takeOut(newsUri(rkey))
    return {}
  })

// The app's icon, for the publication's. Without it where it can't be had.
async function publicationIcon(agent) {
  try {
    const res = await fetch('/pwa-512.png')
    if (!res.ok) return undefined
    const file = await res.blob()
    if (file.type !== 'image/png') return undefined
    return (await agent.uploadBlob(file, { encoding: 'image/png' }))?.data?.blob
  } catch {
    return undefined
  }
}

/** Make the publication, or put right the one that is there. */
export const setUpNews = (client) =>
  attempt(async () => {
    const agent = publisher(client)
    const held = await readPublication()
    const icon = held?.value?.icon ? undefined : await publicationIcon(agent)
    const record = publicationRecord(held?.value, { icon })
    const publication = await putNews(agent, { collection: STANDARD.publication, rkey: NEWS_PUBLICATION_RKEY, record, swap: held ? held.cid || undefined : null })
    laidPublication(publication)
    return { publication }
  })

/** Ask the host whether the publication is there: `{ publication }` (null: it isn't), or `{ error }`. */
export async function loadPublication() {
  try {
    const publication = await readPublication()
    laidPublication(publication)
    return { publication }
  } catch (error) {
    return { error }
  }
}

// ---- what was written and not yet sent ------------------------------------------

const DRAFT_KEY = 'tracker-news-draft'
function drafts() {
  try {
    const held = JSON.parse(localStorage.getItem(DRAFT_KEY) || 'null')
    return held && typeof held === 'object' && !Array.isArray(held) ? held : {}
  } catch {
    return {}
  }
}
function save(all) {
  try {
    if (Object.keys(all).length) localStorage.setItem(DRAFT_KEY, JSON.stringify(all))
    else localStorage.removeItem(DRAFT_KEY)
  } catch {
    // No storage: the page still holds it.
  }
}

/** The draft kept for an update's key, or for 'new': `{ draft, cid }`, or null. */
export function draftFor(key) {
  const held = drafts()[key]
  return held?.draft ? { draft: cleanDraft(held.draft), cid: held.cid || null } : null
}
/** Keep `draft`. `cid`: the version an edit was made from. An empty new one is let go. */
export function keepDraft(key, draft, cid = null) {
  const all = drafts()
  if (key === 'new' && sameDraft(draft, blankDraft(draft.by))) delete all[key]
  else all[key] = { draft, cid }
  save(all)
}
export function dropDraft(key) {
  const all = drafts()
  delete all[key]
  save(all)
}
