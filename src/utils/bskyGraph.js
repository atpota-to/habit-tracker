// Your Bluesky follows and blocks, counted here live (decision D-36). PURE.
//
// Two sources say who you follow and block here: this app's own records
// (`app.ethogram.follow`, `…block`), and, once you say so, the ones Bluesky
// already keeps in your repo (`app.bsky.graph.follow`, `…block`). Nothing is
// copied and this app never writes a Bluesky record, so undoing one here is
// an exception kept in your preferences (`bskyGraph`):
//
//   follows  = your follows here ∪ (Bluesky follows − unfollowed) − blocks
//   blocks   = your blocks here  ∪ (Bluesky blocks − unblocked)
//
// Most people you follow on Bluesky don't use this app. A button on someone's
// page asks about anyone (`allFollows`, `allBlocks`); a count, a list or a
// feed asks only about those who are here (`follows`, `blocks`), which the
// AppView says (services/bskyGraphService.js#accountsHere). Until it has
// said, nobody from Bluesky is claimed to be here.
//
// What earns XP, what your data's file holds and what Delete account removes
// stay your own records (the store's `follows` and `blocks`); everything else
// reads the store's `graph`, built here. `scripts/check-bsky-graph.mjs`.

import { formatNum } from './format.js'

export const BSKY_FOLLOW = 'app.bsky.graph.follow'
export const BSKY_BLOCK = 'app.bsky.graph.block'

/** The most exceptions kept of each kind (the lexicon's `maxLength`). */
export const MAX_EXCEPTIONS = 2000

const isDid = (d) => typeof d === 'string' && /^did:[a-z]+:./.test(d)
const dids = (list) => [...new Set((Array.isArray(list) ? list : []).filter(isDid))]

/** A record list's subjects (`[{ value: { subject } }]`), each once, in order. */
export const subjectsOf = (records) => dids((records || []).map((r) => r?.value?.subject))

/**
 * What a preferences value says about the Bluesky graph:
 * `{ follows, blocks, unfollowed, unblocked, asked }`. `asked` is false until
 * the account has ever chosen (both then read off).
 */
export function graphSettings(prefs) {
  const g = prefs?.bskyGraph
  const has = !!g && typeof g === 'object' && !Array.isArray(g)
  return {
    follows: has && g.follows === true,
    blocks: has && g.blocks === true,
    unfollowed: has ? dids(g.unfollowed) : [],
    unblocked: has ? dids(g.unblocked) : [],
    asked: has,
  }
}

/** The settings as the record keeps them: no empty list, nothing over the cap. */
export function graphRecord({ follows = false, blocks = false, unfollowed = [], unblocked = [] } = {}) {
  const u = dids(unfollowed).slice(0, MAX_EXCEPTIONS)
  const b = dids(unblocked).slice(0, MAX_EXCEPTIONS)
  return { follows: !!follows, blocks: !!blocks, ...(u.length ? { unfollowed: u } : {}), ...(b.length ? { unblocked: b } : {}) }
}

/** What reading the Bluesky graph gave, as a device keeps it, or null. */
export function heldGraph(raw) {
  if (!raw || typeof raw !== 'object') return null
  if (!Array.isArray(raw.follows) && !Array.isArray(raw.blocks)) return null
  return {
    follows: Array.isArray(raw.follows) ? dids(raw.follows) : null,
    blocks: Array.isArray(raw.blocks) ? dids(raw.blocks) : null,
    here: Array.isArray(raw.here) ? dids(raw.here) : null,
  }
}

/**
 * The exceptions still worth keeping: someone no longer followed (or blocked)
 * on Bluesky needs none. A list not read keeps its exceptions as they are.
 */
export function pruneExceptions(settings, held) {
  const still = (list, now) => (Array.isArray(now) ? list.filter((d) => now.includes(d)) : list)
  return { ...settings, unfollowed: still(settings.unfollowed, held?.follows), unblocked: still(settings.unblocked, held?.blocks) }
}

const KINDS = {
  follow: { on: 'follows', list: 'follows', except: 'unfollowed' },
  block: { on: 'blocks', list: 'blocks', except: 'unblocked' },
}

/** Does Bluesky (not a record of this app's) say you follow, or block, `did`? Exceptions aside. */
export function onBluesky(kind, did, settings, held) {
  const k = KINDS[kind]
  return !!settings?.[k.on] && !!held?.[k.list]?.includes(did)
}

/**
 * Undoing one here (`undo` true) or taking that back (false): the next
 * settings, or null when nothing changes. Only someone Bluesky's list names,
 * with that list counted, needs an exception.
 */
export function withException(kind, did, undo, settings, held) {
  const k = KINDS[kind]
  const has = settings[k.except].includes(did)
  if (undo ? has || !onBluesky(kind, did, settings, held) : !has) return null
  const list = undo ? [did, ...settings[k.except]] : settings[k.except].filter((d) => d !== did)
  return pruneExceptions({ ...settings, [k.except]: list }, held)
}

/**
 * Who you follow and block here, over both sources:
 *
 *   follows, blocks        DIDs known to be here, your own records first
 *   allFollows, allBlocks  Sets: anyone at all, for a question about one person
 *   key                    changes only when an answer above does
 *
 * A block wins over a follow, wherever each came from.
 */
