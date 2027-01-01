// "You follow them on Bluesky" on Friends (DD5's rail card; D-56; data-map
// §6.9): people you follow on Bluesky who use this app and whom you don't
// follow here yet, each with what they track ("Tracks climbing, sleep") and
// Follow, and Follow all, which counts your Bluesky follows here (D-36).
//
// PURE. The screen hands in your Bluesky follows as your own repo lists them
// and which of them are here (hooks/useBskyGraph: every one of them, not the
// newest few), their profiles and their public trackers; this file says what
// can be offered (`blueskyHere`), picks and orders the people
// (`blueskySuggestions`) and holds the words. Nobody is coloured or scored
// (spec §2.3, §2.5).
import { formatNum } from './format.js'

/** How many people the card lists at most. */
export const SUGGEST_MAX = 3
/** How many the sheet lists at most (a profile each, 25 to a request). */
export const LIST_MAX = 100

/**
 * A tracker's name as it reads mid-sentence: "Sleep" → "sleep", "Guitar
 * practice" → "guitar practice"; a name that starts with an acronym or a
 * capitalised word inside ("BJJ", "MyFitnessPal") keeps its case.
 */
export function midSentence(name) {
  const n = String(name || '').trim()
  if (!n) return ''
  const first = n.split(/\s+/)[0]
  const rest = first.slice(1)
  if (rest && rest !== rest.toLowerCase()) return n
  return n.charAt(0).toLowerCase() + n.slice(1)
}

/**
 * "Tracks climbing, sleep" from their public tracker names, oldest first as
 * the AppView gives them, a name only once (case aside), the first `max`
 * (a line, not an inventory: their profile lists the rest); '' with none.
 */
export function tracksLine(names = [], max = 2) {
  const seen = new Set()
  const list = []
  for (const raw of names || []) {
    const w = midSentence(typeof raw === 'string' ? raw : raw?.name)
    const key = w.toLowerCase()
    if (!w || seen.has(key)) continue
    seen.add(key)
    list.push(w)
  }
  return list.length ? `Tracks ${list.slice(0, max).join(', ')}` : ''
}

/**
 * The people the card lists: `[{ did, handle, displayName, avatar, line }]`,
 * the ones with the most public trackers first (the most to see), then in
 * your Bluesky follow order (newest first). Left out: you, anyone you
 * already follow here (`following`, a Set of DIDs), anyone either side of a
 * block (`blocked`), and anyone not known to use the app: someone with no
 * public tracker, unless `here` (a Set of DIDs the AppView says are here)
 * names them, who is then listed with no line. `trackersByDid` is a Map of
 * DID → `[{ name }]`.
 */
export function blueskySuggestions({ follows = [], trackersByDid = new Map(), here = null, viewerDid = null, following = new Set(), blocked = new Set(), max = SUGGEST_MAX } = {}) {
  const out = []
  const seen = new Set()
  for (const p of follows || []) {
    const did = p?.did
    if (!did || seen.has(did) || did === viewerDid || following.has(did) || blocked.has(did)) continue
    seen.add(did)
    const trackers = trackersByDid.get(did) || []
    const line = tracksLine(trackers)
    if (!line && !here?.has(did)) continue
    out.push({ did, handle: p.handle || '', displayName: p.displayName || '', avatar: p.avatar || '', line, n: trackers.length, at: out.length })
  }
  return out
    .sort((a, b) => b.n - a.n || a.at - b.at)
    .slice(0, max)
    .map(({ n, at, ...p }) => p)
}

/**
 * What Friends can say of the people you follow on Bluesky (D-56):
 *
 *   read       your Bluesky lists as last read, `{ follows, here }` (DIDs,
 *              newest follow first; `here` those of them who use this app),
 *              or null while they are unread
 *   settings   utils/bskyGraph.js#graphSettings: do they count here
 *   following  a Set: everyone you follow here, whichever list says so
 *   blocked    a Set: anyone either side of a block
 *
 * → null while nothing can be said (the lists unread, the AppView unable to
 *   say who is here, or nobody followed there), else `{ total, here, dids,
 *   on }`: how many you follow there, how many of them are here, which of
 *   those you don't follow here yet (in your follow order), and whether your
 *   Bluesky follows count here. Nobody is ever guessed to be here.
 */
