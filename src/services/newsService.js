// Updates (D-68): every read and write of the app's news.
//
// The records are one account's (constants/news.js#NEWS_OWNER_DID), so they
// are read from its own host, with no session and no index between: a page of
// its documents, one of them, or its publication. A read that failed throws,
// and is never none (architecture rule 9); only the host's own "no such
// record" is an absence (null).
//
// They are the app's own words, so they come whole: utils/foreign.js cuts
// what a stranger may say in one line, and an article is longer than that.
// utils/news.js holds them to this page's own limits.
//
// Writes go over the network, never the outbox, through an agent of the
// account that publishes (oauth-client-backend.js#agentFor), which needn't be
// the one in use. The records are built by utils/newsEdit.js; this file only
// sends them.
import { NEWS_OWNER_DID, NEWS_PAGE, NEWS_PUBLICATION_RKEY, STANDARD } from '../constants/news.js'
import { fromTheirHost, getRecordFromPds, listRecordsFromPds } from '../utils/didResolver.js'
import { isRecordNotFound } from '../utils/recordNotFound.js'

/** A page of documents, newest first: `{ records: [{ uri, cid, value }], cursor }`. */
export async function readDocuments({ cursor, limit = NEWS_PAGE } = {}) {
  const page = await fromTheirHost(NEWS_OWNER_DID, (pds) => listRecordsFromPds(pds, NEWS_OWNER_DID, STANDARD.document, { cursor, limit, whole: true }))
  // A page of something else in the host's place (a sign-in page for a hotel's network) isn't an empty list.
  if (!Array.isArray(page?.records)) throw new Error('No answer')
  const records = page.records.filter((r) => r?.uri && r?.value).map((r) => ({ uri: r.uri, cid: r.cid || null, value: r.value }))
  return { records, cursor: page.records.length < limit ? null : page.cursor || null }
}

async function readOne(collection, rkey, opts) {
  try {
    const r = await getRecordFromPds(NEWS_OWNER_DID, collection, rkey, opts)
    return { uri: r.uri, cid: r.cid, value: r.value }
  } catch (e) {
    if (e?.code === 'RecordNotFound') return null
    throw e
  }
}
/** One document, or null where there is none. `fresh`: as an edit needs it, from the host the directory names now. */
export const readDocument = (rkey, { fresh = false } = {}) => readOne(STANDARD.document, rkey, fresh ? { own: true } : { whole: true })
/** The publication, or null where it hasn't been made. */
export const readPublication = () => readOne(STANDARD.publication, NEWS_PUBLICATION_RKEY, { own: true })

/**
 * Put a record: `{ uri, cid, value }` as the host answered. `swap`: the
 * version it was made from (the host refuses it over any other, `code:
 * 'InvalidSwap'`), or null for one that mustn't be there yet.
 */
export async function putNews(agent, { collection, rkey, record, swap }) {
  const res = await agent.com.atproto.repo.putRecord({ repo: NEWS_OWNER_DID, collection, rkey, record, ...(swap === undefined ? {} : { swapRecord: swap }) })
  return { uri: res?.data?.uri || `at://${NEWS_OWNER_DID}/${collection}/${rkey}`, cid: res?.data?.cid || null, value: record }
}

/** Delete a document. Gone already is gone. */
export async function deleteNews(agent, rkey) {
  try {
    await agent.com.atproto.repo.deleteRecord({ repo: NEWS_OWNER_DID, collection: STANDARD.document, rkey })
  } catch (e) {
    if (!isRecordNotFound(e)) throw e
  }
}
