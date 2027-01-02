// Updates (D-68): writing one, and every word the screens say.
//
// Records are built here and nowhere else (architecture rule 27), against
// standard.site's lexicons (copies in scripts/fixtures/standard/,
// scripts/check-news.mjs): a publication, and a document for each update
// whose text is Markdown. An edit is laid over the record as the host has it,
// so a field this app doesn't show is kept.
//
// PURE.
import { APP_NAME } from '../constants/app.js'
import { MARKDOWN, NEWS_LIMITS, NEWS_OWNER_DID, NEWS_OWNER_HANDLE, NEWS_PUBLICATION, NEWS_PUBLICATION_URI, NEWS_URL, STANDARD } from '../constants/news.js'
import { dateInWords } from './format.js'
import { graphemes } from './graphemes.js'
import { inlineText, markdownBlocks, markdownText } from './markdown.js'

const text = (v) => (typeof v === 'string' ? v : '')
const iso = (now) => (now instanceof Date ? now : new Date(now ?? Date.now())).toISOString()
const oneLine = (v) => text(v).replace(/\s+/g, ' ').trim()

// ---- the records -----------------------------------------------------------

/** The publication, over the one held: what another app added to it stays. */
export function publicationRecord(held, { icon } = {}) {
  return {
    preferences: { showInDiscover: true },
    name: NEWS_PUBLICATION.name,
    description: NEWS_PUBLICATION.description,
    ...(held || {}),
    $type: STANDARD.publication,
    url: NEWS_URL,
    ...(icon ? { icon } : {}),
  }
}

/** Nothing written yet. `by`: the DID it is signed with, the app's account for none. */
export const blankDraft = (by = NEWS_OWNER_DID) => ({ title: '', summary: '', body: '', by })

/** A draft as it is saved: one line where there is one, trimmed. */
export const cleanDraft = (draft) => ({
  title: oneLine(draft?.title),
  summary: oneLine(draft?.summary),
  body: text(draft?.body).replace(/\r\n?/g, '\n').trim(),
  by: text(draft?.by) || NEWS_OWNER_DID,
})

/** An update, as a draft for its edit. */
export const draftOfUpdate = (u) => ({ title: u?.title || '', summary: u?.summary || '', body: u?.markdown || u?.plain || '', by: u?.by?.[0] || NEWS_OWNER_DID })

/** Is there anything in it to lose? */
export function sameDraft(a, b) {
  const x = cleanDraft(a)
  const y = cleanDraft(b)
  return x.title === y.title && x.summary === y.summary && x.body === y.body && x.by === y.by
}

/** Why it can't be published, or null: 'title', 'titleLong', 'summaryLong', 'body', 'bodyLong'. */
export function draftProblem(draft) {
  const d = cleanDraft(draft)
  if (!d.title) return 'title'
  if (graphemes(d.title) > NEWS_LIMITS.title) return 'titleLong'
  if (graphemes(d.summary) > NEWS_LIMITS.summary) return 'summaryLong'
  if (!markdownText(d.body)) return 'body'
  if (graphemes(d.body) > NEWS_LIMITS.body) return 'bodyLong'
  return null
}

const words = (draft) => ({
  title: draft.title,
  ...(draft.summary ? { description: draft.summary } : {}),
  content: { $type: MARKDOWN.content, flavor: 'commonmark', text: { $type: MARKDOWN.text, markdown: draft.body } },
  textContent: markdownText(draft.body),
  // The account it is published by needs no naming; a person who signs it does.
  ...(draft.by !== NEWS_OWNER_DID ? { contributors: [{ did: draft.by }] } : {}),
})

/** A new update, for the key `rkey`. `cover`: an uploaded picture. */
export function documentRecord(draft, { rkey, now, cover } = {}) {
  return {
    $type: STANDARD.document,
    site: NEWS_PUBLICATION_URI,
    path: `/${rkey}`,
    ...words(cleanDraft(draft)),
    ...(cover ? { coverImage: cover } : {}),
    publishedAt: iso(now),
  }
}

/**
 * An edit, over the record the host holds. `cover`: a new picture, null to
 * take the one it has away, undefined to keep it. When it came out stays.
 */
export function editedDocument(held, draft, { rkey, now, cover } = {}) {
  const d = cleanDraft(draft)
  const out = { ...held, $type: STANDARD.document, site: NEWS_PUBLICATION_URI, path: `/${rkey}` }
  const was = Array.isArray(held?.contributors) ? held.contributors : []
  delete out.description
  delete out.contributors
  Object.assign(out, words(d))
  // Someone already named keeps what was said of them (a role, a name).
  if (was[0]?.did === d.by) out.contributors = was
  if (cover === null) delete out.coverImage
  else if (cover) out.coverImage = cover
  out.updatedAt = iso(now)
  return out
}

/** The Bluesky post a new update is shared by, over its link's card. */
export const shareMessage = (u) => u.title

// ---- what the screens say ----------------------------------------------------

/** What an update says in a line: its summary, else how it begins. */
export function excerpt(u, max = 200) {
  if (u?.summary) return u.summary
  const first = markdownBlocks(u?.markdown).find((b) => b.type === 'p')
  const all = oneLine(u?.markdown ? (first ? inlineText(first.children) : markdownText(u.markdown)) : u?.plain)
  if (all.length <= max) return all
  const cut = all.slice(0, max)
  return `${cut.slice(0, cut.lastIndexOf(' ') > max / 2 ? cut.lastIndexOf(' ') : max).replace(/[\s,;:.]+$/, '')}…`
}

