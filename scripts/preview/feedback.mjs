// The feedback board's fakes (shoot.mjs --feedback [mode]; D-60): the
// records a board is made of, in the repos they would be in, and the three
// outside hosts the app reads them from.
//
//   the board's owner's host        the board's record, who moderates, and
//   and each moderator's            what they decided (status, pin, hide,
//                                   closed replies): com.atproto.repo.*
//   the index of links              which records name the board or a piece
//   (FEEDBACK_INDEX_URL)            of feedback: /links, /links/all
//   the record cache                each of those records:
//   (FEEDBACK_RECORDS_URL)          /xrpc/com.atproto.repo.getRecord
//
// plus the PLC directory and Bluesky's profiles for the people in it. The
// sample account's own feedback is put in the harness's live repo, so what a
// click path writes (a vote, a reply, a status) reads back here too: the fake
// index and cache look in that repo as well as the people's.
//
// Modes (--feedback <mode>; bare is `open`):
//
//   open       a board with nine pieces of feedback; the account is one of
//              the people who sent some
//   moderator  the same, and the owner named the account a moderator
//   owner      the account owns the board (the dev server is started with
//              VITE_FEEDBACK_OWNER_DID), with one moderator named
//   setup      the account owns a board that isn't made yet
//   closed     nobody has made the board
//   empty      a board with nothing on it
//   ask        `open`, with a sign-in that may not write feedback yet: the
//              Allow sheet, and a fake /oauth/step-up that grants it in place
//   partial    `open`, where the record cache fails for one person's records
//   error      the owner's host doesn't answer
//
// Every record is built by the app's own builders (src/utils/feedback.js),
// so a fixture can't hold a shape the app wouldn't write.

import { FEEDBACK_INDEX_URL, FEEDBACK_OWNER_DID, FEEDBACK_RECORDS_URL, FEEDBACK_SPACE_RKEY, FEEDBACK_WRITES, USERINPUT } from '../../src/constants/feedback.js'
import { discussionRecord, kindsOf, lockRecord, markRecord, memberRecord, replyRecord, spaceRecord, statusRecord, voteRecord } from '../../src/utils/feedback.js'
import { tidFrom } from '../../src/utils/tid.js'
import { OWN_PDS, didDoc } from './socialNet.mjs'

export const FEEDBACK_MODES = ['open', 'moderator', 'owner', 'setup', 'closed', 'empty', 'ask', 'partial', 'error']
/** The modes in which the sample account is the board's owner. */
export const FEEDBACK_OWNER_MODES = ['owner', 'setup']

/** `--feedback [mode]`: the mode, `open` for the bare flag. */
export function parseFeedback(spec) {
  const mode = spec == null || spec === true || spec === '' ? 'open' : String(spec)
  if (!FEEDBACK_MODES.includes(mode)) throw new Error(`--feedback ${spec}: want one of ${FEEDBACK_MODES.join(', ')}`)
  return mode
}

/** The host the people in the board keep their repos on. */
export const FEEDBACK_PDS = 'https://feedback.preview.test'
const INDEX_HOST = new URL(FEEDBACK_INDEX_URL).host
const CACHE_HOST = new URL(FEEDBACK_RECORDS_URL).host
const PDS_HOST = new URL(FEEDBACK_PDS).host
const PLC_HOST = 'plc.directory'
const APPVIEW_HOST = 'public.api.bsky.app'

const BRAND = { key: 'ethogram', did: FEEDBACK_OWNER_DID, handle: 'ethogram.app', displayName: 'Ethogram' }
export const FEEDBACK_PEOPLE = [
  { key: 'tove', did: 'did:plc:preview7feedback7tove', handle: 'tovelind.bsky.social', displayName: 'Tove Lind' },
  { key: 'kofi', did: 'did:plc:preview7feedback7kofi', handle: 'kofimensah.bsky.social', displayName: 'Kofi Mensah' },
  { key: 'ines', did: 'did:plc:preview7feedback7ines', handle: 'inesduarte.bsky.social', displayName: 'Ines Duarte' },
  { key: 'omar', did: 'did:plc:preview7feedback7omar', handle: 'omarhaddad.bsky.social', displayName: 'Omar Haddad' },
  { key: 'lena', did: 'did:plc:preview7feedback7lena', handle: 'lenafischer.bsky.social', displayName: 'Lena Fischer' },
]

