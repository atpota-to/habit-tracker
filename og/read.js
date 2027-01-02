// What a link preview reads (D-44, docs/OG.md): an app address → its card
// (src/utils/pagePreview.js), from what anyone can read with no session.
//
//   the account's host    its records (com.atproto.repo.getRecord), found
//                         through the handle and the DID document, and for
//                         whoever an invite names, whether it holds any of
//                         this app's (describeRepo)
//   Bluesky's AppView     the handle → DID lookup, a profile, a face
//   this app's AppView    public trackers, public entries, a challenge's
//                         board, a level (the views the app's own public
//                         pages read; PostgREST with the anon key)
//
// Every answer is a stranger's word. So each request is https to a name (no
// address in place of one, no credentials, no port), follows no redirect
// (one hop for a picture, held to the same rule), stops at a size and a
// time, and the whole lookup has a budget. This runs at the edge, where a
// name's addresses can't be looked up before connecting (backend/lib/hosts.js
// does that for the Node functions): docs/OG.md says so.
//
// What comes back: `{ card, avatar, route, settled }`. `settled: false` means
// a read failed: the card is the home card for want of an answer, or the
// page's own card less what the index would have said. Either is kept only
// briefly. A record that isn't there, isn't public or is in a space is a
// settled home card. Nothing here throws.
//
// `depth: 'words'` reads only what a page's title and description need
// (api/page.js): no picture, no entries, no board.

import { buildXrpcUrl } from '../src/utils/appViewService.js'
import { buildPlcDirectoryUrl } from '../src/utils/plcDirectoryService.js'
import { extractPdsEndpoint } from '../src/utils/didResolver.js'
import { foreign } from '../src/utils/foreign.js'
import { NS, NS_BEFORE, TRACKER_COLLECTIONS as C, TRACKER_SUBSTRATES } from '../src/services/trackerService.js'
import { ATGRP } from '../src/constants/groups.js'
import { NEWS_OWNER_DID, STANDARD } from '../src/constants/news.js'
import { updateOf } from '../src/utils/news.js'
import { effectiveProfile } from '../src/utils/profile.js'
import { splitAtUri } from '../src/utils/permalinks.js'
import { isSpaceUri } from '../src/utils/spaceUri.js'
import { setUnitsViewer } from '../src/utils/units.js'
import { decodePolyline } from '../src/utils/route.js'
import { dayKey } from '../src/utils/dates.js'
import { boardMeasure, newerBoard, rankOrder } from '../src/utils/groups.js'
import {
  challengeCard, challengeInviteCard, challengeLeaders, entriesFromRows, entryCard, groupCard, groupInviteCard, homeCard, inviteCard, newsCard, personOf, previewTarget, profileCard, trackerCard, updateCard,
} from '../src/utils/pagePreview.js'

const REQUEST_MS = 3500
const BUDGET_MS = 8000
const JSON_MAX = 600_000
const PICTURE_MAX = 1_500_000
const FEED = 'trackerapp_feed_entries'
// One account's check-ins and trackers, as its pages show them (sql/038): an
// account a moderator keeps off the feeds is still in these. On an index
// without them, the names they stood in for.
const PAGE_ENTRIES = 'trackerapp_profile_entries'
const PAGE_TRACKERS = 'trackerapp_profile_trackers'
const DISCOVERY = 'trackerapp_tracker_discovery'
// A public challenge's board, less what a moderator took down (sql/038).
const STANDINGS = 'trackerapp_challenge_standings'
const LEADERBOARD = 'trackerapp_challenge_leaderboard'
const SUBSTRATE_OF = Object.fromEntries(TRACKER_SUBSTRATES.map((s) => [C[s], s]))

/* ==========================================================================
   One request
   ========================================================================== */

// A record that isn't there, isn't public, or an address that names nobody:
// a settled answer, the home card.
class Nothing extends Error {}
const nothing = (why) => new Nothing(why)