export function graphOf({ follows = [], blocks = [], settings = graphSettings(null), held = null } = {}) {
  const mineF = subjectsOf(follows)
  const mineB = subjectsOf(blocks)
  const from = (on, list, except) => {
    if (!on || !list) return []
    const not = new Set(except)
    return list.filter((d) => !not.has(d))
  }
  const theirsF = from(settings.follows, held?.follows, settings.unfollowed)
  const theirsB = from(settings.blocks, held?.blocks, settings.unblocked)
  const here = new Set(held?.here || [])
  const allBlocks = new Set([...mineB, ...theirsB])
  const allFollows = new Set([...mineF, ...theirsF].filter((d) => !allBlocks.has(d)))
  const nearby = (mine, theirs, all) => {
    const own = new Set(mine)
    return [...own, ...theirs.filter((d) => !own.has(d) && here.has(d))].filter((d) => all.has(d))
  }
  const f = nearby(mineF, theirsF, allFollows)
  const b = nearby(mineB, theirsB, allBlocks)
  return { follows: f, blocks: b, allFollows, allBlocks, key: [f.join(' '), b.join(' '), allFollows.size, allBlocks.size, tail(allFollows), tail(allBlocks)].join('|') }
}

// A cheap stand-in for a whole set in `key`: a sum over every DID, so one
// swapped for another moves it though the size doesn't.
function tail(set) {
  let h = 0
  for (const d of set) for (let i = 8; i < d.length; i++) h = (Math.imul(h, 31) + d.charCodeAt(i)) | 0
  return h
}

export const EMPTY_GRAPH = graphOf()

/** Everyone you block, those here first: what a read that leaves them out takes. */
export const blockList = (graph) => [...new Set([...graph.blocks, ...graph.allBlocks])]

/**
 * How far the lists can be read as the whole of them, over what
 * utils/ownRecords.js#ownRecordsState says of your own records (`own`):
 * 'known' | 'wait' | 'offline' | 'failed'. With Bluesky's lists counted they
 * must have been read too: `kind` names the one asked about, `held` is what
 * this device keeps, `at` when this session read it whole, `failed` that the
 * last read didn't come back. `fresh`: what this device kept from another day
 * isn't enough (a block made on Bluesky since would be missed).
 */
export function graphState({ own = 'known', settings, held = null, at = null, failed = false, online = true, kind = 'follow', fresh = false } = {}) {
  if (own !== 'known') return own
  const k = KINDS[kind]
  if (!settings?.[k.on] || at) return 'known'
  if (!fresh && held?.[k.list]) return 'known'
  if (online === false) return 'offline'
  return failed ? 'failed' : 'wait'
}

// ---- words ------------------------------------------------------------------

const accounts = (n) => `${formatNum(n)} ${n === 1 ? 'account' : 'accounts'}`

/** The setting's title, in first run and in Settings. */
export const GRAPH_TITLE = 'Your Bluesky follows and blocks'
/** Settings' row, whose section says they are yours. */
export const GRAPH_ROW = 'Bluesky follows and blocks'
/** What a change does from then on, said once under the switches; with follows on, who hears of it. */
export const graphHint = ({ follows = false } = {}) => `A change on Bluesky shows here too. A change here stays here.${follows ? ' People you follow who are here are told, as with any follow.' : ''}`
/** Settings' honest line: the exceptions are in a public record. */
export const GRAPH_PUBLIC = 'Your settings are public, and they list anyone you unfollow or unblock only here.'

/**
 * The two switches: `[{ kind: 'follows' | 'blocks', label, note }]`. One with
 * nobody behind it is left out, unless it is on. `held` counts them; `here`
 * null says nothing about who is here.
 */
export function graphChoices(held, settings = graphSettings(null)) {
  const here = held?.here ? new Set(held.here) : null
  const line = (list) => {
    if (!list) return ''
    if (!here || !list.length) return accounts(list.length)
    const n = list.filter((d) => here.has(d)).length
    return `${accounts(list.length)}, ${n ? formatNum(n) : 'none'} here so far`
  }
  const out = []
  if (held?.follows?.length || settings.follows) out.push({ kind: 'follows', label: 'Follow who you follow there', note: line(held?.follows) })
  if (held?.blocks?.length || settings.blocks) out.push({ kind: 'blocks', label: 'Block who you block there', note: line(held?.blocks) })
  return out
}

/** The Settings row's value. */
export function graphWord(settings) {
  if (settings.follows && settings.blocks) return 'On'
  if (settings.follows) return 'Follows'
  if (settings.blocks) return 'Blocks'
  return 'Off'
}

/** Blocked accounts: how many you block on Bluesky who aren't in its list, or ''. */
export function blockedElsewhere(graph) {
  const n = graph.allBlocks.size - graph.blocks.length
  if (n <= 0) return ''
  if (!graph.blocks.length) return n === 1 ? 'The account you block on Bluesky isn’t here so far.' : `None of the ${accounts(n)} you block on Bluesky are here so far.`
  return `${accounts(n)} you block on Bluesky ${n === 1 ? 'isn’t' : 'aren’t'} here so far.`
}

/** The toast after undoing one here that Bluesky still has. */
export const stillOnBluesky = (kind, who) => (kind === 'block' ? `Unblocked ${who} here. You still block them on Bluesky.` : `Unfollowed ${who} here. You still follow them on Bluesky.`)
