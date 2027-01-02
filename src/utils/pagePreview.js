// Link previews of the app's own addresses (D-44, docs/OG.md): which card a
// pasted address gets, and what that card says. Pure: nothing here reads a
// network, a store or the DOM, and `now` is always an argument
// (scripts/check-sharing.mjs).
//
//   previewTarget(path)        an address → what to look up for it
//   homeCard() … groupCard()   the looked-up public records → a card
//   inviteCard() …             an invite's (D-78): who is inviting, and to what
//   shareCard(params)          a post's card, or an old /s link's: its params → a card
//
// A card is plain words and numbers, no colour but a tracker's own `color`
// (a label id or the owner's hex, as data): `{ kind, meta: { title,
// description }, panel, tiles, layout }`. og/board.js draws it (the Board
// look: an ink panel for who it is, the record as the board's tiles) and
// api/page.js writes `meta` into the page's head.
//
// A preview is a broadcast surface: it travels with the link into feeds and
// chats. So a card says only what the app's own broadcast surfaces say
// (CLAUDE.md "Privacy"): a profile's tiles are friendsProfile.js#trackerTile
// over the AppView's public entries, an entry is
// feedItem.js#feedItemFromRecords (its public columns only), and both go by
// entryOnProfile's rule (D-38). Anything else (a tracker off its owner's
// profile, a record in a space, a group that hasn't asked to be found, an
// address that names nothing) gets the home card.
//
// A card is what was true when it was drawn: a crawler keeps it, so a
// challenge's window is said as dates, never as days left.

import { APP_NAME, APP_TAGLINE, APP_DESCRIPTION } from '../constants/app.js'
import { inputMethodOf } from '../constants/kinds.js'
import { TRACKER_COLLECTIONS as C, TRACKER_SUBSTRATES } from '../services/trackerService.js'
import { readInvitePath } from './inviteLink.js'
import { parseRecordRoute } from './permalinks.js'
import { isSpaceUri } from './spaceUri.js'
import { fromStored } from './scale.js'
import { weekWindow } from './dates.js'
import { goalPhrase, levelChip, trackerTile } from './friendsProfile.js'
import { latestPerDay } from './trackerPage.js'
import { colorIdOf, emojiFor } from './trackerGlyph.js'
import { broadcastItemFields, entryOnProfile, feedEntryText, feedItemFromRecords } from './feedItem.js'
import { decorateOwnItem, itemReading, rowWords } from './friendsFeed.js'
import { itemTracker } from './figureHelpers.js'
import { boardFigure, boardMeasure, boardRows, boardSays, challengeColor, peopleWords, rankRows, saidDay, whatWords } from './groups.js'
import { isWorkout } from './workout.js'
import { COMMUNITY_PATH } from '../constants/community.js'
import { isCommunity } from './community.js'
import { NEWS_PATH, NEWS_PUBLICATION_URI } from '../constants/news.js'
import { NEWS_COPY, excerpt } from './newsEdit.js'
import { FEEDBACK_SPACE_DEFAULTS } from '../constants/feedback.js'
import { FEEDBACK_COPY, boardView, feedbackItems, replyWords, stateLabel, voteWords } from './feedback.js'
import { CONTACT_PATH, PRIVACY_PATH, TERMS_PATH } from '../constants/legalFacts.js'

/* ==========================================================================
   Which card an address gets
   ========================================================================== */

const SUBSTRATE_OF = Object.fromEntries(TRACKER_SUBSTRATES.map((s) => [C[s], s]))

const decode = (seg) => {
  try {
    return decodeURIComponent(seg)
  } catch {
    return null
  }
}

// The public pages whose card needs no read: each one's own heading, and a
// line on what is there. By address.
const PLAIN_PAGES = {
  [PRIVACY_PATH]: { emoji: '📄', title: 'Privacy policy', line: `What ${APP_NAME} keeps, who can see it and which services it uses.` },
  [TERMS_PATH]: { emoji: '📄', title: 'Terms of use', line: `The terms you agree to when you use ${APP_NAME}.` },
  [CONTACT_PATH]: { emoji: '✉️', title: 'Contact', line: `Questions about ${APP_NAME} or your privacy? We’d like to hear from you.` },
  // The challenges the app hosts (D-81). Which they are is on the page.
  [COMMUNITY_PATH]: { emoji: '🏆', title: 'Community challenges', line: `Run by ${APP_NAME}, open to everyone.` },
  '/create-account': { emoji: '👋', title: 'Create an account', line: 'The same account works in Bluesky and other Atmosphere apps.' },
}

// The feedback board's page: app/nav.js#FEEDBACK_PATH, in a file that brings React.
const FEEDBACK = '/feedback'