/** May this be asked: https, a name with a dot in it, no credentials, no port. */
export function mayAsk(url) {
  let u
  try {
    u = new URL(url)
  } catch {
    return false
  }
  if (u.protocol !== 'https:' || u.username || u.password || u.port) return false
  const host = u.hostname.toLowerCase()
  // An address in place of a name (the URL parser has already made 0x7f.1 an IPv4 address).
  if (host.startsWith('[') || /^[\d.]+$/.test(host)) return false
  if (!host.includes('.') || host.endsWith('.')) return false
  return !/(^|\.)(localhost|local|internal|localdomain|home\.arpa)$/.test(host)
}

async function bytesOf(res, max) {
  const said = Number(res.headers.get('content-length'))
  const tooLarge = async () => {
    try {
      await res.body?.cancel()
    } catch {
      /* already closed */
    }
    throw new Error('An answer too large')
  }
  if (Number.isFinite(said) && said > max) await tooLarge()
  if (!res.body) {
    const all = new Uint8Array(await res.arrayBuffer())
    if (all.length > max) throw new Error('An answer too large')
    return all
  }
  const reader = res.body.getReader()
  const parts = []
  let size = 0
  for (;;) {
    const { done, value } = await reader.read()
    if (done) break
    size += value.length
    if (size > max) {
      try {
        await reader.cancel()
      } catch {
        /* already closed */
      }
      throw new Error('An answer too large')
    }
    parts.push(value)
  }
  const out = new Uint8Array(size)
  let at = 0
  for (const p of parts) {
    out.set(p, at)
    at += p.length
  }
  return out
}

async function ask(url, ctx, { headers = {}, max = JSON_MAX, hops = 0 } = {}) {
  if (!mayAsk(url)) throw new Error('Not an address to ask')
  const left = ctx.until - Date.now()
  if (left <= 0) throw new Error('Out of time')
  const stop = new AbortController()
  const timer = setTimeout(() => stop.abort(), Math.min(REQUEST_MS, left))
  try {
    const res = await ctx.fetch(url, { headers, redirect: 'manual', signal: stop.signal })
    if (res.status >= 300 && res.status < 400) {
      const to = res.headers.get('location')
      if (!to || hops < 1) throw new Error('A redirect')
      return await ask(new URL(to, url).href, ctx, { max, hops: hops - 1 })
    }
    return { ok: res.ok, status: res.status, headers: res.headers, bytes: await bytesOf(res, max) }
  } finally {
    clearTimeout(timer)
  }
}

const parse = (bytes) => JSON.parse(new TextDecoder().decode(bytes))

async function json(url, ctx, opts) {
  const r = await ask(url, ctx, opts)
  if (!r.ok) {
    const e = new Error(`HTTP ${r.status}`)
    e.status = r.status
    throw e
  }
  return parse(r.bytes)
}

/* ==========================================================================
   An account and its records
   ========================================================================== */

const HANDLE = /^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$/i
// What may go into a directory's or a host's address; whether the account
// exists is the directory's to say.
const DID = /^did:(plc:[a-z2-7]{1,64}|web:[a-z0-9.-]{1,253})$/i

// A handle or a DID as `{ did, pds, handle, doc }`: `handle` only when the
// address gave one (it resolved to this DID, so it is theirs).
async function identify(actor, ctx) {
  let did = actor
  let handle = null
  if (!String(actor).startsWith('did:')) {
    if (!HANDLE.test(actor) || actor.length > 253) throw nothing('no such handle')
    let said
    try {
      said = await json(buildXrpcUrl('com.atproto.identity.resolveHandle', { handle: actor }), ctx)
    } catch (e) {
      if (e.status === 400 || e.status === 404) throw nothing('no such handle')
      throw e
    }
    did = said?.did
    handle = actor.toLowerCase()
  }
  if (typeof did !== 'string' || !DID.test(did)) throw nothing('no such account')
  let doc
  try {
    doc = did.startsWith('did:plc:') ? await json(buildPlcDirectoryUrl(did), ctx) : await json(`https://${did.slice(8)}/.well-known/did.json`, ctx)
  } catch (e) {
    if (e.status === 404 || e.status === 410) throw nothing('no such account')
    throw e
  }
  const pds = String(extractPdsEndpoint(doc) || '').replace(/\/+$/, '')
  if (!pds || !mayAsk(pds)) throw nothing('no host to ask')
  return { did, pds, handle, doc }
}