const HOUR = 3600 * 1000
const DAY = 24 * HOUR

// The sample board: who said what, how long ago, and what became of it.
// `by` and the names in `votes`, `replies`, `status`, `pin`, `hide` and `lock`
// are keys of the people above, `me` (the sample account) or `owner`.
const BOARD = [
  {
    id: 'sunday',
    by: 'tove',
    kind: 'suggestion',
    title: 'Let a week start on Sunday',
    body: 'My week starts on Sunday, so a weekly goal is a day out for me. A setting for the first day of the week would fix it.',
    ago: 6 * DAY,
    votes: ['tove', 'kofi', 'ines', 'omar', 'lena', 'me'],
    replies: [{ by: 'me', body: 'Monday works for me, but a choice would be good.', ago: 5 * DAY }],
    status: { by: 'owner', state: 'planned', note: 'On the list for the next release.', ago: 4 * DAY },
    pin: 'owner',
  },
  {
    id: 'clock',
    by: 'kofi',
    kind: 'bug',
    title: 'The running clock stops when the phone locks',
    body: 'I start the clock on Reading, lock the phone, and when I come back it shows the time from before.\n\nIt catches up after a few seconds, but the first figure is wrong.',
    ago: 2 * DAY,
    votes: ['kofi', 'tove', 'ines'],
    replies: [
      { by: 'owner', body: 'Thanks. Which phone and browser is this?', ago: 2 * DAY - 2 * HOUR },
      { by: 'kofi', body: 'iPhone 15, Safari, installed to the home screen.', ago: 2 * DAY - 3 * HOUR },
    ],
    status: { by: 'lena', state: 'under-review', ago: DAY + 20 * HOUR },
  },
  {
    id: 'photo',
    by: 'me',
    kind: 'bug',
    title: 'A photo didn’t upload on a slow connection',
    body: 'On the train the entry saved but its photo never arrived. Trying again at home worked.',
    ago: DAY,
    votes: ['me', 'tove'],
    replies: [{ by: 'lena', body: 'We’re looking at this one.', ago: 20 * HOUR }],
    status: { by: 'owner', state: 'in-progress', ago: 18 * HOUR },
  },
  {
    id: 'zones',
    by: 'ines',
    kind: 'bug',
    title: 'A streak ended after a flight across time zones',
    body: 'I logged before take-off and again after landing. Both were on the right day for me, and the streak still ended.',
    ago: 5 * HOUR,
    votes: ['ines'],
    replies: [],
  },
  {
    id: 'picture',
    by: 'ines',
    kind: 'suggestion',
    title: 'Save a tracker’s chart as a picture',
    body: '',
    ago: 9 * DAY,
    votes: ['ines', 'omar'],
    replies: [],
  },
  {
    id: 'watch',
    by: 'kofi',
    kind: 'suggestion',
    title: 'An Apple Watch app',
    body: 'Mostly to start and stop the clock and to tick a habit.',
    ago: 12 * DAY,
    votes: ['kofi', 'ines', 'omar', 'tove'],
    replies: [],
    status: { by: 'owner', state: 'backlog', ago: 11 * DAY },
  },
  {
    id: 'project',
    by: 'omar',
    kind: 'question',
    title: 'Can a check-in ask about a project?',
    body: '',
    ago: 3 * DAY,
    votes: ['omar'],
    replies: [{ by: 'owner', body: 'Not yet: a check-in asks about trackers you log. A project’s steps are ticked on its page.', ago: 3 * DAY - HOUR }],
    status: { by: 'owner', state: 'closed', note: 'Answered below.', ago: 3 * DAY - HOUR },
    lock: 'owner',
  },
  {
    id: 'schedule',
    by: 'tove',
    kind: 'suggestion',
    title: 'Dark theme on a schedule',
    body: '',
    ago: 20 * DAY,
    votes: ['tove'],
    replies: [],
    status: { by: 'owner', state: 'declined', note: 'The theme follows the device, which can already do this.', ago: 19 * DAY },
  },
  {
    id: 'spam',
    by: 'omar',
    kind: 'question',
    title: 'Followers for sale, cheap',
    body: 'Write to me.',
    ago: 4 * HOUR,
    votes: [],
    replies: [],
    hide: 'owner',
  },
]

const cidOf = (rkey, n) => `bafyreifeedback${rkey}${n.toString(36)}`

