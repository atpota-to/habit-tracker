// Search and commands (pure; spec §6 "Search and commands", D-49, P24): what
// the palette lists, how a search ranks it, and its words. Every item is
// data: a title, the group it sits in, what its mark is and a `run`
// descriptor the app's runner turns into a call (app/commands.js), so this
// file opens nothing and imports no path. scripts/check-palette.mjs asserts
// it.
//
//   paletteItems(input)            every item there is, for this account and page
//   paletteHome(items)             the groups shown before anything is typed
//   searchPalette(items, query)    the groups a search shows, best first
//   paletteGroups(items, query, people)   what is shown for what is typed
//   isPeopleQuery, peopleOffer, peopleGroup   finding people: only when asked
//   flatten(groups)                the options in order, for the arrow keys
//   statusWords(groups, query)     what a reader hears: "6 results", "Nothing matches “x”."
//   PALETTE_WORDS, GROUP_LABELS
//
// An item:
//   { id, group, title, subtitle?, keywords?, glyph, keys?, then?, run,
//     home?: 'page' | 'start' | 'go' | 'make',   where it sits before a search
//                         (On this page, Suggested, Go to, Make something),
//                         which is not its group: "Log Run" is in Log
//     quiet?: true,       only ever found by a search, and ranked under its peers
//     verbs?: [...] }     found only when the search names one of these words
//                         ("edit run", "history run": never by "run" alone)
//
// `glyph` is one of { tracker } (its emoji on its colour), { nav: 'home' }
// (a place's icon), { icon: 'plus' } (ui/icons.jsx) or { person } (a face).
//
// `run` is one of
//   { go: path, state? }                       a page
//   { overlay: 'log', uri? }                   the log sheet (no uri: its picker)
//   { overlay: 'library', uri }                a book or a film
//   { overlay: 'newArea' | 'newBoard' | 'shortcuts' | 'accounts' | 'feedback' }
//   { clock: 'start' | 'stop', uri }           a time tracker's clock
//   { theme: 'light' | 'dark' | 'system' }
//   { profile: did, hint }                     someone's profile
//   { people: 'mira' }                         search people for these words
//                                              (the palette's own: it stays open)
//
// Nothing here deletes, archives or signs out: those stay on their pages,
// behind their own confirmations.
//
// What is searched is only what this device already holds (your trackers,
// areas, check-ins, boards, challenges and groups). People on Bluesky are
// the one search that leaves the device, and only when asked for (People,
// below).

import { substrateOf } from '../constants/kinds.js'
import { refusalFor } from './trackerPageLog.js'
import { LIBRARY_WORDS, libraryOf } from './library.js'
import { areaFolders } from './areas.js'
import { boardName, liveBoards } from './dashboard.js'
import { PALETTE_BUTTON, PALETTE_NAME, goKeysFor } from './shortcuts.js'
import { NAMELESS_CIRCLE, kindTitle, newGroupLabel } from './groupKind.js'
import { fold, tokensOf, wordsOf } from './searchText.js'

export { tokensOf }

export const PALETTE_WORDS = Object.freeze({
  title: PALETTE_NAME,
  placeholder: 'Search, or type what to do',
  button: PALETTE_BUTTON,
  close: 'Close',
  peopleHint: 'Type a name or a handle.',
  offline: 'Searching for people needs a connection.',
  searching: 'Searching…',
  failed: 'Couldn’t search just now.',
  retry: 'Try again',
  hints: Object.freeze({ move: 'Move', open: 'Open', close: 'Close' }),
})

/** The groups a search files things under, in the order a tie is broken by. */
export const GROUP_ORDER = Object.freeze(['trackers', 'log', 'checkins', 'areas', 'boards', 'challenges', 'groups', 'make', 'go', 'actions', 'people'])