/**
 * An app address (a path, with or without its query) as what its preview
 * looks up:
 *
 *   { kind: 'home' }                                  the app's own card
 *   { kind: 'profile', actor }                        /profile/:actor[/:tab]
 *   { kind: 'tracker', actor, substrate, collection, rkey }
 *   { kind: 'challenge', actor, rkey }
 *   { kind: 'entry', actor, rkey }                    /activity/:did/:rkey
 *   { kind: 'group', actor }                          /friends/groups?group=<handle or DID>
 *   { kind: 'invite', actor, to }                     /invite/<actor>[/…] (utils/inviteLink.js): `to`
 *                                                     the challenge or group as above, or null for the app
 *   { kind: 'news' }                                  /updates (D-68)
 *   { kind: 'update', rkey }                          /updates/:rkey
 *   { kind: 'feedback' }                              /feedback (D-61)
 *   { kind: 'feedbackItem', actor, rkey }             /feedback/:did/:rkey
 *   { kind: 'plain', page }                           /privacy, /terms, /contact, /create-account,
 *                                                     /community (D-81)
 *
 * `actor` is a DID or a handle, as the address has it. Everything that is
 * not one of these is `home`: a record in a space (never public), a private
 * group (`?group=<space uri>`), an editor, a flow, an address that parses as
 * nothing.
 */
export function previewTarget(address) {
  const home = { kind: 'home' }
  const raw = String(address || '/')
  const [pathname, query = ''] = raw.split('#')[0].split('?')
  const segs = pathname.replace(/^\/+|\/+$/g, '').split('/').filter(Boolean)
  const [first] = segs
  if (!first) return home
  if (first === 'challenge' || first === 'activity') {
    if (segs.length !== 3) return home
    const actor = decode(segs[1])
    const rkey = decode(segs[2])
    if (!actor || !rkey) return home
    return { kind: first === 'challenge' ? 'challenge' : 'entry', actor, rkey }
  }
  if (first === 'invite') {
    const invite = readInvitePath(pathname)
    return invite ? { kind: 'invite', actor: invite.ref, to: invite.to } : home
  }
  if (first === 'friends') {
    if (segs.length !== 2 || segs[1] !== 'groups') return home
    const group = new URLSearchParams(query).get('group')
    if (!group || isSpaceUri(group) || group.includes('/')) return home
    return { kind: 'group', actor: group.replace(/^@/, '') }
  }
  if (`/${first}` === NEWS_PATH) {
    if (segs.length === 1) return { kind: 'news' }
    const rkey = decode(segs[1])
    return segs.length === 2 && rkey && rkey.toLowerCase() !== 'new' ? { kind: 'update', rkey } : home
  }
  if (`/${first}` === FEEDBACK) {
    if (segs.length === 1) return { kind: 'feedback' }
    const actor = decode(segs[1])
    const rkey = decode(segs[2] || '')
    return segs.length === 3 && actor && rkey ? { kind: 'feedbackItem', actor, rkey } : home
  }
  if (segs.length === 1 && Object.hasOwn(PLAIN_PAGES, `/${first}`)) return { kind: 'plain', page: `/${first}` }
  if (first !== 'profile') return home
  const route = parseRecordRoute(pathname)
  if (!route) return home
  if (route.kind === 'profile') return { kind: 'profile', actor: route.actor }
  if (route.kind !== 'record' || route.space) return home
  // A tracker's page and its history; its log sheet and its editor are the owner's.
  if (route.suffix && route.suffix !== 'history') return home
  const substrate = SUBSTRATE_OF[route.nsid]
  if (substrate) return { kind: 'tracker', actor: route.actor, substrate, collection: route.nsid, rkey: route.rkey }
  if (route.nsid === C.challenge) return { kind: 'challenge', actor: route.actor, rkey: route.rkey }
  if (route.nsid === C.entry) return { kind: 'entry', actor: route.actor, rkey: route.rkey }
  // Someone's area opens their profile (D-27).
  if (route.nsid === C.folder) return { kind: 'profile', actor: route.actor }
  return home
}

/** The address a card's page lives at, for `og:url`: the path as asked, less anything but `?group=`. */
export function canonicalPath(address) {
  const raw = String(address || '/')
  const [pathname, query = ''] = raw.split('#')[0].split('?')
  // A rewrite with nothing after `/updates/` or `/feedback/` hands over the slash (vercel.json).
  const path = `/${pathname.replace(/^\/+|\/+$/g, '')}`
  const group = new URLSearchParams(query).get('group')
  return previewTarget(raw).kind === 'group' && group ? `${path}?group=${encodeURIComponent(group)}` : path
}

/* ==========================================================================
   Words
   ========================================================================== */

const clip = (s, n) => {
  const v = String(s || '').replace(/\s+/g, ' ').trim()
  if (v.length <= n) return v
  const head = v.slice(0, n - 1)
  const space = head.lastIndexOf(' ')
  return `${(space > n / 2 ? head.slice(0, space) : head).trimEnd()}…`
}
const cap = (s) => (s ? s[0].toUpperCase() + s.slice(1) : '')
const at = (handle) => (handle ? `@${String(handle).replace(/^@/, '')}` : '')

