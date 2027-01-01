// AppView reads for challenges (AV; data-map §3.1, §6.11): a public
// challenge's cross-user board, how many people are in it, the open public
// challenges you could join, and the first person you follow who is in one.
//
// The consumer indexes every challenge, participant record and entry; the
// `trackerapp_challenge_leaderboard` view (sql/022) sums each participant's
// entries inside the window and counts the days logged. Like feedService,
// every call degrades to an empty answer, never throws, and says whether the
// AppView actually answered (`answered`), so a screen can tell "nobody has
// logged yet" (it answered, with nothing) from "not on yet" (no AppView
// configured: `answered: false`) and from "couldn't read it just now" (an
// error: `answered: false, failed: true`). The dark state lives here, once,
// rather than in each hook.
//
// A challenge in a space never reaches the AppView (it is off the firehose):
// every call answers as dark for one, and its board comes from the members'
// repos instead (hooks/useGroups).
//
//   loadChallengeStandings(uri)          → { rows, answered, failed }
//   countChallengePeople(uri)            → { count, answered, failed }
//   beginChallengeReads(uri)             those two, and who is on the board,
//                                        begun from a page's address while
//                                        its record is read (headStart.js)
//   loadOpenChallenges({ … })            → { items, answered, failed }
//   firstFollowedIn(uri, dids)           → did | null
//   loadChallengeDays(uri, dids, { … })  → { rows, answered, failed, cut }

import { supabase } from './supabase.js'
import { getProfiles } from './bskyService.js'
import { headStart } from '../utils/headStart.js'
import { isSpaceUri } from '../utils/spaceUri.js'
import { CHALLENGE_SUBSTRATES } from '../utils/challenge.js'

const LEADERBOARD = 'trackerapp_challenge_leaderboard'
const CHALLENGES = 'trackerapp_challenge_records'
const PARTICIPANTS = 'trackerapp_challenge_participant_records'
const ENTRIES = 'trackerapp_entry_records'
const CHALLENGE_COLUMNS = 'uri,did,handle,name,start_date,end_date,visibility,record'
/** A follow list goes in the query string; past this it is read in part. */
export const MAX_IN_LIST = 100

/** Is there an AppView to ask at all? (configured, not deployed: data-map §3.1) */
export const challengeReadsConfigured = () => !!supabase

const dark = (uri) => !supabase || !uri || isSpaceUri(uri)

/**
 * A public challenge's board: the view's rows `[{ participant_did,
 * participant_handle, total, days_logged, rank_by }]` as stored (scaled
 * integers for a number challenge). For a measured template (D-24, sql/025)
 * `total` is a base-unit integer at the dimension's scale (metres at scale
 * 3…): the view converts nothing, and leaves out a participant whose tracker
 * measures something else. Empty while dark or on an error.
 */
export async function loadChallengeStandings(uri, { limit = 200 } = {}) {
  if (dark(uri)) return { rows: [], answered: false, failed: false }
  try {
    const { data, error } = await supabase
      .from(LEADERBOARD)
      .select('participant_did,participant_handle,total,days_logged,rank_by')
      .eq('challenge_uri', uri)
      .limit(limit)
    if (error || !Array.isArray(data)) return { rows: [], answered: false, failed: true }
    return { rows: data, answered: true, failed: false }
  } catch {
    return { rows: [], answered: false, failed: true }
  }
}

/**
 * How many people are in a public challenge: an exact count of its
 * participant records (D14's "214 people", which the board can't say before
 * anyone logs inside the window). `count` is null unless the AppView answered.
 */
export async function countChallengePeople(uri) {
  if (dark(uri)) return { count: null, answered: false, failed: false }
  try {
    const res = await supabase.from(PARTICIPANTS).select('challenge_uri', { count: 'exact', head: true }).eq('challenge_uri', uri)
    const n = Number(res?.count)
    if (res?.error || !Number.isFinite(n)) return { count: null, answered: false, failed: true }
    return { count: Math.max(0, Math.trunc(n)), answered: true, failed: false }
  } catch {
    return { count: null, answered: false, failed: true }
  }
}

/** The names a challenge's two reads are begun and picked up under. */
export const standingsKey = (uri) => `standings ${uri}`
export const peopleKey = (uri) => `people ${uri}`

/**
 * Ask for a public challenge's board and how many are in it, for the page that
 * will draw them (hooks/useChallengeStandings, useChallengePeople). Nothing for
 * one in a space. Returns what lets go of both.
 */
export function beginChallengeReads(uri) {
  if (dark(uri)) return () => {}
  const ends = [
    headStart(standingsKey(uri), async () => {
      const res = await loadChallengeStandings(uri)
      // Who they are is remembered (bskyService.js), so the board finds them there.
      if (res.rows.length) getProfiles(res.rows.map((r) => r.participant_did))
      return res
    }),
    headStart(peopleKey(uri), () => countChallengePeople(uri)),
  ]
  return () => ends.forEach((end) => end())
}

/**
 * Public challenges you could join (D12's "Starting soon", DD5's featured
 * card): the ones still to start first, soonest first, then, while there is
 * room, ones running now (the most recently started first), each with how
 * many have joined (`joined`, an exact count). Left out: `exclude` (yours
 * and the ones you are in), `blocked` (a Set of DIDs: a blocked pair never
 * sees each other), invite-only ones that don't name `viewerDid`, and kinds
 * a challenge can't count (games).
 *
 * Items: `[{ uri, did, handle, value, joined }]`, `value` the record.
 */
