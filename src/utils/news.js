// Updates (D-68): the news about the app, read from its records. Which
// records are updates, what one says, and the rows they make in
// Notifications.
//
// The shell reads this file (state/notificationStore.js), so it holds only
// what a launch needs: how one is written, and every word of the screens, is
// utils/newsEdit.js.
//
// PURE.
import { MARKDOWN, NEWS_LIMITS, NEWS_OWNER_DID, NEWS_OWNER_HANDLE, NEWS_PATH, NEWS_PUBLICATION_URI, STANDARD } from '../constants/news.js'

const text = (v) => (typeof v === 'string' ? v : '')
const ms = (at) => {
  const t = Date.parse(at)
  return Number.isFinite(t) ? t : 0
}
const msOf = (now) => (now instanceof Date ? now.getTime() : Number(now ?? Date.now()))

/** An update's record by its key, and the page it has in the app. */
export const newsUri = (rkey) => `at://${NEWS_OWNER_DID}/${STANDARD.document}/${rkey}`
export const newsItemPath = (rkey) => `${NEWS_PATH}/${encodeURIComponent(rkey)}`
/** The key of an update's address, or '' for any other. */
export function newsRkey(uri) {
  const start = newsUri('')
  const key = text(uri).startsWith(start) ? uri.slice(start.length) : ''
  return /^[A-Za-z0-9._:~-]+$/.test(key) ? key : ''
}

/**
 * One record as an update, or null where it isn't one: another publication's
 * document (the account may have several), one with no title, one with no
 * date, or one dated in the future, which shows once its time has come.
 *
 * `{ uri, cid, rkey, title, summary, markdown, plain, cover, by, at,
 * publishedAt, updatedAt }`. `markdown` is the text where it was written in
 * it; a document another app wrote here in a form of its own has only
 * `plain`. `by`: the DIDs named as its authors, [] for the account alone.
 */
export function updateOf(record, { now } = {}) {
  const v = record?.value
  const rkey = newsRkey(record?.uri)
  if (!rkey || !v || v.site !== NEWS_PUBLICATION_URI) return null
  const title = text(v.title).replace(/\s+/g, ' ').trim()
  const at = ms(v.publishedAt)
  if (!title || !at || at > msOf(now)) return null
  const markdown = v.content?.$type === MARKDOWN.content ? text(v.content.text?.markdown) : ''
  const edited = ms(v.updatedAt)
  return {
    uri: record.uri,
    cid: record.cid || null,
    rkey,
    title: title.slice(0, 500),
    summary: text(v.description).replace(/\s+/g, ' ').trim().slice(0, 3000),
    markdown: markdown.slice(0, NEWS_LIMITS.body * 4),
    plain: markdown ? '' : text(v.textContent).slice(0, NEWS_LIMITS.body * 4),
    cover: v.coverImage && typeof v.coverImage === 'object' ? v.coverImage : null,
    by: (Array.isArray(v.contributors) ? v.contributors : []).map((c) => c?.did).filter((d) => typeof d === 'string' && d.startsWith('did:') && d !== NEWS_OWNER_DID).slice(0, 4),
    at,
    publishedAt: new Date(at).toISOString(),
    updatedAt: edited > at ? new Date(edited).toISOString() : null,
  }
}

/** The records that are updates, newest first, each once. */
export function updatesOf(records, { now } = {}) {
  const seen = new Set()
  const out = []
  for (const r of records || []) {
    const u = updateOf(r, { now })
    if (!u || seen.has(u.uri)) continue
    seen.add(u.uri)
    out.push(u)
  }
  return out.sort((a, b) => b.at - a.at || (a.rkey < b.rkey ? 1 : -1))
}

/**
 * From when updates are news to this account: what came out before it was
 * here isn't. When it finished first run, in ms; 0 for an account with no
 * such date once it has been read whole (one from before the date was kept);
 * null while nobody knows, and then no update is a notification.
 */
export function newsSince(store) {
  const at = ms(store?.preferences?.value?.onboardedAt)
  if (at) return at
  return store?.loadedAt ? 0 : null
}

/**
 * The updates as rows of Notifications (utils/notifications.js), newest
 * first: those since `since`, and never one of your own.
 */
export function newsRows(updates, { since, me } = {}) {
  if (since == null || me === NEWS_OWNER_DID) return []
  return (updates || [])
    .filter((u) => u.at > since && !u.by.includes(me))
    .map((u) => ({
      key: `news:${u.uri}`,
      type: 'news',
      actor_did: NEWS_OWNER_DID,
      actor_handle: NEWS_OWNER_HANDLE,
      subject_uri: u.uri,
      subject_collection: STANDARD.document,
      record: { title: u.title },
      created_at: u.publishedAt,
    }))
}