export const GROUP_LABELS = Object.freeze({
  page: 'On this page',
  start: 'Suggested',
  trackers: 'Trackers',
  log: 'Log',
  checkins: 'Check-ins',
  areas: 'Areas',
  boards: 'Boards',
  challenges: 'Challenges',
  groups: 'Groups and circles',
  make: 'Make something',
  go: 'Go to',
  actions: 'Actions',
  people: 'People',
})

/** How many of a group a search shows; a longer search narrows to the rest. */
const CAPS = Object.freeze({ trackers: 6, log: 4, make: 6, go: 5, people: 5 })
const CAP = 4

const nameOf = (t) => String(t?.value?.name || '').trim() || 'Untitled tracker'
const isLive = (t) => !!t?.uri && !t.value?.archivedAt

/* ==========================================================================
   Items
   ========================================================================== */

/** The places: Go to's rows, in order. `key` names one of the app's paths. */
const PLACES = Object.freeze([
  { key: 'home', title: 'Home', nav: 'home', home: true },
  { key: 'trackers', title: 'Trackers', nav: 'trackers', home: true, keywords: 'board tiles' },
  { key: 'friends', title: 'Friends', nav: 'friends', home: true, keywords: 'feed following discover people' },
  { key: 'you', title: 'You', nav: 'you', home: true, keywords: 'profile account level badges' },
  { key: 'checkins', title: 'Check-ins', icon: 'calendar', home: true, keywords: 'reminders schedule' },
  { key: 'groups', title: 'Groups and challenges', icon: 'people', home: true },
  { key: 'notifications', title: 'Notifications', icon: 'bell', home: true, keywords: 'inbox' },
  { key: 'settings', title: 'Settings', icon: 'sliders', home: true, keywords: 'preferences options' },
  { key: 'list', title: 'Trackers as a list', nav: 'trackers', keywords: 'archived search' },
  { key: 'areas', title: 'Areas', nav: 'trackers', keywords: 'folders trackers by area' },
  // Trackers' third view (D-51), found as the list is: it has no key.
  { key: 'insights', title: 'Insights', icon: 'trend', keywords: 'trends charts stats analytics changed week trackers' },
  // The challenges the app hosts (D-81).
  { key: 'community', title: 'Community challenges', icon: 'trophy', keywords: 'everyone public join event' },
  { key: 'achievements', title: 'Achievements', icon: 'star', keywords: 'badges level xp' },
  { key: 'leaderboard', title: 'Leaderboard', icon: 'trophy', keywords: 'levels ranking' },
  { key: 'editProfile', title: 'Edit profile', icon: 'pencil', keywords: 'name bio avatar picture banner' },
  { key: 'invites', title: 'Invite friends', icon: 'invite', keywords: 'referral link share' },
  { key: 'feedback', title: 'Feedback', icon: 'bubble', keywords: 'bug report problem idea suggestion request question vote roadmap' },
  { key: 'updates', title: 'Updates', icon: 'news', keywords: 'what’s new changelog news announcements features release' },
  { key: 'spaces', title: 'Private spaces', icon: 'lock', needs: 'spaces', keywords: 'privacy' },
  { key: 'blocked', title: 'Blocked accounts', icon: 'block', keywords: 'blocks' },
  { key: 'privacy', title: 'Privacy policy', icon: 'noteDoc', keywords: 'legal data' },
  { key: 'terms', title: 'Terms', icon: 'noteDoc', keywords: 'legal conditions' },
  { key: 'contact', title: 'Contact', icon: 'bubble', keywords: 'help support email' },
  { key: 'deleteAccount', title: 'Delete account', icon: 'alert', keywords: 'remove data' },
])

const THEMES = Object.freeze([
  { value: 'light', title: 'Use the light theme', keywords: 'appearance day' },
  { value: 'dark', title: 'Use the dark theme', keywords: 'appearance night' },
  { value: 'system', title: 'Match the device’s theme', keywords: 'appearance system automatic light dark' },
])