export async function loadOpenChallenges({ exclude = [], blocked = null, viewerDid = null, limit = 6, page = 24, now = new Date() } = {}) {
  if (!supabase) return { items: [], answered: false, failed: false }
  try {
    const nowIso = new Date(now).toISOString()
    const skip = new Set((exclude || []).filter(Boolean))
    const open = (rows) =>
      (rows || []).filter((r) => {
        const v = r?.record || {}
        if (!r?.uri || skip.has(r.uri) || (blocked && blocked.has(r.did)) || !CHALLENGE_SUBSTRATES.includes(v.substrate)) return false
        const allow = Array.isArray(v.allowlist) ? v.allowlist : []
        return !allow.length || (!!viewerDid && allow.includes(viewerDid))
      })
    const upcoming = await supabase.from(CHALLENGES).select(CHALLENGE_COLUMNS).eq('visibility', 'public').gt('start_date', nowIso).order('start_date', { ascending: true }).limit(page)
    if (upcoming.error || !Array.isArray(upcoming.data)) return { items: [], answered: false, failed: true }
    let picked = open(upcoming.data).slice(0, limit)
    if (picked.length < limit) {
      const running = await supabase
        .from(CHALLENGES)
        .select(CHALLENGE_COLUMNS)
        .eq('visibility', 'public')
        .lte('start_date', nowIso)
        .gte('end_date', nowIso)
        .order('start_date', { ascending: false })
        .limit(page)
      if (!running.error && Array.isArray(running.data)) {
        const have = new Set(picked.map((r) => r.uri))
        picked = [...picked, ...open(running.data).filter((r) => !have.has(r.uri))].slice(0, limit)
      }
    }
    // An exact count for each (a row fetch would stop at the API's row limit).
    const counts = await Promise.all(picked.map((r) => countChallengePeople(r.uri).then((c) => c.count || 0)))
    const items = picked.map((r, i) => ({ uri: r.uri, did: r.did, handle: r.handle || '', value: r.record || { name: r.name }, joined: counts[i] }))
    return { items, answered: true, failed: false }
  } catch {
    return { items: [], answered: false, failed: true }
  }
}

/**
 * The first of `dids` (people you follow) to have joined a public challenge,
 * for DD5's "214 people in, including Jonas"; null when none has, or while
 * the AppView can't say.
 */
export async function firstFollowedIn(uri, dids = []) {
  const list = [...new Set((dids || []).filter((d) => typeof d === 'string' && d.startsWith('did:')))].slice(0, MAX_IN_LIST)
  if (dark(uri) || !list.length) return null
  try {
    const { data, error } = await supabase.from(PARTICIPANTS).select('did,created_at').eq('challenge_uri', uri).in('did', list).order('created_at', { ascending: true }).limit(1)
    if (error || !Array.isArray(data) || !data.length) return null
    return data[0].did || null
  } catch {
    return null
  }
}

const DAYS_PAGE = 1000

/**
 * The days some of a public challenge's people logged inside its window, for
 * its lines (D-51, "How it's going"): the tracker each of `dids` counts it
 * with (their newest participant record, as the board's view picks it), then
 * those trackers' entries from `start` to `end` (day keys), oldest first:
 * `rows` `[{ did, entry_date, value }]`, stored integers as the board sums
 * them. `cut` when there were more than `max` and the rest went unread: a
 * caller draws nothing then, never a line that stops short. Ask only for
 * the people the board already shows, so the lines and the board agree on
 * who counts. Empty while dark or on an error.
 */
export async function loadChallengeDays(uri, dids = [], { start = null, end = null, max = 4000 } = {}) {
  const none = (extra) => ({ rows: [], answered: false, failed: false, cut: false, ...extra })
  const who = [...new Set((dids || []).filter(Boolean))].slice(0, MAX_IN_LIST)
  if (dark(uri) || !who.length) return none()
  try {
    const parts = await supabase.from(PARTICIPANTS).select('did,tracker_uri,created_at,id').eq('challenge_uri', uri).in('did', who).order('created_at', { ascending: false, nullsFirst: false }).order('id', { ascending: false })
    if (parts.error || !Array.isArray(parts.data)) return none({ failed: true })
    const trackerOf = new Map()
    for (const p of parts.data) if (p.tracker_uri && !trackerOf.has(p.did)) trackerOf.set(p.did, p.tracker_uri)
    const uris = [...new Set(trackerOf.values())]
    if (!uris.length) return none({ answered: true })
    const rows = []
    for (let from = 0; from < max; from += DAYS_PAGE) {
      let q = supabase.from(ENTRIES).select('did,tracker_uri,entry_date,value').in('tracker_uri', uris)
      if (start) q = q.gte('entry_date', start)
      if (end) q = q.lte('entry_date', end)
      const { data, error } = await q
        .order('entry_date', { ascending: true })
        .order('id', { ascending: true })
        .range(from, from + DAYS_PAGE - 1)
      if (error || !Array.isArray(data)) return none({ failed: true })
      // Only an entry its own author wrote on the tracker they joined with (the view's join).
      for (const r of data) if (trackerOf.get(r.did) === r.tracker_uri) rows.push({ did: r.did, entry_date: r.entry_date, value: r.value })
      if (data.length < DAYS_PAGE) return { rows, answered: true, failed: false, cut: false }
    }
    return { rows, answered: true, failed: false, cut: true }
  } catch {
    return none({ failed: true })
  }
}