/**
 * The board for `mode`, around the sample account (`fixture`: its `did`,
 * `handle`, `displayName`):
 *
 *   owner    who owns the board, `{ did, handle, displayName }`
 *   people   everyone whose profile and DID the fakes answer for
 *   repos    `{ [did]: { [collection]: [{ uri, cid, value }] } }`, everyone's
 *            but the sample account's
 *   own      the sample account's records, `[{ collection, rkey, value }]`,
 *            for the harness's live repo
 *   items    `{ [id]: { uri, did, rkey, title } }`, for a target's shortcut
 */
export function buildFeedbackFixture(fixture, now, mode = 'open') {
  const me = { key: 'me', did: fixture.did, handle: fixture.handle, displayName: fixture.displayName }
  const mine = FEEDBACK_OWNER_MODES.includes(mode)
  const owner = mine ? me : BRAND
  const who = (key) => (key === 'me' ? me : key === 'owner' ? owner : FEEDBACK_PEOPLE.find((p) => p.key === key))
  const people = [BRAND, ...FEEDBACK_PEOPLE]
  const repos = {}
  const own = []
  let seq = 0
  const put = (person, collection, rkey, value) => {
    const row = { uri: `at://${person.did}/${collection}/${rkey}`, cid: cidOf(rkey, ++seq), value }
    if (person.did === me.did) own.push({ collection, rkey, value })
    else ((repos[person.did] ??= {})[collection] ??= []).push(row)
    return row
  }
  const at = (ago) => new Date(now.getTime() - ago)
  const tid = (ago, clock = 0) => tidFrom((now.getTime() - ago) * 1000, clock)
  const out = { mode, owner, people, repos, own, items: {} }
  for (const p of people) repos[p.did] ??= {}

  if (mode === 'closed' || mode === 'setup' || mode === 'error') return out

  const spaceValue = spaceRecord(undefined, { now: at(40 * DAY) })
  const space = put(owner, USERINPUT.space, FEEDBACK_SPACE_RKEY, spaceValue)
  const kinds = kindsOf(space)
  // Who moderates: Lena always, and the sample account when asked.
  put(owner, USERINPUT.member, tid(30 * DAY, 1), memberRecord({ space, did: who('lena').did }, { now: at(30 * DAY) }))
  if (mode === 'moderator') put(owner, USERINPUT.member, tid(29 * DAY, 2), memberRecord({ space, did: me.did }, { now: at(29 * DAY) }))
  if (mode === 'empty') return out

  let n = 0
  for (const d of BOARD) {
    n += 1
    const author = who(d.by)
    const rkey = tid(d.ago, n)
    const row = put(author, USERINPUT.discussion, rkey, discussionRecord({ kind: d.kind, title: d.title, body: d.body }, { space, kinds, now: at(d.ago) }))
    out.items[d.id] = { uri: row.uri, did: author.did, rkey, title: d.title }
    // A vote sits under the subject's own key in the voter's repo.
    for (const v of d.votes) put(who(v), USERINPUT.upvote, rkey, voteRecord(row, { now: at(d.ago - 10 * 60 * 1000) }))
    d.replies.forEach((r, i) => put(who(r.by), USERINPUT.reply, tid(r.ago, 100 + n * 8 + i), replyRecord({ subject: row, body: r.body }, { now: at(r.ago) })))
    if (d.status) put(who(d.status.by), USERINPUT.status, tid(d.status.ago, 200 + n), statusRecord({ subject: row, state: d.status.state, note: d.status.note }, { now: at(d.status.ago) }))
    if (d.pin) put(who(d.pin), USERINPUT.pin, tid(d.ago - HOUR, 300 + n), markRecord('pin', { space, subject: row }, { now: at(d.ago - HOUR) }))
    if (d.hide) put(who(d.hide), USERINPUT.hide, tid(d.ago - HOUR, 400 + n), markRecord('hide', { space, subject: row }, { now: at(d.ago - HOUR) }))
    if (d.lock) put(who(d.lock), USERINPUT.lock, tid(d.ago - 2 * HOUR, 500 + n), lockRecord({ subject: row }, { now: at(d.ago - 2 * HOUR) }))
  }
  return out
}