/** A time tracker's clock: stop where it runs, start elsewhere. Kept in Log. */
function clockItem(tracker, running) {
  const name = nameOf(tracker)
  const here = running?.trackerUri === tracker.uri
  return here
    ? { group: 'log', id: `clock:${tracker.uri}`, title: `Stop the clock on ${name}`, glyph: { tracker }, keywords: 'timer stop', run: { clock: 'stop', uri: tracker.uri } }
    : { group: 'log', id: `clock:${tracker.uri}`, title: `Start the clock on ${name}`, glyph: { tracker }, keywords: 'timer start', run: { clock: 'start', uri: tracker.uri } }
}

/** Can this time tracker's clock be pressed: live and within the free limit, or the one running (which can always be stopped, D-43)? */
const hasClock = (t, running) => substrateOf(t) === 'time' && (running?.trackerUri === t.uri || (isLive(t) && !t.overLimit))

/** What logging a tracker from the palette is, or null when it takes no log by hand. */
function logItem(tracker) {
  const name = nameOf(tracker)
  const library = libraryOf(tracker)
  // Books, Films (D-31) and Coffee (D-82) keep another app's record, through their own sheet.
  if (library && isLive(tracker) && !tracker.overLimit) {
    const title = LIBRARY_WORDS[library].addTo(name)
    return { group: 'log', id: `log:${tracker.uri}`, title, glyph: { tracker }, keywords: 'log add', run: { overlay: 'library', uri: tracker.uri } }
  }
  if (refusalFor(tracker)) return null
  return { group: 'log', id: `log:${tracker.uri}`, title: `Log ${name}`, glyph: { tracker }, keywords: 'add entry', run: { overlay: 'log', uri: tracker.uri } }
}

const editItem = (t, paths) => ({ group: 'trackers', id: `edit:${t.uri}`, title: `Edit ${nameOf(t)}`, keywords: 'settings', glyph: { tracker: t }, quiet: true, verbs: ['edit', 'settings'], run: { go: paths.tracker(t.uri, 'edit') } })
const historyItem = (t, paths) => ({ group: 'trackers', id: `history:${t.uri}`, title: `History of ${nameOf(t)}`, glyph: { tracker: t }, quiet: true, verbs: ['history'], run: { go: paths.tracker(t.uri, 'history') } })

/**
 * Every item, for this account on this page, each in the group a search
 * files it under. `home` says where one sits before a search, which is its
 * own question: "Log Run" is in Log, and On this page while Run's page is
 * the one open.
 *
 * input:
 *   trackers        the store's trackers (yours)
 *   running         the running clock, or null ({ trackerUri })
 *   folders, did    the store's folders and your DID (areas are your public folders)
 *   checkins        [{ id, name }], in your order
 *   next            the check-in Start would open now ({ checkin: { id }, name, text }), or null
 *   challenges      utils/friendsGroups.js#challengeEntries' rows
 *   dashboards      the store's boards
 *   groups          [{ key, name, kind }]: your Atmosphere Groups and circles
 *   kinds           New tracker's kinds ([{ id, title, sub }], utils/trackerForm.js)
 *   page            { path, tracker? }: where the palette was opened, and the
 *                   tracker of yours whose page that is
 *   theme           the theme chosen now ('system' | 'light' | 'dark')
 *   can             { spaces, groups, ownGroups }: what works for this account here
 *                   (`groups` a circle, `ownGroups` an Atmosphere Group too)
 *   paths           the app's paths (app/commands.js#PALETTE_PATHS): named
 *                   strings, and builders for a record's page
 */
