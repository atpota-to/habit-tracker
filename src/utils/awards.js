// Custom badges, awards and superlatives for challenges and groups (pure): the
// trust rules behind `to.atpota.tracker.badge` (a definition),
// `to.atpota.tracker.award` (giving one to someone) and
// `to.atpota.tracker.badgeIssuers` (who a context trusts). Design and open
// decisions: docs/design/awards.md.
//
// The shape is Bluesky verification's: the giver writes the award in their own
// repo, pointing at the recipient, and whoever reads it decides whether to
// believe it. Here the context decides. A context is a challenge record or a
// group space; its owner (the challenge's author, the space's authority) is
// always trusted, and the owner's badgeIssuers record names anyone else. So:
//
//   - a badge counts when its author is trusted in its context;
//   - an award counts when its giver is trusted in the badge's context, the
//     badge counts, the two agree on the context, and the recipient is in it
//     (a participant or a member), so nobody can be handed a badge by a
//     stranger's made-up challenge and have it shown;
//   - the recipient can hide any award, and blocks drop it both ways.
//
// Records come in the store's shape: { uri, cid?, value, space? }. No React,
// no store, no network (scripts/check-awards.mjs drives it).

import { isSpaceUri, parseSpaceUri } from './spaceUri.js'
import { deterministicRkey } from './tid.js'

export const NS = 'to.atpota.tracker'
export const AWARD_COLLECTIONS = {
  badge: `${NS}.badge`,
  award: `${NS}.award`,
  badgeIssuers: `${NS}.badgeIssuers`,
}
const CHALLENGE = `${NS}.challenge`
const GROUP_SPACE = `${NS}.group`

export const BADGE_KINDS = ['badge', 'award', 'superlative']
/** An unknown kind (the set is open) reads as a plain badge. */
export const kindOf = (badge) => (BADGE_KINDS.includes(badge?.value?.kind) ? badge.value.kind : 'badge')

/* ==========================================================================
   Addresses
   ========================================================================== */

/** The DID that wrote a record, from its public or space-form URI. */
export function authorOf(uri) {
  if (typeof uri !== 'string' || !uri.startsWith('at://')) return null
  if (isSpaceUri(uri)) return parseSpaceUri(uri)?.did || null
  return uri.slice(5).split('/')[0] || null
}

/**
 * What a context URI names and who owns it.
 *   challenge (public or inside a space) → its author
 *   a group space URI                    → the space's authority
 * Anything else → { kind: null, owner: null }: no badge can count there.
 */
export function contextOf(uri) {
  const none = { kind: null, owner: null, space: null }
  if (typeof uri !== 'string') return none
  if (isSpaceUri(uri)) {
    const p = parseSpaceUri(uri)
    if (!p) return none
    if (!p.collection) {
      return p.type === GROUP_SPACE ? { kind: 'group', owner: p.authority, space: p.spaceUri } : none
    }
    return p.collection === CHALLENGE ? { kind: 'challenge', owner: p.did, space: p.spaceUri } : none
  }
  const [did, collection, rkey] = uri.slice(5).split('/')
  if (uri.startsWith('at://') && did && collection === CHALLENGE && rkey) {
    return { kind: 'challenge', owner: did, space: null }
  }
  return none
}

/** The one badgeIssuers rkey per context, so re-saving the list upserts. */
export const issuersRkey = (contextUri) => deterministicRkey(`badgeIssuers|${contextUri}`)

/**
 * Where a context's badges, awards and issuer list must be written: the
 * space when the context lives in one (the leak rule, docs/SPACES.md: a
 * public record naming a space URI would publish the space), else the
 * public repo. Pictures need public blobs, which a space can't hold yet.
 */
export function placementFor(contextUri) {
  const c = contextOf(contextUri)
  return { space: c.space, images: !c.space }
}

/* ==========================================================================
   Trust
   ========================================================================== */

/**
 * The DIDs trusted to define and give badges in a context: its owner, plus
 * the issuers on the owner's badgeIssuers record for it. A list written by
 * anyone else, or for another context, is ignored; with several, the newest.
 */
export function trustedIssuers(contextUri, issuerRecords = []) {
  const { owner } = contextOf(contextUri)
  const out = new Set()
  if (!owner) return out
  out.add(owner)
  const mine = (issuerRecords || [])
    .filter((r) => r?.value?.context === contextUri && authorOf(r.uri) === owner)
    .sort((a, b) => stamp(b.value) - stamp(a.value))
  for (const did of mine[0]?.value?.issuers || []) {
    if (typeof did === 'string' && did.startsWith('did:')) out.add(did)
  }
  return out
}

function stamp(v) {
  const t = Date.parse(v?.updatedAt || v?.createdAt || '')
  return Number.isFinite(t) ? t : 0
}

/** Does this definition count? { ok, reason } with reason in 'no-context' | 'untrusted'. */
export function badgeCounts(badge, trusted) {
  const ctx = badge?.value?.context
  if (!contextOf(ctx).owner) return { ok: false, reason: 'no-context' }
  if (!trusted?.has(authorOf(badge.uri))) return { ok: false, reason: 'untrusted' }
  return { ok: true, reason: null }
}

/**
 * Does this award count? `badges` maps badge URI → record; `trusted` is
 * trustedIssuers(context); `members` is a Set of the context's participant or
 * member DIDs; `blocked` a Set of DIDs blocked either way with the viewer.
 * { ok, reason, changed } where reason is one of 'untrusted-giver',
 * 'badge-missing', 'badge-untrusted', 'context-mismatch', 'not-member',
 * 'after-archive', 'blocked'; `changed` says the definition has been renamed
 * or re-pictured since (the award still counts and shows its snapshot).
 */