/** Two letters for a face with no picture: a name's initials, else a handle's first two. */
export function initialsOf(name, handle = '') {
  const words = String(name || '').trim().split(/\s+/).filter((w) => /[\p{L}\p{N}]/u.test(w))
  if (words.length >= 2) return (firstChar(words[0]) + firstChar(words[words.length - 1])).toUpperCase()
  const one = (words[0] || String(handle || '').replace(/^@/, '')).replace(/[^\p{L}\p{N}]/gu, '')
  return [...one].slice(0, 2).join('').toUpperCase() || '?'
}
const firstChar = (w) => [...w.replace(/[^\p{L}\p{N}]/gu, '')][0] || ''

// A day as the card says it, the same for every reader (a crawler has no
// locale): "Saturday 17 October", from a `YYYY-MM-DD` key.
const DAY = new Intl.DateTimeFormat('en-GB', { weekday: 'long', day: 'numeric', month: 'long', timeZone: 'UTC' })
const DAY_MONTH = new Intl.DateTimeFormat('en-GB', { day: 'numeric', month: 'short', timeZone: 'UTC' })
const utcDay = (key) => {
  const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(String(key || ''))
  return m ? new Date(Date.UTC(+m[1], +m[2] - 1, +m[3])) : null
}
export function dayWords(key) {
  const d = utcDay(key)
  return d ? DAY.format(d).replace(',', '') : ''
}

/**
 * A challenge's window as dates: "1 to 30 Nov", "28 Oct to 3 Nov", "Until
 * 30 Nov", "From 1 Nov"; '' with neither.
 */
export function windowWords(v) {
  const start = saidDay(v?.startDate)
  const end = saidDay(v?.endDate)
  const say = (key) => DAY_MONTH.format(utcDay(key))
  if (start && end) {
    if (start === end) return say(start)
    return start.slice(0, 7) === end.slice(0, 7) ? `${Number(start.slice(8, 10))} to ${say(end)}` : `${say(start)} to ${say(end)}`
  }
  if (end) return `Until ${say(end)}`
  if (start) return `From ${say(start)}`
  return ''
}

/** Who a card is about, as its panel and its words read them. */
export function personOf({ profile = null, did = null, handle = null } = {}) {
  const h = String(profile?.handle || handle || '').replace(/^@/, '')
  const name = clip(profile?.displayName || h || 'Someone', 64)
  return {
    did,
    handle: h,
    name,
    bio: clip(profile?.description || '', 200),
    avatar: profile?.avatar || null,
    initials: initialsOf(profile?.displayName, h),
  }
}

/* ==========================================================================
   A tile's drawing
   ========================================================================== */

const LETTER = { Mon: 'M', Tue: 'T', Wed: 'W', Thu: 'T', Fri: 'F', Sat: 'S', Sun: 'S' }

/**
 * The week under a tile, from a tracker's PUBLIC entries (the store's entry
 * shape, `{ value: { date, value } }`): what the board draws for it, as far
 * as anyone can read it.
 *
 *   { kind: 'boxes', days }            a yes or no: 'done' | 'missed' | 'pending' | 'future'
 *   { kind: 'steps', days }            a project: 'done' | 'todo', twelve at most
 *   { kind: 'line', values, min, max } a rating: each day's, null with none;
 *                                      a measurement (a weight, a reading
 *                                      that isn't added up): the week's
 *                                      readings between their own low and
 *                                      high, as the board draws a trend
 *   { kind: 'bars', values, labels, today }
 *                                      everything else: an amount's or a
 *                                      count's day (its record number), a
 *                                      time tracker's minutes, a workout's
 *                                      distance, the entries of a form or
 *                                      a game
 *
 * null for a list (its tile is its latest note). Days still to come are
 * null. `entries` may hold other weeks; only this one's are read.
 */