export function paletteItems({
  trackers = [],
  running = null,
  folders = [],
  did = null,
  checkins = [],
  next = null,
  challenges = [],
  dashboards = [],
  groups = [],
  kinds = [],
  page = null,
  theme = 'system',
  can = {},
  paths,
} = {}) {
  const items = []
  const all = (trackers || []).filter((t) => t?.uri)
  const live = all.filter(isLive)
  const here = page?.path || ''
  const own = (page?.tracker && all.find((t) => t.uri === page.tracker)) || null
  const clocked = (running?.trackerUri && all.find((t) => t.uri === running.trackerUri)) || null
  const nextId = next?.checkin?.id || null
  const startItem = (id, name, text) => ({ group: 'checkins', id: `checkin:start:${id}`, title: `Start the ${name}`, subtitle: text || '', glyph: { icon: 'play' }, run: { go: paths.checkin(id) } })

  /* ---- on this page: a tracker of yours (its keys are the page's, spec §8) ---- */
  if (own) {
    const log = logItem(own)
    if (log) items.push({ ...log, home: 'page', keys: ['L'] })
    if (hasClock(own, running)) items.push({ ...clockItem(own, running), home: 'page' })
    items.push({ ...historyItem(own, paths), glyph: { icon: 'calendar' }, home: 'page', keys: ['H'] })
    items.push({ ...editItem(own, paths), glyph: { icon: 'pencil' }, home: 'page', keys: ['E'] })
  }

  /* ---- suggested: what is most likely wanted now ---- */
  if (nextId) items.push({ ...startItem(nextId, next.name, next.text), home: 'start' })
  if (clocked && clocked !== own) items.push({ ...clockItem(clocked, running), home: 'start' })
  // L logs the page's tracker on a tracker's page, and opens the picker everywhere else.
  items.push({ group: 'actions', id: 'do:log', title: 'Log something', glyph: { icon: 'plus' }, keywords: 'add entry record', ...(own ? null : { keys: ['L'] }), home: 'start', run: { overlay: 'log' } })

  /* ---- your trackers ---- */
  for (const t of live) {
    items.push({ group: 'trackers', id: `tracker:${t.uri}`, title: nameOf(t), keywords: t.value?.description || '', glyph: { tracker: t }, run: { go: paths.tracker(t.uri) } })
    if (t !== own) items.push(editItem(t, paths), historyItem(t, paths))
  }
  for (const t of all) {
    if (isLive(t)) continue
    items.push({ group: 'trackers', id: `tracker:${t.uri}`, title: nameOf(t), subtitle: 'Archived', keywords: t.value?.description || '', glyph: { tracker: t }, quiet: true, run: { go: paths.tracker(t.uri) } })
  }

  /* ---- log ---- */
  for (const t of live) {
    if (t === own) continue
    const log = logItem(t)
    if (log) items.push(log)
    if (t !== clocked && hasClock(t, running)) items.push(clockItem(t, running))
  }

  /* ---- check-ins ---- */
  for (const c of checkins || []) {
    if (!c?.id) continue
    const name = `${c.name || 'Your'} check-in`
    items.push({ group: 'checkins', id: `checkin:edit:${c.id}`, title: `Edit the ${name}`, glyph: { icon: 'calendar' }, keywords: 'settings schedule reminders trackers', run: { go: paths.checkinSetup(c.id) } })
  }

  /* ---- areas ---- */
  for (const f of areaFolders(folders, { did })) {
    const path = paths.area(f)
    if (!path) continue
    items.push({ group: 'areas', id: `area:${f.uri}`, title: String(f.value?.name || '').trim() || 'Untitled area', keywords: `area ${f.value?.description || ''}`, glyph: { icon: 'folder' }, run: { go: path } })
  }

  /* ---- boards ---- */
  for (const d of liveBoards(dashboards)) {
    items.push({ group: 'boards', id: `board:${d.uri}`, title: boardName(d), keywords: 'board dashboard charts', glyph: { nav: 'trackers' }, run: { go: paths.board(d.rkey) } })
  }

  /* ---- challenges ---- */
  for (const c of challenges || []) {
    if (!c?.uri) continue
    items.push({
      group: 'challenges',
      id: `challenge:${c.uri}`,
      title: c.name || 'Challenge',
      subtitle: c.lifecycle === 'ended' ? 'Ended' : c.lifecycle === 'upcoming' ? 'Not started yet' : '',
      keywords: 'challenge',
      glyph: { icon: 'flag' },
      run: { go: paths.challenge(c.uri) },
    })
  }

  /* ---- groups ---- */
  for (const g of groups || []) {
    if (!g?.key) continue
    items.push({ group: 'groups', id: `group:${g.key}`, title: g.name || NAMELESS_CIRCLE, subtitle: kindTitle(g.kind), keywords: 'group circle', glyph: { icon: 'people' }, run: { go: paths.group(g.key) } })
  }

  /* ---- make something ---- */
  const make = (id, title, keywords, run, keys) => items.push({ group: 'make', id: `make:${id}`, title, keywords, glyph: { icon: 'plus' }, ...(keys ? { keys } : null), home: 'make', run })
  make('tracker', 'New tracker', 'create add habit goal', { go: paths.newTracker }, ['N'])
  make('checkin', 'New check-in', 'create add routine', { go: paths.checkinSetup('new') })
  make('challenge', 'Start something together', 'new challenge create compete friends', { go: paths.newChallenge })
  if (can.groups) make('group', newGroupLabel(can.ownGroups), 'create private space group circle', { go: paths.newGroup })
  make('area', 'New area', 'create folder', { overlay: 'newArea' })
  make('board', 'New board', 'create dashboard charts', { overlay: 'newBoard' })
  for (const k of kinds || []) {
    if (!k?.id) continue
    items.push({ group: 'make', id: `make:tracker:${k.id}`, title: `New tracker: ${k.title}`, subtitle: k.sub || '', glyph: { icon: 'plus' }, quiet: true, run: { go: paths.newTrackerKind(k.id) } })
  }

  /* ---- go to ---- */
  for (const p of PLACES) {
    if (p.needs && !can[p.needs]) continue
    const path = paths[p.key]
    if (!path) continue
    const keys = goKeysFor(p.key)
    items.push({
      group: 'go',
      id: `go:${p.key}`,
      title: p.title,
      keywords: p.keywords || '',
      glyph: p.nav ? { nav: p.nav } : { icon: p.icon },
      ...(keys ? { keys, then: true } : null),
      // The page you are on isn't offered as somewhere to go before a search.
      ...(p.home && path !== here ? { home: 'go' } : null),
      run: { go: path },
    })
  }

  /* ---- actions ---- */
  for (const t of THEMES) {
    if (t.value === theme) continue
    items.push({ group: 'actions', id: `do:theme:${t.value}`, title: t.title, keywords: `theme ${t.keywords}`, glyph: { icon: 'contrast' }, run: { theme: t.value } })
  }
  items.push({ group: 'actions', id: 'do:shortcuts', title: 'Keyboard shortcuts', keywords: 'keys help hotkeys', glyph: { icon: 'keyboard' }, keys: ['?'], run: { overlay: 'shortcuts' } })
  items.push({ group: 'actions', id: 'do:accounts', title: 'Switch account', keywords: 'accounts add another sign in', glyph: { nav: 'you' }, run: { overlay: 'accounts' } })
  // The feedback board's form (D-61), from anywhere.
  items.push({ group: 'actions', id: 'do:feedback', title: 'Send feedback', keywords: 'bug report problem idea suggestion request question', glyph: { icon: 'bubble' }, run: { overlay: 'feedback' } })

  return items
}