/** A target's shortcut: `feedback:<id or title>` is that piece of feedback's page. */
export function feedbackPath(fb, label) {
  const want = String(label || '').trim().toLowerCase()
  const hit = fb?.items?.[want] || Object.values(fb?.items || {}).find((i) => i.title.toLowerCase() === want)
  if (!hit) throw new Error(`No feedback "${label}" in the fixture (--feedback ${fb?.mode || 'open'}). Have: ${Object.entries(fb?.items || {}).map(([id, i]) => `${id} (${i.title})`).join(', ') || 'none'}`)
  return `/feedback/${hit.did}/${hit.rkey}`
}

/**
 * What the fake /oauth/session says this sign-in may write, under `ask`: our
 * own records and nothing of the board's, until the fake step-up
 * (`state.feedbackAllowed`).
 */
export function feedbackGrants(mode, state) {
  if (mode !== 'ask') return null
  const all = [...FEEDBACK_WRITES.everyone, ...FEEDBACK_WRITES.moderator, ...FEEDBACK_WRITES.owner]
  return { scope: 'atproto', generic: false, anyCollection: false, collections: state?.feedbackAllowed ? all : [], missingAppCollections: [] }
}

const answer = (body, status = 200) => ({
  status,
  contentType: 'application/json',
  headers: { 'access-control-allow-origin': '*', 'cache-control': 'no-store' },
  body: JSON.stringify(body),
})
const lower = (s) => String(s || '').trim().toLowerCase().replace(/^@/, '')
const keyOf = (row) => row.uri.split('/').pop()
// A dot-path into a record ('.subject.uri'), as the index names one.
const at = (value, path) => path.split('.').filter(Boolean).reduce((v, k) => (v && typeof v === 'object' ? v[k] : undefined), value)

/**
 * The hosts a board is read from, over `fb` (buildFeedbackFixture) and the
 * harness's live repo for the sample account (`liveRepo`, `did`). `under`:
 * the social net (socialNet.mjs#makeSocialNet) when the run has one; what
 * isn't the board's is left to it, and a profile lookup is answered by both.
 */