export function weekChart(row, entries = [], now = new Date()) {
  const v = row?.record || {}
  const substrate = row?.kind || 'number'
  if (substrate === 'list') return null
  if (substrate === 'project') {
    const steps = (Array.isArray(v.milestones) ? v.milestones : []).slice(0, 12)
    return steps.length ? { kind: 'steps', days: steps.map((m) => (m && m.done && !m.trackerUri ? 'done' : 'todo')) } : null
  }
  const win = weekWindow(now, now)
  const byDay = new Map()
  for (const e of entries || []) {
    const d = e?.value?.date
    if (!d) continue
    const list = byDay.get(d) || []
    list.push(e)
    byDay.set(d, list)
  }
  const labels = win.cols.map((c) => LETTER[c.short] || c.short)
  const today = win.cols.findIndex((c) => c.today)
  const method = substrate === 'number' ? inputMethodOf({ substrate, value: v }) || 'value' : null
  const scale = Number(v.scale) || 0
  const real = (list) => list.reduce((n, e) => n + fromStored(Number(e.value?.value) || 0, scale), 0)
  if (method === 'toggle') {
    return {
      kind: 'boxes',
      days: win.cols.map((c) => {
        if (c.future) return 'future'
        const done = real(byDay.get(c.key) || []) >= 1
        return done ? 'done' : c.today ? 'pending' : 'missed'
      }),
    }
  }
  // A workout's week is its distance where anyone may read it (a private or
  // off-profile column never reaches these entries), else its rows.
  const distance = (list) => list.reduce((n, e) => n + (Number((e.value?.fields || []).find((f) => f?.key === 'distance')?.value) || 0), 0)
  const byDistance = substrate === 'dataset' && isWorkout({ substrate, value: v }) && [...byDay.values()].some((list) => distance(list) > 0)
  const values = win.cols.map((c) => {
    if (c.future) return null
    const list = byDay.get(c.key) || []
    if (!list.length) return null
    if (substrate === 'time') return Math.round(list.reduce((n, e) => n + (Number(e.value?.value) || 0), 0) / 60)
    if (byDistance) return distance(list)
    if (substrate !== 'number') return list.length
    return real(list)
  })
  if (method === 'rating') {
    const min = Number.isFinite(Number(v.rating?.min)) ? Number(v.rating.min) : 1
    const max = Number.isFinite(Number(v.rating?.max)) ? Number(v.rating.max) : 5
    return { kind: 'line', values, min, max, labels, today }
  }
  // A measurement, by the board's own rule (boardTiles.js): an amount with
  // no goal that adds its days up or sets one per day. Bars from zero would
  // say nothing of 71.4 against 71.2.
  const g = v.goal
  const summed = (g?.type === 'reach' && ((g.aggregation || 'latest') !== 'latest' || latestPerDay(g))) || g?.type === 'limit'
  if (method === 'value' && !summed && !v.connection) {
    const read = values.filter((x) => x != null)
    if (!read.length) return null
    const low = Math.min(...read)
    const high = Math.max(...read)
    // A flat week sits mid-height; a moving one keeps a margin above and below.
    const margin = high > low ? (high - low) * 0.25 : 1
    return { kind: 'line', values, min: low - margin, max: high + margin, labels, today }
  }
  return { kind: 'bars', values, labels, today }
}

/**
 * One of someone's public trackers as a card's tile: the profile's own tile
 * (friendsProfile.js#trackerTile: `value`, `unit`, `note`, `quote`) with
 * its emoji, its colour and the week's drawing. `row` is a discovery row
 * `{ uri, kind, name, record }`. `known: false` says the entries couldn't be
 * read: the tile then says what the tracker is, never a figure of nothing.
 */
export function previewTile(row, entries = [], now = new Date(), { partial = false, known = true } = {}) {
  const t = trackerTile(row, known ? entries : [], now, { partial })
  const tracker = { uri: row?.uri, substrate: row?.kind, value: row?.record || {} }
  const chart = weekChart(row, known ? entries : [], now)
  return {
    color: colorIdOf(tracker),
    emoji: emojiFor(tracker),
    title: clip(t.title, 40),
    value: t.value == null ? '' : String(t.value),
    unit: t.unit || '',
    note: t.quote ? '' : t.value == null ? clip(t.note, 120) : t.note || '',
    quote: t.quote ? clip(t.quote.text, 160) : '',
    // A week nobody could read is not a week of nothing: only a project's
    // steps, which are in its record, draw without the entries.
    chart: known || chart?.kind === 'steps' ? chart : null,
    // Whether it has anything to show this week (the profile's card leads with these).
    live: t.value != null || !!t.quote,
  }
}

/**
 * The AppView's public entry rows (trackerapp_feed_entries) as the store's
 * entries, by tracker URI, each a form row's PUBLIC columns only (as
 * feedService.enrichEntries and feedItem.js#entriesFromItems make them).
 * `schemaOf(trackerUri)` gives a tracker's `fields[]`.
 */
export function entriesFromRows(rows = [], schemaOf = () => null) {
  const out = {}
  for (const e of rows || []) {
    if (!e?.tracker_uri) continue
    const list = out[e.tracker_uri] || (out[e.tracker_uri] = [])
    list.push({
      rkey: String(e.uri || '').split('/').pop(),
      value: {
        date: e.entry_date,
        value: e.value,
        createdAt: e.created_at || e.indexed_at,
        note: e.note || '',
        title: e.title || '',
        choice: e.choice || '',
        fields: broadcastItemFields(schemaOf(e.tracker_uri), e.fields || e.record?.fields) || undefined,
      },
    })
  }
  return out
}

/* ==========================================================================
   The cards
   ========================================================================== */