/* ==========================================================================
   Before a search
   ========================================================================== */

// What can be made comes before the places: the sidebar and the tab bar
// already list the places, and nothing else lists everything that can be made.
const HOME_GROUPS = Object.freeze(['page', 'start', 'make', 'go'])

/** The groups shown before anything is typed: `[{ id, label, items }]`, empty groups left out. */
export function paletteHome(items = []) {
  return HOME_GROUPS.map((id) => ({ id, label: GROUP_LABELS[id], items: items.filter((it) => it.home === id) })).filter((g) => g.items.length)
}

/* ==========================================================================
   A search
   ========================================================================== */

/**
 * How well an item answers a search, 0 for not at all. Every word of the
 * search must be somewhere in the item (its title, then its keywords and
 * subtitle); the title counts for more than the rest, the start of a word
 * for more than its middle, and a title that begins with the whole search
 * for most.
 */
export function scoreItem(item, tokens, whole = tokens.join(' ')) {
  if (!tokens.length) return 0
  const title = fold(item.title)
  const rest = fold(`${item.keywords || ''} ${item.subtitle || ''}`)
  if (item.verbs && !tokens.some((t) => t.length >= 2 && item.verbs.some((v) => v.startsWith(t)))) return 0
  const words = wordsOf(title)
  let starts = 0
  let inTitle = 0
  for (const t of tokens) {
    if (words.some((w) => w.startsWith(t))) {
      starts++
      inTitle++
    } else if (title.includes(t)) inTitle++
    else if (!rest.includes(t)) return 0
  }
  let score = 1
  if (title.startsWith(whole)) score = 5
  else if (starts === tokens.length) score = 4
  else if (inTitle === tokens.length) score = 3
  else if (inTitle > 0) score = 2
  return item.quiet ? score - 0.5 : score
}