export function makeFeedbackNet({ fb, liveRepo, did, under = null }) {
  const byDid = new Map(fb.people.map((p) => [p.did, p]))
  const byHandle = new Map(fb.people.map((p) => [lower(p.handle), p]))
  const find = (actor) => byDid.get(actor) || byHandle.get(lower(actor)) || null
  const rowsOf = (repoDid, collection) => (repoDid === did ? liveRepo.list(collection) : fb.repos[repoDid]?.[collection] || [])
  const everyone = () => [...new Set([did, ...Object.keys(fb.repos)])]
  const profileView = (p) => ({ did: p.did, handle: p.handle, displayName: p.displayName || undefined, followersCount: 0, followsCount: 0, postsCount: 0, indexedAt: '2026-01-01T00:00:00.000Z' })

  // The records of `collection` whose `path` names `target`, newest first.
  const linking = (target, collection, path) => {
    const out = []
    for (const repoDid of everyone()) for (const row of rowsOf(repoDid, collection)) if (at(row.value, path) === target) out.push({ did: repoDid, collection, rkey: keyOf(row) })
    return out.sort((a, b) => (a.rkey < b.rkey ? 1 : a.rkey > b.rkey ? -1 : a.did < b.did ? -1 : 1))
  }

  function index(url) {
    const q = url.searchParams
    const target = q.get('target') || ''
    if (url.pathname === '/links') {
      const all = linking(target, q.get('collection') || '', q.get('path') || '')
      const limit = Math.max(1, Math.min(100, Number(q.get('limit')) || 16))
      const from = Number(q.get('cursor')) || 0
      const page = all.slice(from, from + limit)
      return answer({ total: all.length, linking_records: page, cursor: from + limit < all.length ? String(from + limit) : null })
    }
    if (url.pathname === '/links/all') {
      const links = {}
      for (const [collection, path] of [
        [USERINPUT.upvote, '.subject.uri'],
        [USERINPUT.reply, '.subject.uri'],
        [USERINPUT.discussion, '.space.uri'],
      ]) {
        const rows = linking(target, collection, path)
        if (rows.length) links[collection] = { [path]: { records: rows.length, distinct_dids: new Set(rows.map((r) => r.did)).size } }
      }
      return answer({ links })
    }
    return answer({ error: 'NotFound' }, 404)
  }

  function record(q, { failing = null } = {}) {
    const repoDid = q.get('repo')
    const collection = q.get('collection')
    const rkey = q.get('rkey')
    if (failing && repoDid === failing) return answer({ error: 'UpstreamFailure', message: 'The cache could not reach that host (preview --feedback partial)' }, 502)
    const row = rowsOf(repoDid, collection).find((r) => keyOf(r) === rkey)
    return row ? answer({ uri: row.uri, cid: row.cid, value: row.value }) : answer({ error: 'RecordNotFound', message: `Could not locate record: at://${repoDid}/${collection}/${rkey}` }, 400)
  }

  function list(q) {
    const repoDid = q.get('repo')
    if (!byDid.has(repoDid)) return answer({ error: 'InvalidRequest', message: `Could not find repo: ${repoDid}` }, 400)
    const limit = Math.max(1, Math.min(100, Number(q.get('limit')) || 50))
    const cursor = q.get('cursor')
    const sorted = [...rowsOf(repoDid, q.get('collection'))].sort((a, b) => (keyOf(a) < keyOf(b) ? 1 : -1))
    const from = cursor ? sorted.filter((r) => keyOf(r) < cursor) : sorted
    const page = from.slice(0, limit)
    return answer({ records: page.map((r) => ({ uri: r.uri, cid: r.cid, value: r.value })), ...(from.length > limit ? { cursor: keyOf(page[page.length - 1]) } : {}) })
  }

  // A profile lookup, merged with what the run's other people answer.
  function profiles(url, resourceType) {
    const mine = url.searchParams.getAll('actors').map(find).filter(Boolean).map(profileView)
    let theirs = []
    try {
      theirs = JSON.parse(under?.handle(url, resourceType)?.body || '{}').profiles || []
    } catch {}
    return answer({ profiles: [...mine, ...theirs.filter((p) => !byDid.has(p.did))] })
  }

  /** A response for `url`, or null to let the harness's other fakes answer. */
  function handle(url, resourceType) {
    if (resourceType === 'image' || resourceType === 'stylesheet' || resourceType === 'font') return under?.handle(url, resourceType) || null
    const xrpc = url.pathname.startsWith('/xrpc/') ? url.pathname.slice('/xrpc/'.length) : null
    if (url.host === INDEX_HOST) return index(url)
    if (url.host === CACHE_HOST && xrpc === 'com.atproto.repo.getRecord') return record(url.searchParams, { failing: fb.mode === 'partial' ? fb.people.find((p) => p.key === 'kofi')?.did : null })
    if (url.host === PDS_HOST && xrpc) {
      if (fb.mode === 'error') return answer({ error: 'InternalServerError', message: 'The host did not answer (preview --feedback error)' }, 502)
      if (xrpc === 'com.atproto.repo.getRecord') return record(url.searchParams)
      if (xrpc === 'com.atproto.repo.listRecords') return list(url.searchParams)
      return answer({ error: 'MethodNotImplemented', message: 'Method Not Implemented' }, 501)
    }
    if (url.host === PLC_HOST) {
      const id = decodeURIComponent(url.pathname.slice(1))
      // The sample account's own repo is on its own host, whatever the run.
      if (id === did && !under) return answer(didDoc({ did, handle: fb.owner.did === did ? fb.owner.handle : 'preview.test' }, OWN_PDS))
      const p = byDid.get(id)
      if (p) return answer(didDoc(p, FEEDBACK_PDS))
    }
    if (url.host === APPVIEW_HOST && xrpc === 'app.bsky.actor.getProfiles') return profiles(url, resourceType)
    if (url.host === APPVIEW_HOST && xrpc === 'app.bsky.actor.getProfile') {
      const p = find(url.searchParams.get('actor') || '')
      if (p) return answer(profileView(p))
    }
    if (url.host === APPVIEW_HOST && xrpc === 'com.atproto.identity.resolveHandle') {
      const p = byHandle.get(lower(url.searchParams.get('handle')))
      if (p) return answer({ did: p.did })
    }
    if (url.host === PDS_HOST && url.pathname === '/.well-known/oauth-protected-resource') return answer({ resource: FEEDBACK_PDS, authorization_servers: ['https://bsky.social'] })
    return under?.handle(url, resourceType) || null
  }

  return { handle, held: (url, resourceType) => !!under?.held(url, resourceType), find: (actor) => find(actor) || under?.find(actor) || null }
}