export function blueskyHere({ read = null, settings = null, following = new Set(), blocked = new Set(), viewerDid = null } = {}) {
  if (!Array.isArray(read?.follows) || !Array.isArray(read?.here)) return null
  const follows = [...new Set(read.follows)].filter((d) => d && d !== viewerDid)
  if (!follows.length) return null
  const here = new Set(read.here)
  const present = follows.filter((d) => here.has(d) && !blocked.has(d))
  return { total: follows.length, here: present.length, dids: present.filter((d) => !following.has(d)), on: !!settings?.follows }
}

// ---- words ------------------------------------------------------------------

/** The card's and the sheet's title. */
export const BLUESKY_TITLE = 'You follow them on Bluesky'

/**
 * The phone's row, under the title: the first two by name and how many more,
 * "Priya Nair", "Priya Nair and Ben Ortiz", "Priya Nair, Ben Ortiz and 5
 * more"; '' until a name is known.
 */
export function namesLine(people = [], total = people.length) {
  const names = (people || []).map((p) => p?.displayName || (p?.handle ? `@${p.handle}` : '')).filter(Boolean)
  if (!names.length) return ''
  const more = Math.max(0, total - Math.min(2, names.length))
  if (more) return `${names.slice(0, 2).join(', ')} and ${formatNum(more)} more`
  return names.slice(0, 2).join(' and ')
}

/** "See all 7": the card's way to the sheet, once it has more than it lists. */
export const seeAllLabel = (n) => `See all ${formatNum(n)}`

/** Past what the sheet lists: "And 23 more.", or ''. */
export const moreLine = (n) => (n > 0 ? `And ${formatNum(n)} more.` : '')

/**
 * The switch that counts your Bluesky follows here, as a button: its label
 * and its name, which begins with the label (what is read out is what is
 * seen). `none`: nobody you follow there is here, so it is about those who
 * join, and the sentence beside it says who they are.
 */
export function followAllWords({ on = false, none = false } = {}) {
  if (none) return on ? { label: 'Following as they join', name: 'Following as they join. Stop' } : { label: 'Follow them as they join', name: 'Follow them as they join' }
  return on ? { label: 'Following all', name: 'Following all the people you follow on Bluesky. Stop' } : { label: 'Follow all', name: 'Follow all the people you follow on Bluesky' }
}

/** What Follow all does that its label can't say, in the sheet. */
export const FOLLOW_ALL_NOTE = 'Follow all follows everyone you follow on Bluesky who is here, and the rest as they join. A change there shows here too.'
/** The toasts after turning it on and off. */
export const FOLLOWING_ALL = 'Following everyone you follow on Bluesky who is here, and the rest as they join.'
export const STOPPED_ALL = 'Your Bluesky follows no longer count here.'

/** A Following feed with nobody in it: nobody you follow on Bluesky is here. */
export const noneHereLine = (total) => (total === 1 ? 'The account you follow on Bluesky isn’t here yet.' : `None of the ${formatNum(total)} accounts you follow on Bluesky are here yet.`)

// ---- someone who isn't here (a profile) ------------------------------------

/**
 * Is this account known not to use the app? Only when its own host said it
 * holds nothing of the app's (`here === false`; null is no answer, rule 9)
 * and nothing of theirs was found anywhere else: a tracker or a check-in in
 * the index, or a profile of their own here.
 */
export function notHere({ here = null, trackers = 0, checkins = 0, custom = false } = {}) {
  return here === false && !trackers && !checkins && !custom
}

/**
 * A profile of someone who isn't here: `{ title, text, invite }`. `who` is
 * the name a sentence uses ('' says "This account"), `app` the app's name,
 * `signedOut` a visitor (who can't follow or invite).
 */
export function notHereWords({ who = '', app = '', signedOut = false } = {}) {
  return {
    title: `${who || 'This account'} isn’t on ${app} yet`,
    text: signedOut ? 'What they track in public shows here once they start.' : 'Follow them now, and their check-ins show in Following once they start.',
    invite: 'Invite them',
  }
}