/**
 * The groups a search shows: `[{ id, label, items, more }]`, the group
 * holding the best answer first (ties in GROUP_ORDER), each item best first
 * (ties in the order they were listed), each group cut to its cap with
 * `more` the number left out. An empty search is paletteHome's to answer.
 */
export function searchPalette(items = [], query = '') {
  const tokens = tokensOf(query)
  if (!tokens.length) return []
  const whole = tokens.join(' ')
  const byGroup = new Map()
  items.forEach((item, i) => {
    const score = scoreItem(item, tokens, whole)
    if (score <= 0) return
    if (!byGroup.has(item.group)) byGroup.set(item.group, [])
    byGroup.get(item.group).push({ item, score, i })
  })
  const groups = []
  for (const [id, found] of byGroup) {
    found.sort((a, b) => b.score - a.score || a.i - b.i)
    const cap = CAPS[id] ?? CAP
    groups.push({ id, label: GROUP_LABELS[id] || id, best: found[0].score, items: found.slice(0, cap).map((f) => f.item), more: Math.max(0, found.length - cap) })
  }
  groups.sort((a, b) => b.best - a.best || GROUP_ORDER.indexOf(a.id) - GROUP_ORDER.indexOf(b.id))
  return groups.map(({ best: _best, ...g }) => g)
}

/* ==========================================================================
   People
   ========================================================================== */

// Finding people is the one search that leaves the device (bskyService.js's,
// as Friends' Find people), so it runs only when asked for: a search
// that begins with @, or the last row of any other search, "Find “mira” on
// Bluesky", which turns the search into one. What is typed to find a
// tracker or a command is never sent anywhere.

/** People are searched from this many characters on (hooks/useActorSearch.js). */
export const PEOPLE_MIN = 2

/** Is this a search for people: one that begins with @? */
export function isPeopleQuery(query) {
  return /^\s*@/.test(String(query || ''))
}

/** The name or handle a people search asks for: "@mira " → "mira". */
export function peopleQuery(query) {
  return String(query || '')
    .trim()
    .replace(/^@+/, '')
    .trim()
}

/**
 * The row that ends an ordinary search, offering to look for people by the
 * same words: its own group, `{ id: 'people', label, items: [one], more: 0 }`,
 * or null under PEOPLE_MIN characters. Its run is `{ people: q }`: the
 * palette becomes the search "@q" and stays open.
 */
export function peopleOffer(query) {
  if (isPeopleQuery(query)) return null
  const q = String(query || '').trim()
  if (q.length < PEOPLE_MIN) return null
  return {
    id: 'people',
    label: GROUP_LABELS.people,
    more: 0,
    items: [{ id: 'people:find', group: 'people', title: `Find “${q}” on Bluesky`, glyph: { icon: 'search' }, run: { people: q } }],
  }
}