const q = encodeURIComponent

// One record off the account's host, or null when it isn't there. The URI is
// worked out here, never the host's word for it.
async function record(id, collection, rkey, ctx) {
  const r = await ask(`${id.pds}/xrpc/com.atproto.repo.getRecord?repo=${q(id.did)}&collection=${q(collection)}&rkey=${q(rkey)}`, ctx)
  // A host says a missing record with 400 RecordNotFound (some with 404).
  if (r.status === 400 || r.status === 404) return null
  if (!r.ok) throw new Error(`getRecord ${r.status}`)
  const value = foreign(parse(r.bytes)?.value)
  return value && typeof value === 'object' ? { uri: `at://${id.did}/${collection}/${rkey}`, value } : null
}

const quiet = (p) => p.catch(() => null)

// Who the account is: their own profile record field by field over their
// Bluesky one (utils/profile.js), and where their face is.
async function whoIs(id, ctx) {
  const [custom, bsky] = await Promise.all([
    quiet(record(id, C.profile, 'self', ctx)),
    quiet(json(buildXrpcUrl('app.bsky.actor.getProfile', { actor: id.did }), ctx).then(foreign)),
  ])
  const handle = bsky?.handle && bsky.handle !== 'handle.invalid' ? bsky.handle : id.handle || ''
  const p = effectiveProfile(custom?.value || null, { handle, displayName: bsky?.displayName, description: bsky?.description, avatar: bsky?.avatar })
  const cid = p.avatarBlob?.ref?.$link || (typeof p.avatarBlob?.ref === 'string' ? p.avatarBlob.ref : null)
  return {
    person: personOf({ profile: { handle, displayName: p.displayName, description: p.description }, did: id.did, handle }),
    face: cid ? `${id.pds}/xrpc/com.atproto.sync.getBlob?did=${q(id.did)}&cid=${q(cid)}` : p.bskyAvatarUrl || null,
  }
}

const B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
function base64(bytes) {
  let out = ''
  let i = 0
  for (; i + 2 < bytes.length; i += 3) {
    const n = (bytes[i] << 16) | (bytes[i + 1] << 8) | bytes[i + 2]
    out += B64[n >> 18] + B64[(n >> 12) & 63] + B64[(n >> 6) & 63] + B64[n & 63]
  }
  if (i + 1 === bytes.length) {
    const n = bytes[i] << 16
    out += `${B64[n >> 18]}${B64[(n >> 12) & 63]}==`
  } else if (i + 2 === bytes.length) {
    const n = (bytes[i] << 16) | (bytes[i + 1] << 8)
    out += `${B64[n >> 18]}${B64[(n >> 12) & 63]}${B64[(n >> 6) & 63]}=`
  }
  return out
}