// The landing's sample week (utils/landingSample.js draws the same four), so
// the app's own card shows what the app looks like with something in it.
const SAMPLE_TILES = [
  { color: 'brick', emoji: '🏃', title: 'Run', value: '14.1', unit: 'of 20 km', chart: { kind: 'bars', values: [null, null, null, 8, null, 6.1, null], labels: ['M', 'T', 'W', 'T', 'F', 'S', 'S'], today: 6, pending: true } },
  { color: 'slate', emoji: '💧', title: 'Water', value: '5', unit: 'of 8 glasses', chart: { kind: 'ring', value: 5, max: 8 } },
  { color: 'moss', emoji: '🤸', title: 'Stretch', value: '5', unit: 'day streak', chart: { kind: 'boxes', days: ['missed', 'done', 'done', 'done', 'done', 'done', 'pending'] } },
  { color: 'plum', emoji: '🙂', title: 'Mood', value: '3.3', unit: 'average', chart: { kind: 'line', values: [3, 4, 2, 3, 4, 4, null], min: 1, max: 5, today: 6 } },
]

/** The app's own card: the tagline beside a sample week. */
export function homeCard() {
  return {
    kind: 'home',
    meta: { title: APP_NAME, description: APP_DESCRIPTION },
    panel: { headline: APP_TAGLINE },
    layout: 'tiles',
    tiles: SAMPLE_TILES,
  }
}

/**
 * Someone's profile: who they are, and up to four of their public trackers
 * as the tiles their profile shows. `trackers` are discovery rows (public,
 * not archived), `entriesByTracker` their public entries; `level` their
 * AppView level row. With no public tracker, one tile says their bio.
 */
export function profileCard({ person, trackers = [], entriesByTracker = {}, level = null, now = new Date(), partial = false, known = true } = {}) {
  const tiles = (trackers || []).map((row) => previewTile(row, entriesByTracker[row.uri] || [], now, { partial, known }))
  // The ones with something this week first, each group in the profile's order.
  const shown = [...tiles.filter((t) => t.live), ...tiles.filter((t) => !t.live)].slice(0, 4)
  const count = (trackers || []).length
  const description = person.bio || (count ? `${count === 1 ? '1 tracker' : `${count} trackers`} on ${APP_NAME}.` : APP_TAGLINE)
  return {
    kind: 'profile',
    meta: { title: person.handle && person.name !== person.handle ? `${person.name} (${at(person.handle)})` : person.name, description },
    panel: { person, title: person.name, sub: at(person.handle), chip: levelChip(level) },
    layout: shown.length ? 'tiles' : 'words',
    tiles: shown,
    words: shown.length ? null : { text: person.bio || APP_TAGLINE },
  }
}

/**
 * One public tracker, drawn large: its figure this week as its owner's
 * profile says it, its goal in a few words, and the week. `tracker` is the
 * record `{ uri, value }`; `entries` its public entries, `known: false` when
 * they couldn't be read (the tile then says what the tracker is, never a
 * figure of nothing).
 */
export function trackerCard({ tracker, substrate, person, entries = [], known = true, partial = false, now = new Date() } = {}) {
  const row = { uri: tracker.uri, kind: substrate, name: tracker.value?.name, record: tracker.value || {} }
  const tile = previewTile(row, entries, now, { partial, known })
  // A project's steps are its figure already.
  const goal = substrate === 'project' ? '' : goalPhrase(row)
  const about = clip(tracker.value?.description || '', 140)
  const figure = tile.value ? `${tile.value}${tile.unit ? ` ${tile.unit}` : ''}${tile.note ? ` ${tile.note}` : ''}` : ''
  const big = {
    ...tile,
    meta: tile.value && tile.note ? cap(tile.note) : '',
    note: '',
    caption: goal ? `Goal: ${goal}` : '',
    // With no figure to read, what it is about.
    words: tile.value || tile.quote ? '' : about || tile.note || '',
  }
  return {
    kind: 'tracker',
    meta: {
      title: `${tile.title} · ${person.name}`,
      description: [figure ? `${cap(figure)}.` : '', goal ? `Goal: ${goal}.` : '', !figure && about ? about : ''].filter(Boolean).join(' ') || `A tracker on ${APP_NAME}.`,
    },
    panel: { person, title: person.name, sub: at(person.handle) },
    layout: 'one',
    tiles: [big],
  }
}

// A challenge's board rows, ranked, as `{ did, name, handle, current }`.
function rankedStandings(v, standings, names) {
  return rankRows(
    (standings || []).map((r) => {
      const p = names.get(r.participant_did) || {}
      const handle = p.handle || r.participant_handle || ''
      return { did: r.participant_did, name: p.displayName || handle || 'Someone', handle, current: boardFigure(r, v) }
    }),
    v,
  )
}

const LEADERS = 4