export function awardCounts(award, { badges = {}, trusted, members, blocked } = {}) {
  const v = award?.value || {}
  const giver = authorOf(award?.uri)
  const no = (reason) => ({ ok: false, reason, changed: false })
  if (blocked && (blocked.has(giver) || blocked.has(v.subject))) return no('blocked')
  if (!trusted?.has(giver)) return no('untrusted-giver')
  const badge = badges[v.badge]
  if (!badge) return no('badge-missing')
  if (!badgeCounts(badge, trusted).ok) return no('badge-untrusted')
  if (badge.value.context !== v.context) return no('context-mismatch')
  if (!members?.has(v.subject)) return no('not-member')
  const archived = Date.parse(badge.value.archivedAt || '')
  if (Number.isFinite(archived) && Date.parse(v.createdAt || '') > archived) return no('after-archive')
  const changed = badge.value.name !== v.name || blobCid(badge.value.image) !== blobCid(v.image)
  return { ok: true, reason: null, changed }
}

function blobCid(b) {
  return b?.ref?.$link || b?.ref?.toString?.() || b?.cid || null
}

/* ==========================================================================
   Reading a context
   ========================================================================== */

/**
 * Everything a context's page shows, from the records read for it.
 *   { trusted, badges: [{ badge, kind, holders: [{ did, award, changed }] }], ignored }
 * A superlative has one holder per period: the newest counting award in it.
 * `hidden` maps a recipient DID → Set of award URIs they hid. `ignored`
 * counts what didn't count, by reason, so a screen can say "2 not shown".
 */
export function readContext(contextUri, records = {}, { members, blocked, hidden = {} } = {}) {
  const trusted = trustedIssuers(contextUri, records.issuers)
  const ignored = {}
  const skip = (reason) => { ignored[reason] = (ignored[reason] || 0) + 1 }
  const counting = (records.badges || []).filter((b) => b?.value?.context === contextUri && badgeCounts(b, trusted).ok)
  const badges = Object.fromEntries(counting.map((b) => [b.uri, b]))
  const byBadge = new Map(counting.map((b) => [b.uri, []]))
  for (const a of records.awards || []) {
    if (a?.value?.context !== contextUri) continue
    const r = awardCounts(a, { badges, trusted, members, blocked })
    if (!r.ok) { skip(r.reason); continue }
    if (hidden[a.value.subject]?.has(a.uri)) { skip('hidden'); continue }
    byBadge.get(a.value.badge).push({ did: a.value.subject, award: a, changed: r.changed })
  }
  const out = counting
    .slice()
    .sort((x, y) => stamp(x.value) - stamp(y.value))
    .map((badge) => {
      const kind = kindOf(badge)
      let holders = byBadge.get(badge.uri).sort((x, y) => stamp(y.award.value) - stamp(x.award.value))
      if (kind === 'superlative') {
        const seen = new Set()
        holders = holders.filter((h) => {
          const p = h.award.value.period || ''
          if (seen.has(p)) return false
          seen.add(p)
          return true
        })
      } else {
        // One person holds a badge once, whoever gave it first stands.
        const seen = new Map()
        for (const h of holders.slice().reverse()) if (!seen.has(h.did)) seen.set(h.did, h)
        holders = holders.filter((h) => seen.get(h.did) === h)
      }
      return { badge, kind, holders }
    })
  return { trusted, badges: out, ignored }
}

/** The awards one person holds across the contexts read, newest first. */
export function awardsHeldBy(did, contexts = []) {
  const out = []
  for (const c of contexts) {
    for (const b of c?.badges || []) {
      for (const h of b.holders) if (h.did === did) out.push({ ...h, badge: b.badge, kind: b.kind })
    }
  }
  return out.sort((x, y) => stamp(y.award.value) - stamp(x.award.value))
}

/* ==========================================================================
   Writing
   ========================================================================== */

/** Who may make and give badges here? The owner, or a listed issuer. */
export const canIssue = (did, contextUri, issuerRecords) => trustedIssuers(contextUri, issuerRecords).has(did)

/** The badge record a draft writes. `image` is an uploaded blob ref, never for a space context. */
export function buildBadgeRecord(draft = {}, contextUri, now = new Date()) {
  const { images } = placementFor(contextUri)
  const rec = {
    context: contextUri,
    name: String(draft.name || '').trim(),
    kind: BADGE_KINDS.includes(draft.kind) ? draft.kind : 'badge',
    createdAt: now.toISOString(),
  }
  const desc = String(draft.description || '').trim()
  if (desc) rec.description = desc
  if (draft.icon) rec.icon = draft.icon
  if (draft.color) rec.color = draft.color
  if (images && draft.image) {
    rec.image = draft.image
    if (draft.imageAlt) rec.imageAlt = draft.imageAlt
  }
  return rec
}

/** The award record that gives `badge` to `subject`, snapshotting its name and picture. */
export function buildAwardRecord(badge, subject, { citation, period } = {}, now = new Date()) {
  const v = badge?.value || {}
  const rec = {
    badge: badge.uri,
    context: v.context,
    subject,
    name: v.name,
    createdAt: now.toISOString(),
  }
  if (v.image) rec.image = v.image
  if (v.icon) rec.icon = v.icon
  const c = String(citation || '').trim()
  if (c) rec.citation = c
  if (kindOf(badge) === 'superlative' && period) rec.period = period
  return rec
}

/** The issuer list record for a context: the listed DIDs once each, never the owner. */
export function buildIssuersRecord(contextUri, dids = [], prev = null, now = new Date()) {
  const { owner } = contextOf(contextUri)
  const issuers = [...new Set((dids || []).filter((d) => typeof d === 'string' && d.startsWith('did:') && d !== owner))]
  const iso = now.toISOString()
  return { context: contextUri, issuers, createdAt: prev?.createdAt || iso, updatedAt: iso }
}