/** The day it came out: "2 January 2027", in the reader's words. */
export const newsDay = (at, locale) => dateInWords(new Date(at), { day: 'numeric', month: 'long', year: 'numeric' }, locale)

/** Who signed it, in words: '' for the app's own account. `names`: a Map of DID → name. */
export function bylineWords(u, names) {
  return (u?.by || [])
    .map((did) => names?.get?.(did) || '')
    .filter(Boolean)
    .join(' and ')
}

/** What the Publish button says. */
export function publishWords(problem, { editing = false } = {}) {
  if (problem === 'title') return 'Add a title'
  if (problem === 'titleLong') return 'Shorten the title'
  if (problem === 'summaryLong') return 'Shorten the summary'
  if (problem === 'body') return 'Add the text'
  if (problem === 'bodyLong') return 'Shorten the text'
  return editing ? 'Save' : 'Publish'
}

/** What a write that failed says. */
export function writeWords(error, fallback) {
  switch (error?.code) {
    case 'OFFLINE':
      return 'You’re offline. Try again when you’re back online.'
    case 'SCOPE_MISSING':
      return `@${NEWS_OWNER_HANDLE} has to allow this first.`
    case 'FRONTEND_SESSION_INVALID':
    case 'OAUTH_SESSION_MISSING':
      return `@${NEWS_OWNER_HANDLE} is signed out. Sign in to it again in Accounts.`
    case 'InvalidSwap':
      return 'This was changed somewhere else since you opened it. Copy what you wrote, then open it again.'
    case 'RecordNotFound':
      return 'This update was deleted somewhere else.'
    default:
      return fallback
  }
}

export const NEWS_COPY = Object.freeze({
  title: 'Updates',
  about: `New features, changes and news about ${APP_NAME}.`,
  write: 'Write an update',
  more: 'Show older updates',
  moreFailed: 'The older ones didn’t load. Try again.',
  edited: 'Edited',
  missing: Object.freeze({ title: 'This update isn’t here', line: 'It may have been deleted.', action: 'See all updates' }),
  empty: Object.freeze({ title: 'No updates yet', line: 'What’s new shows here.', mine: 'The first one you write shows here, and in everyone’s notifications.' }),
  failed: Object.freeze({ title: 'The updates didn’t load', line: 'Check the connection and try again.', offline: 'They load when you’re back online.', one: 'This update didn’t load', oneOffline: 'It loads when you’re back online.' }),
  stale: Object.freeze({ line: 'Couldn’t check for new ones. These are from earlier.', offline: 'You’re offline. These are from earlier.' }),
  setup: Object.freeze({
    title: 'Set up updates',
    line: `This makes a publication in @${NEWS_OWNER_HANDLE}’s account. Every update is a public record in it, so other apps can show them too.`,
    action: 'Set up updates',
    done: 'Updates are set up.',
    failed: 'That didn’t save. Try again.',
    elsewhere: `Nothing can be published until @${NEWS_OWNER_HANDLE} sets this up. Switch to it, then open this page.`,
  }),
  allow: Object.freeze({
    title: 'Allow updates',
    line: 'Updates are saved in this account as public records, so the account’s server asks you first. You come back here afterwards.',
    action: 'Continue',
    switchTitle: `Allow it in @${NEWS_OWNER_HANDLE}`,
    switchLine: `Updates are saved in @${NEWS_OWNER_HANDLE}’s account, and its server has to be asked from there.`,
    kept: 'What you wrote is kept on this device.',
    switchAction: `Switch to @${NEWS_OWNER_HANDLE}`,
  }),
  form: Object.freeze({
    newTitle: 'Write an update',
    editTitle: 'Edit update',
    by: 'From',
    byApp: `Signed by ${APP_NAME}.`,
    byPerson: `Signed by you, and published by @${NEWS_OWNER_HANDLE}.`,
    title: 'Title',
    summary: 'Summary',
    summaryNote: 'Optional',
    summaryHint: 'Shown in the list and on shared links.',
    body: 'Text',
    bodyHint: 'Markdown: **bold**, *italics*, [a link](https://…), # a heading, and - for a list.',
    cover: 'Picture',
    coverNote: 'Optional',
    coverHint: 'A screen reader can’t describe it, so say in the text what it shows.',
    choose: 'Choose a picture',
    another: 'Choose another',
    removeCover: 'Remove the picture',
    write: 'Write',
    preview: 'Preview',
    nothing: 'Nothing to show yet.',
    public: `Everyone on ${APP_NAME} gets it in their notifications. It’s a public record in @${NEWS_OWNER_HANDLE}’s account.`,
    publicEdit: 'Saving changes it for everyone. Nobody is notified again.',
    published: 'Published.',
    saved: 'Saved.',
    failed: 'That didn’t publish. What you wrote is still here. Try again.',
    saveFailed: 'That didn’t save. What you wrote is still here. Try again.',
    share: 'Share to Bluesky',
    offline: 'You’re offline. Publishing needs a connection.',
  }),
  leave: Object.freeze({ title: 'Leave without saving?', line: 'Your changes aren’t saved yet.', stay: 'Keep editing', go: 'Leave' }),
  discard: Object.freeze({ action: 'Discard draft', done: 'Draft discarded.' }),
  denied: Object.freeze({ title: 'You can’t write updates here', line: `They’re written by whoever has @${NEWS_OWNER_HANDLE} signed in on their device.` }),
  remove: Object.freeze({ item: 'Delete', title: 'Delete this update?', line: 'It goes from this page and from everyone’s notifications. Links to it stop working.', action: 'Delete', keep: 'Keep it', done: 'Deleted.', failed: 'That didn’t delete. Try again.' }),
})