/** The DIDs of the few a challenge's card shows (whose names the caller then looks up), in order. */
export function challengeLeaders(challenge, standings) {
  const v = challenge?.value || {}
  if (!Array.isArray(standings) || !boardMeasure(v) || !boardSays(standings, v)) return []
  return rankedStandings(v, standings, new Map()).slice(0, LEADERS).map((r) => r.did).filter(Boolean)
}

/**
 * A public challenge: its name, what wins, who is in and its dates, and the
 * top of its board. `standings` are the leaderboard view's rows (null when
 * it couldn't be read or the view doesn't score this kind), `names` a Map of
 * DID → `{ handle, displayName }`, `people` the exact count of who is in
 * (null unknown).
 */
export function challengeCard({ challenge, standings = null, names = new Map(), people = null } = {}) {
  const v = challenge.value || {}
  const name = clip(v.name || 'A challenge', 60)
  const community = isCommunity(challenge)
  const what = whatWords(v)
  const who = people != null && people > 0 ? peopleWords(people) : ''
  const line = [who, windowWords(v)].filter(Boolean).join(' · ')
  let rows = []
  if (Array.isArray(standings) && standings.length && boardMeasure(v) && boardSays(standings, v)) {
    const ranked = rankedStandings(v, standings, names)
    rows = boardRows(ranked, v)
      .slice(0, LEADERS)
      .map((r, i) => ({ rank: r.rank, name: clip(r.name, 22), initials: initialsOf(ranked[i].name, ranked[i].handle), value: r.value, fraction: r.fraction }))
  }
  return {
    kind: 'challenge',
    meta: { title: `${name} · a ${community ? 'community ' : ''}challenge on ${APP_NAME}`, description: [what, line].filter(Boolean).join('. ') || APP_TAGLINE },
    // With a board, the panel says the rule and who is in; with none, the tile does.
    panel: { eyebrow: community ? 'Community challenge' : 'Challenge', title: name, ...(rows.length ? { sub: what, sub2: line } : {}) },
    layout: rows.length ? 'standings' : 'words',
    color: challengeColor(challenge),
    standings: rows,
    words: rows.length ? null : { emoji: '🏆', text: what, sub: line },
  }
}

/**
 * One public entry (`/activity/:did/:rkey`): who logged it, when, what (the
 * Friends card's words, friendsFeed.js, over its public columns) and its
 * note, and a workout's PUBLIC route. null unless it shows on its owner's
 * profile (entryOnProfile, D-38): the caller then draws the home card.
 */
export function entryCard({ entry, tracker, person } = {}) {
  if (!entry || !tracker || !entryOnProfile(tracker, entry)) return null
  const built = feedItemFromRecords(entry, tracker, { handle: person.handle, displayName: person.name })
  if (!built) return null
  // The tracker's own words for a reading: a counter's target, a rating's labels, a form's columns.
  const item = decorateOwnItem(built, tracker)
  const note = String(item.note || '').trim()
  // The figure and the words under it: a note is its own words alone, a
  // workout its distance with the rest of its row under it, a form's row
  // its public columns, anything else its reading with the category.
  let figure
  let quote
  let caption = ''
  if (item.substrate === 'list') {
    figure = clip(item.choice, 44)
    quote = [item.title, note].filter(Boolean).join(' · ')
    if (!figure && !quote) figure = 'A note'
  } else if (item.entryMode === 'workout') {
    // "10.2 km · 52:10 · 5:07 /km": the first as the figure, the rest under it.
    const [first, ...rest] = feedEntryText(item).split(' · ')
    figure = first
    caption = rest.join(' · ')
    quote = note
  } else if (item.substrate === 'dataset') {
    figure = clip(rowWords(item.fieldSchema || [], item.fields || [], itemTracker(item)) || 'A row', 64)
    quote = note
  } else {
    const reading = itemReading(item)
    figure = clip(item.inputMethod === 'toggle' ? (reading == null ? 'Not done' : 'Done') : reading || feedEntryText(item), 44)
    quote = [item.substrate === 'time' ? item.choice : '', note].filter(Boolean).join(' · ')
  }
  quote = clip(quote, 220)
  const day = dayWords(item.date)
  const t = { uri: tracker.uri, substrate: item.substrate, value: tracker.value || {} }
  const title = clip(tracker.value?.name || 'A tracker', 40)
  return {
    kind: 'entry',
    meta: {
      title: `${title}${figure ? `: ${[figure, caption].filter(Boolean).join(' · ')}` : ''} · ${person.name}`,
      description: [day, clip(quote, 150)].filter(Boolean).join('. ') || `Logged on ${APP_NAME}.`,
    },
    panel: { person, title: person.name, sub: day },
    layout: 'one',
    tiles: [{ color: colorIdOf(t), emoji: emojiFor(t), title, value: figure, unit: '', note: '', caption, quote, chart: null, route: item.route || null }],
  }
}