// An AppView's address for a picture (`…/img/avatar/plain/<did>/<cid>`, as
// Bluesky's gives a face) answers with a WebP unless it ends in a format,
// whatever `accept` asks for, and Satori can't draw a WebP: the same address
// ending "@jpeg" is the JPEG. Any other address is asked as it is.
const APPVIEW_PICTURE = /^(https:\/\/[^/?#]+\/img\/[a-z_]+\/plain\/did:[^/?#@]+\/[a-z0-9]+)(?:@[a-z]+)?$/i
export function drawable(url) {
  const m = APPVIEW_PICTURE.exec(String(url || ''))
  return m ? `${m[1]}@jpeg` : url
}

// A face as a data URL, or null: only what the renderer is known to draw (a
// JPEG or a PNG, told by its first bytes, never by what the host calls it).
async function picture(url, ctx) {
  if (!url || ctx.depth === 'words') return null
  try {
    const r = await ask(drawable(url), ctx, { max: PICTURE_MAX, hops: 1, headers: { accept: 'image/jpeg, image/png' } })
    if (!r.ok) return null
    const b = r.bytes
    const type = b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff ? 'image/jpeg' : b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47 ? 'image/png' : null
    return type ? `data:${type};base64,${base64(b)}` : null
  } catch {
    return null
  }
}

/* ==========================================================================
   This app's AppView
   ========================================================================== */

// Where the index is and its public key, as the app's own client has them
// (src/services/supabase.js): null where they aren't set.
function appviewOf(env) {
  const base = String(env?.VITE_SUPABASE_URL || '').replace(/\/+$/, '')
  const key = String(env?.VITE_SUPABASE_ANON_KEY || '')
  return base && key ? { base, key } : null
}

async function view(name, params, ctx, extra = {}) {
  if (!ctx.appview) return null
  const { base, key } = ctx.appview
  return ask(`${base}/rest/v1/${name}?${new URLSearchParams(params)}`, ctx, {
    headers: { apikey: key, authorization: `Bearer ${key}`, 'accept-profile': 'trackerapp', ...extra },
  })
}

// PostgREST's code for an answer that wasn't one ('PGRST205' no such table or
// view, 'PGRST202' no such function), else ''.
function codeOf(r) {
  try {
    const said = parse(r.bytes)
    return typeof said?.code === 'string' ? said.code : ''
  } catch {
    return ''
  }
}

// Has a moderator taken it down (D-66, sql/038)? Asked of the index about
// the account and the records a card is about to draw: an account that isn't
// shown to anyone, or a hidden record, gets the app's own card, byte for
// byte as anything private does, so a preview never says it is there. An
// index that isn't set up, or has no such question yet, hides nothing. One
// that didn't answer is never read as "nothing is hidden": the read fails,
// and the card is the app's own, kept only briefly.
const PLAIN = /^[^"\\{}\s,]+$/
async function standing(did, uris, ctx) {
  if (!ctx.appview) return
  const dids = [did].filter((x) => typeof x === 'string' && PLAIN.test(x))
  const list = (uris || []).filter((x) => typeof x === 'string' && x.startsWith('at://') && PLAIN.test(x))
  if (!dids.length && !list.length) return
  const array = (a) => `{${a.map((x) => `"${x}"`).join(',')}}`
  const r = await view('rpc/trackerapp_moderated', { p_dids: array(dids), p_uris: array(list) }, ctx)
  if (!r.ok) {
    if (codeOf(r) === 'PGRST202') return
    throw new Error('The index did not say')
  }
  const said = foreign(parse(r.bytes))
  const down = [...(Array.isArray(said?.dids) ? said.dids : []), ...(Array.isArray(said?.uris) ? said.uris : [])]
  if (down.some((x) => dids.includes(x) || list.includes(x))) throw nothing('taken down')
}

// A view's rows, or null when the index isn't set up or didn't answer (never
// read as none: architecture rule 9). An index that is set up and didn't
// answer marks the card `dim`: drawn without what it would have said, and
// kept only briefly, so the next reader asks again.
async function rows(name, params, ctx, { or = null, maybe = false } = {}) {
  if (!ctx.appview) return null
  try {
    let r = await view(name, params, ctx)
    // A view of a later migration that this index doesn't have yet: the
    // name it stood in for (`or`).
    if (or && r && !r.ok && codeOf(r) === 'PGRST205') r = await view(or, params, ctx)
    const data = r?.ok ? foreign(parse(r.bytes)) : null
    if (Array.isArray(data)) return data
    // A column an index from before sql/036 hasn't got: not online yet, and no fault to ask again about.
    if (maybe && r?.status === 400) return null
  } catch {
    /* dim, below */
  }
  ctx.dim = true
  return null
}

// An exact count of a view's rows, or null (as `rows`).
async function count(name, params, ctx) {
  if (!ctx.appview) return null
  try {
    const r = await view(name, { ...params, limit: '1' }, ctx, { prefer: 'count=exact' })
    const n = r?.ok ? Number(String(r.headers.get('content-range') || '').split('/')[1]) : NaN
    if (Number.isFinite(n)) return Math.max(0, Math.trunc(n))
  } catch {
    /* dim, below */
  }
  ctx.dim = true
  return null
}

// Whether a read reached back past this week's Monday (its rows are newest
// first): a full page that stops inside the week is `partial`.
function partialWeek(list, limit, now) {
  if (!list || list.length < limit) return false
  const monday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - ((now.getDay() + 6) % 7))
  const oldest = list[list.length - 1]?.entry_date
  return !!oldest && oldest >= dayKey(monday)
}

/* ==========================================================================
   Each kind of page
   ========================================================================== */

const ENTRY_COLS = 'uri,tracker_uri,entry_date,value,title,note,choice,fields,created_at,indexed_at'

// The system the account reads in, for the figures a card says (D-24): their
// saved choice, else metric (a server has no region to go by). Set just
// before a card is built, with nothing awaited in between.
function readAs(id, prefs) {
  setUnitsViewer({ system: prefs?.value?.units === 'imperial' ? 'imperial' : 'metric', did: id.did })
}

async function profilePage(target, ctx) {
  const id = await identify(target.actor, ctx)
  const [who, prefs, trackers, level] = await Promise.all([
    whoIs(id, ctx),
    quiet(record(id, C.preferences, 'self', ctx)),
    rows(PAGE_TRACKERS, { select: 'uri,kind,name,description,record', did: `eq.${id.did}`, order: 'created_at.desc', limit: '30' }, ctx, { or: DISCOVERY }),
    ctx.depth === 'words' ? null : rows('trackerapp_levels', { select: 'did,xp,equipped_badge', did: `eq.${id.did}`, limit: '1' }, ctx),
    standing(id.did, [], ctx),
  ])
  // The view lists public trackers only; held to it again here.
  const shown = (trackers || []).filter((t) => t?.uri && !isSpaceUri(t.uri) && t.record?.visibility === 'public')
  const LIMIT = 300
  const [feed, avatar] = await Promise.all([
    shown.length && ctx.depth !== 'words'
      ? rows(PAGE_ENTRIES, { select: ENTRY_COLS, did: `eq.${id.did}`, visibility: 'eq.public', or: '(backfill.is.null,backfill.eq.false)', order: 'entry_date.desc,created_at.desc', limit: String(LIMIT) }, ctx, { or: FEED })
      : null,
    picture(who.face, ctx),
  ])
  const schema = new Map(shown.map((t) => [t.uri, t.record?.fields]))
  readAs(id, prefs)
  const card = profileCard({
    person: who.person,
    trackers: shown,
    entriesByTracker: entriesFromRows(feed || [], (uri) => schema.get(uri)),
    level: level?.[0] ? { xp: Number(level[0].xp) || 0, equippedBadge: level[0].equipped_badge || '' } : null,
    now: ctx.now,
    // With no entries read, a tile says what its tracker is, never a week of nothing.
    partial: partialWeek(feed, LIMIT, ctx.now),
    known: feed != null,
  })
  return { card, avatar }
}

async function trackerPage(target, ctx) {
  const id = await identify(target.actor, ctx)
  const [tracker, who, prefs] = await Promise.all([
    record(id, target.collection, target.rkey, ctx),
    whoIs(id, ctx),
    quiet(record(id, C.preferences, 'self', ctx)),
    standing(id.did, [`at://${id.did}/${target.collection}/${target.rkey}`], ctx),
  ])
  if (!tracker) throw nothing('no such tracker')
  // Off its owner's profile: off a preview too.
  if (tracker.value.visibility !== 'public') throw nothing('not public')
  const LIMIT = 200
  const [feed, avatar] = await Promise.all([
    ctx.depth === 'words' ? null : rows(PAGE_ENTRIES, { select: ENTRY_COLS, tracker_uri: `eq.${tracker.uri}`, visibility: 'eq.public', order: 'entry_date.desc,created_at.desc', limit: String(LIMIT) }, ctx, { or: FEED }),
    picture(who.face, ctx),
  ])
  readAs(id, prefs)
  const entries = entriesFromRows(feed || [], () => tracker.value.fields)[tracker.uri] || []
  const card = trackerCard({ tracker, substrate: target.substrate, person: who.person, entries, known: feed != null, partial: partialWeek(feed, LIMIT, ctx.now), now: ctx.now })
  return { card, avatar }
}

async function challengePage(target, ctx) {
  const id = await identify(target.actor, ctx)
  const [challenge, prefs] = await Promise.all([
    record(id, C.challenge, target.rkey, ctx),
    quiet(record(id, C.preferences, 'self', ctx)),
    standing(id.did, [`at://${id.did}/${C.challenge}/${target.rkey}`], ctx),
  ])
  if (!challenge) throw nothing('no such challenge')
  const scored = ctx.depth !== 'words' && boardMeasure(challenge.value)
  const newer = newerBoard(challenge.value)
  const [standings, people] = await Promise.all([
    scored ? rows(STANDINGS, { select: `participant_did,participant_handle,total,days_logged${newer ? ',measure' : ''}`, challenge_uri: `eq.${challenge.uri}`, order: `score.${rankOrder(challenge.value) === 'asc' ? 'asc' : 'desc'}.nullslast,participant_did.asc`, limit: '200' }, ctx, { or: LEADERBOARD, maybe: newer }) : null,
    count('trackerapp_challenge_participant_records', { select: 'challenge_uri', challenge_uri: `eq.${challenge.uri}` }, ctx),
  ])
  // The names of the few the card shows, from Bluesky.
  const names = new Map()
  const leaders = standings ? challengeLeaders(challenge, standings) : []
  if (leaders.length) {
    const params = new URLSearchParams(leaders.map((did) => ['actors', did]))
    const said = await quiet(json(`${buildXrpcUrl('app.bsky.actor.getProfiles')}?${params}`, ctx).then(foreign))
    for (const p of said?.profiles || []) {
      if (p?.did) names.set(p.did, { handle: p.handle && p.handle !== 'handle.invalid' ? p.handle : '', displayName: p.displayName || '' })
    }
  }
  readAs(id, prefs)
  return { card: challengeCard({ challenge, standings, names, people, now: ctx.now }), avatar: null, uri: challenge.uri }
}

async function entryPage(target, ctx) {
  const id = await identify(target.actor, ctx)
  const [entry, who, prefs] = await Promise.all([
    record(id, C.entry, target.rkey, ctx),
    whoIs(id, ctx),
    quiet(record(id, C.preferences, 'self', ctx)),
    standing(id.did, [`at://${id.did}/${C.entry}/${target.rkey}`], ctx),
  ])
  if (!entry) throw nothing('no such entry')
  // Its tracker, in the same repo: a tracker in a space is never named here.
  const of = String(entry.value.tracker || '')
  const t = isSpaceUri(of) ? null : splitAtUri(of)
  if (!t || t.did !== id.did || !SUBSTRATE_OF[t.collection] || !t.rkey) throw nothing('no tracker to read')
  // A hidden tracker takes its check-ins with it.
  const [tracker, avatar] = await Promise.all([record(id, t.collection, t.rkey, ctx), picture(who.face, ctx), standing(null, [`at://${id.did}/${t.collection}/${t.rkey}`], ctx)])
  if (!tracker) throw nothing('no such tracker')
  readAs(id, prefs)
  const card = entryCard({ entry, tracker, person: who.person })
  if (!card) throw nothing('not public')
  const line = card.tiles[0].route
  const points = typeof line === 'string' && line ? decodePolyline(line) : null
  return { card, avatar, route: Array.isArray(points) && points.length >= 2 ? points : null }
}

async function groupPage(target, ctx) {
  const id = await identify(target.actor, ctx)
  // Only a group that asked to be found (docs/GROUPS.md "Finding groups").
  const [declared] = await Promise.all([record(id, ATGRP.declaration, 'self', ctx), standing(id.did, [], ctx)])
  if (!declared) throw nothing('not a listed group')
  let handle = id.handle
  if (!handle) {
    // Addressed by its DID: the handle its document claims, if it leads back.
    const claimed = (Array.isArray(id.doc?.alsoKnownAs) ? id.doc.alsoKnownAs : []).map((a) => String(a)).find((a) => a.startsWith('at://'))?.slice(5)
    if (claimed && HANDLE.test(claimed)) {
      const back = await quiet(json(buildXrpcUrl('com.atproto.identity.resolveHandle', { handle: claimed }), ctx))
      if (back?.did === id.did) handle = claimed.toLowerCase()
    }
  }
  if (!handle) throw nothing('no handle to say')
  return { card: groupCard({ handle }), avatar: null }
}

// Whoever an invite says is asking, or Nothing: an address anyone can type, so
// only an account that uses the app (its host lists records of ours, as
// services/friendsService.js#loadAccountHere asks) and that no moderator took
// down is ever named.
async function inviterOf(actor, ctx) {
  const id = await identify(actor, ctx)
  const [who, said] = await Promise.all([
    whoIs(id, ctx),
    json(`${id.pds}/xrpc/com.atproto.repo.describeRepo?repo=${q(id.did)}`, ctx),
    standing(id.did, [], ctx),
  ])
  const held = Array.isArray(said?.collections) ? said.collections : []
  if (!held.some((c) => typeof c === 'string' && (c.startsWith(`${NS}.`) || c.startsWith(`${NS_BEFORE}.`)))) throw nothing('not here')
  return { did: id.did, ...who }
}

// Is this account in a challenge, or its maker? Either is public on its page.
// An index that didn't say is no: the card then names nobody.
async function isIn(did, challenge, ctx) {
  const made = splitAtUri(challenge)?.did === did
  return made || (await count('trackerapp_challenge_participant_records', { select: 'challenge_uri', challenge_uri: `eq.${challenge}`, did: `eq.${did}` }, ctx)) > 0
}

async function invitePage(target, ctx) {
  const { to } = target
  if (to?.kind === 'group') return { card: groupInviteCard(await groupPage(to, ctx)), avatar: null }
  // Who it is, where there is a challenge to show without them too: null when
  // nobody can be named, which is settled only where that is the answer.
  const asking = inviterOf(target.actor, ctx)
  if (!to) {
    const who = await asking
    return { card: inviteCard(who), avatar: await picture(who.face, ctx) }
  }
  const [got, who] = await Promise.all([
    challengePage(to, ctx),
    asking.catch((e) => {
      if (!(e instanceof Nothing)) ctx.dim = true
      return null
    }),
  ])
  const named = who && (await isIn(who.did, got.uri, ctx)) ? who : null
  return { card: challengeInviteCard({ card: got.card, person: named?.person }), avatar: named ? await picture(named.face, ctx) : null }
}

// The news about the app (D-68): the app's own account's records, so no
// moderator is asked about them.
const newsPage = async () => ({ card: newsCard() })
async function updatePage(target, ctx) {
  // What may be a record's key: anything else names nothing.
  if (!/^[A-Za-z0-9._:~-]{1,512}$/.test(target.rkey)) throw nothing('no such update')
  const id = await identify(NEWS_OWNER_DID, ctx)
  const update = updateOf(await record(id, STANDARD.document, target.rkey, ctx), { now: ctx.now })
  if (!update) throw nothing('no such update')
  return { card: updateCard(update) }
}

const PAGES = { news: newsPage, update: updatePage, profile: profilePage, tracker: trackerPage, challenge: challengePage, entry: entryPage, group: groupPage, invite: invitePage }

/**
 * An app address as its card.
 *
 * @param {string} address  a path with its query ("/profile/alex.example.com")
 * @param {object} [opts]   `now`; `depth` ('full', or 'words' for a page's
 *                          title and description alone); `budget`, how
 *                          long every read together may take, in ms;
 *                          `fetch` and `env` (the check script's fakes)
 * @returns {Promise<{ target, card, avatar, route, settled }>}
 */
export async function cardFor(address, { now = new Date(), depth = 'full', budget = BUDGET_MS, fetch: fetchImpl = null, env = null } = {}) {
  const target = previewTarget(address)
  const home = (settled) => ({ target, card: homeCard(), avatar: null, route: null, settled })
  const page = PAGES[target.kind]
  if (!page) return home(true)
  const ctx = {
    now,
    depth,
    dim: false,
    until: Date.now() + Math.max(0, Math.min(BUDGET_MS, Number(budget) || 0)),
    fetch: fetchImpl || ((...a) => fetch(...a)),
    appview: appviewOf(env || (typeof process !== 'undefined' ? process.env : null)),
  }
  try {
    const got = await page(target, ctx)
    return { target, card: got.card, avatar: got.avatar || null, route: got.route || null, settled: !ctx.dim }
  } catch (e) {
    return home(e instanceof Nothing)
  }
}