/**
 * The People group for a people search ("@mira"): `{ id: 'people', label,
 * items, more, note, retry }`. `note` is the line in the rows' place when
 * there are none: what to type, searching, offline, that it failed (with
 * `retry: true`: a search that failed is never "no one", rule 9), or that no
 * one matches.
 */
export function peopleGroup({ query = '', results = [], loading = false, failed = false, settled = false, online = true } = {}) {
  const q = peopleQuery(query)
  const base = { id: 'people', label: GROUP_LABELS.people, items: [], more: 0, note: '', retry: false }
  if (q.length < PEOPLE_MIN) return { ...base, note: PALETTE_WORDS.peopleHint }
  if (!online) return { ...base, note: PALETTE_WORDS.offline }
  if (failed) return { ...base, note: PALETTE_WORDS.failed, retry: true }
  const items = (results || []).slice(0, CAPS.people).map((p) => ({
    id: `person:${p.did}`,
    group: 'people',
    title: p.displayName || `@${p.handle}`,
    subtitle: p.displayName && p.handle ? `@${p.handle}` : '',
    glyph: { person: p },
    run: { profile: p.did, hint: { handle: p.handle, displayName: p.displayName, avatar: p.avatar } },
  }))
  if (items.length) return { ...base, items }
  if (loading || !settled) return { ...base, note: PALETTE_WORDS.searching }
  return { ...base, note: `No one on Bluesky matches “${q}”.` }
}

/**
 * What the palette shows for what is typed: the home groups for nothing, the
 * People group alone for a people search, else the search's groups with the
 * offer to find people last. `people` is useActorSearch's answer and the
 * connection: { results, loading, failed, settled, online }.
 */
export function paletteGroups(items, query, people = {}) {
  const q = String(query || '')
  if (!q.trim()) return paletteHome(items)
  if (isPeopleQuery(q)) return [peopleGroup({ query: q, ...people })]
  const offer = peopleOffer(q)
  return offer ? [...searchPalette(items, q), offer] : searchPalette(items, q)
}

/* ==========================================================================
   The list as the keys walk it
   ========================================================================== */

/** The options in the order they are drawn. */
export function flatten(groups = []) {
  return groups.flatMap((g) => g.items || [])
}

/** The option the arrow keys land on: `delta` 1 or -1 from `index`, wrapping; 'first' and 'last' jump. */
export function moveIndex(index, delta, count) {
  if (count <= 0) return -1
  if (delta === 'first') return 0
  if (delta === 'last') return count - 1
  if (index < 0) return delta > 0 ? 0 : count - 1
  return (index + delta + count) % count
}

/**
 * Did a search find nothing of your own, so that the offer to look for
 * people is all the list holds? The palette then says so above it, rather
 * than let one row stand for an answer.
 */
export function onlyTheOffer(groups = [], query = '') {
  const q = String(query || '').trim()
  if (!q || isPeopleQuery(q)) return false
  const listed = groups.filter((g) => g.items?.length)
  return listed.length > 0 && listed.every((g) => g.id === 'people')
}

/**
 * The words shown when a search finds nothing of your own. "Of yours": a
 * person on Bluesky may still match, which only a search for people says.
 */
export function emptyWords(query = '') {
  return `Nothing of yours matches “${String(query || '').trim()}”.`
}

/**
 * What a reader hears as the list changes: "6 results", "1 result", a
 * group's own note (a people search still looking, failed, or finding no
 * one), or that nothing of yours matches. Empty before a search: the groups
 * speak for themselves.
 */
export function statusWords(groups = [], query = '') {
  const q = String(query || '').trim()
  if (!q) return ''
  if (onlyTheOffer(groups, q)) return emptyWords(q)
  const n = flatten(groups).length
  if (n) return `${n} ${n === 1 ? 'result' : 'results'}`
  const note = groups.find((g) => g.note)?.note
  if (note) return note
  return emptyWords(q)
}