/**
 * A group that asked to be found (it published an `org.atgrp.declaration`).
 * Its name, its about and its members live in a space only a signed-in
 * account reads, so the card says its handle and nothing more.
 */
export function groupCard({ handle } = {}) {
  const h = String(handle || '').replace(/^@/, '')
  return {
    kind: 'group',
    meta: { title: `${at(h)} · a group on ${APP_NAME}`, description: 'Sign in to see this group.' },
    panel: { eyebrow: 'Group', group: { initials: initialsOf('', h) }, title: at(h), sub: '' },
    layout: 'words',
    words: { emoji: '👥', text: 'Sign in to see this group.', sub: '' },
  }
}

/**
 * The news about the app (D-68): the page of it, and one update. `records`
 * are the addresses a reader of standard.site's records looks for in a page's
 * head, to know that the page and the record are the same thing
 * (og/tags.js).
 */
export const newsCard = () => ({
  kind: 'news',
  meta: { title: NEWS_COPY.title, description: NEWS_COPY.about, records: { publication: NEWS_PUBLICATION_URI } },
  panel: { headline: APP_TAGLINE },
  layout: 'words',
  words: { emoji: '📣', text: NEWS_COPY.title, sub: NEWS_COPY.about },
})
const DAY_YEAR = new Intl.DateTimeFormat('en-GB', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'UTC' })
/** One update (utils/news.js#updateOf). */
export function updateCard(update) {
  const day = DAY_YEAR.format(new Date(update.at))
  const about = excerpt(update)
  return {
    kind: 'update',
    meta: { title: clip(update.title, 150), description: about || day, records: { publication: NEWS_PUBLICATION_URI, document: update.uri } },
    panel: { eyebrow: NEWS_COPY.title, title: day, sub: '' },
    layout: 'words',
    words: { emoji: '📣', text: clip(update.title, 120), sub: clip(about, 90) },
  }
}

/** A public page with no record behind it (`PLAIN_PAGES`): its name, and what is there. */
export function plainCard(page) {
  const { emoji, title, line } = PLAIN_PAGES[page]
  return {
    kind: 'plain',
    meta: { title, description: line },
    panel: { headline: APP_TAGLINE },
    layout: 'words',
    words: { emoji, text: title, sub: line },
  }
}

/* ==========================================================================
   Feedback (D-61)
   ========================================================================== */

const FEEDBACK_ROWS = 4

/**
 * The board's order before any of its feedback is read, as their URIs: what
 * the page's own rules (feedback.js#boardView) leave once the moderators'
 * records and the counts are in, pinned first, then by votes. So only the
 * few a card may show are fetched.
 */
export function feedbackLeaders(uris, { space, counts = {}, moderation } = {}) {
  const unread = (uris || []).map((uri) => ({ uri, value: { space: { uri: space?.uri }, title: uri } }))
  return boardView(feedbackItems({ space, indexed: unread, counts, moderation })).map((i) => i.uri)
}

/**
 * The feedback board: what it is for, and the top of it as anyone sees it
 * (feedback.js#feedbackItems' items, in the board's order, less what a
 * moderator hid and what is finished). `votes: null` is a count that couldn't
 * be read, never a 0. With nothing to show, what the board is for.
 */
export function feedbackCard({ items = [] } = {}) {
  const rows = boardView(items)
    .slice(0, FEEDBACK_ROWS)
    .map((i) => ({
      title: clip(i.title, 90),
      votes: i.votes,
      line: [i.kindLabel, i.status ? stateLabel(i.state) : '', replyWords(i.replies)].filter(Boolean).join(' · '),
    }))
  return {
    kind: 'feedback',
    meta: { title: FEEDBACK_COPY.title, description: FEEDBACK_SPACE_DEFAULTS.description },
    panel: { title: FEEDBACK_COPY.title, sub: FEEDBACK_SPACE_DEFAULTS.description },
    layout: rows.length ? 'feedback' : 'words',
    feedback: rows,
    words: rows.length ? null : { emoji: '💬', text: FEEDBACK_COPY.empty.line, sub: '' },
  }
}

// What a kind looks like. The kinds are the board's own tags, which its owner
// can change: one not named here has the board's.
const KIND_EMOJI = { bug: '🐞', suggestion: '💡', question: '❓' }

/**
 * One piece of feedback, drawn large: what it says, its kind, what a
 * moderator said of it, and how many voted and replied (left out where the
 * count couldn't be read). `item` is feedback.js#feedbackItems' own. null for
 * one a moderator hid: the caller then draws the home card.
 */
export function feedbackItemCard({ item, person } = {}) {
  if (!item || item.hidden) return null
  const day = item.at ? DAY_YEAR.format(new Date(item.at)) : ''
  const body = clip(item.body, 220)
  return {
    kind: 'feedbackItem',
    meta: {
      title: `${clip(item.title, 120)} · ${FEEDBACK_COPY.title}`,
      description: body || `${item.kindLabel || FEEDBACK_COPY.title} from ${person.name}.`,
    },
    panel: { person, eyebrow: FEEDBACK_COPY.title, title: person.name, sub: day },
    layout: 'one',
    tiles: [
      {
        color: 'none',
        emoji: Object.hasOwn(KIND_EMOJI, item.kind || '') ? KIND_EMOJI[item.kind] : '💬',
        title: '',
        meta: [clip(item.kindLabel, 30), item.status ? stateLabel(item.state) : ''].filter(Boolean).join(' · '),
        value: '',
        unit: '',
        words: clip(item.title, 160),
        sub: body,
        foot: [item.votes == null ? '' : voteWords(item.votes), replyWords(item.replies)].filter(Boolean).join(' · '),
        chart: null,
      },
    ],
  }
}

/* ==========================================================================
   An invite's card (D-78)
   ========================================================================== */

const INVITER = 40
// On the card the words stay on one line, so a long name gives way before they do.
const INVITER_LINE = 15

/** An invite to the app: who is asking you, beside a sample week, since what it opens is the app's own front page. */
export function inviteCard({ person } = {}) {
  const words = `${clip(person.name, INVITER)} invited you`
  return {
    kind: 'invite',
    meta: { title: `${words} to ${APP_NAME}`, description: APP_DESCRIPTION },
    panel: { person, title: words, sub: APP_TAGLINE },
    layout: 'tiles',
    tiles: SAMPLE_TILES,
  }
}

/**
 * An invite to a challenge: that challenge's own card, saying who is asking.
 * `person` only for someone who made it or is in it, as its page says to
 * anyone; with nobody to name it is the challenge's card as it is.
 */
export function challengeInviteCard({ card, person = null } = {}) {
  if (!person) return card
  return {
    ...card,
    kind: 'invite',
    meta: { ...card.meta, title: `${clip(person.name, INVITER)} invited you to ${card.panel.title} on ${APP_NAME}` },
    panel: { ...card.panel, person, eyebrow: `${clip(person.name, INVITER_LINE)} invited you to` },
  }
}

/** An invite to a group: its card, as an invitation. It names nobody, since who is in a group isn't public. */
export function groupInviteCard({ card } = {}) {
  const words = 'You’re invited to'
  return { ...card, kind: 'invite', meta: { ...card.meta, title: `${words} ${card.meta.title}` }, panel: { ...card.panel, eyebrow: words } }
}

/* ==========================================================================
   A share link's card (/s, and the thumb on a composed post)
   ========================================================================== */

const KIND = {
  challenge: 'Challenge',
  invite: 'Invitation',
  log: 'Progress',
  goal: 'Goal reached',
  record: 'Personal record',
  streak: 'Streak',
  // A referral's title already says "Join @handle on …", so its label is the
  // kind of card, as an invite's is, not a second "join".
  referral: 'Invitation',
  profile: 'Profile',
}

/**
 * The card for a share link's params (`kind`, `title`, `subtitle`, `value`,
 * `unit`, `handle`, `color`; src/utils/og.js builds them). Everything is
 * display text in the sharer's units already (D-25): the card converts
 * nothing. An unknown kind reads as progress; no kind and no title is the
 * home card. The route is the caller's to bound and draw (api/og.js);
 * `routed` says one is drawn, and only then does the tile wear `color` (the
 * route's tracker's: a label id or a hex, D-37, else grey); with no route
 * it is the plain tile ('none'), whatever `color` says.
 */
export function shareCard(params = {}, { routed = false } = {}) {
  const get = (k) => String(params[k] ?? '').trim()
  const kindKey = get('kind')
  const title = clip(get('title'), 80)
  if (!kindKey && !title) return homeCard()
  const label = kindKey ? (Object.hasOwn(KIND, kindKey) ? KIND[kindKey] : KIND.log) : ''
  const subtitle = clip(get('subtitle'), 120)
  const value = clip(get('value'), 64)
  const unit = clip(get('unit'), 16)
  const handle = clip(get('handle'), 40).replace(/^@/, '')
  const shown = title || APP_TAGLINE
  // Not when the title already names the handle (a referral's "Join @handle"): one fact, one place.
  const showHandle = handle && !shown.toLowerCase().includes(`@${handle.toLowerCase()}`)
  return {
    kind: 'share',
    meta: { title: shown, description: subtitle || APP_TAGLINE },
    panel: { eyebrow: label, title: shown, sub: showHandle ? at(handle) : '' },
    layout: 'one',
    tiles: [
      {
        color: routed ? get('color') || 'grey' : 'none',
        emoji: '',
        title: '',
        value,
        unit,
        note: '',
        quote: '',
        words: value ? '' : subtitle || (title ? APP_TAGLINE : ''),
        caption: value ? subtitle : '',
        chart: null,
        route: null,
      },
    ],
  }
}
