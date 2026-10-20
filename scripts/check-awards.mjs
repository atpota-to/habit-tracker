#!/usr/bin/env node
/**
 * check-awards — asserts utils/awards.js, the trust rules behind custom
 * badges, awards and superlatives for challenges and groups
 * (docs/design/awards.md): who a context trusts, which definitions and
 * awards count, superlative holders, the leak rule and the records written.
 *
 *   node scripts/check-awards.mjs     → exits 0, prints a line per check
 */
const A = await import('../src/utils/awards.js')

let failed = 0
let passed = 0
function check(name, fn) {
  try {
    fn()
    passed++
    console.log(`ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e.message}`)
  }
}
function eq(a, b, msg = '') {
  const x = JSON.stringify(a)
  const y = JSON.stringify(b)
  if (x !== y) throw new Error(`${msg ? `${msg}: ` : ''}expected ${y}, got ${x}`)
}

const OWNER = 'did:plc:owner'
const COACH = 'did:plc:coach'
const ALEX = 'did:plc:alex'
const JONAS = 'did:plc:jonas'
const STRANGER = 'did:plc:stranger'
const CH = `at://${OWNER}/to.atpota.tracker.challenge/3kch`
const GROUP = `at://${OWNER}/space/to.atpota.tracker.group/3kgr`
const pub = (did, coll, rkey, value) => ({ uri: `at://${did}/to.atpota.tracker.${coll}/${rkey}`, value })
const inSpace = (did, coll, rkey, value) => ({ uri: `${GROUP}/${did}/to.atpota.tracker.${coll}/${rkey}`, value, space: GROUP })
const T = (d) => `2026-10-${String(d).padStart(2, '0')}T12:00:00.000Z`
const blob = (cid) => ({ $type: 'blob', ref: { $link: cid }, mimeType: 'image/png', size: 100 })

check('contextOf: a public challenge is owned by its author', () => {
  eq(A.contextOf(CH), { kind: 'challenge', owner: OWNER, space: null })
})
check('contextOf: a group space is owned by its authority', () => {
  eq(A.contextOf(GROUP), { kind: 'group', owner: OWNER, space: GROUP })
})
check('contextOf: a challenge in a space keeps its space', () => {
  eq(A.contextOf(`${GROUP}/${COACH}/to.atpota.tracker.challenge/3k`), { kind: 'challenge', owner: COACH, space: GROUP })
})
check('contextOf: a tracker, a personal space or junk is no context', () => {
  eq(A.contextOf(`at://${OWNER}/to.atpota.tracker.number/3k`).kind, null)
  eq(A.contextOf(`at://${OWNER}/space/to.atpota.tracker.personal/self`).kind, null)
  eq(A.contextOf('nope').kind, null)
})
check('authorOf reads both URI forms', () => {
  eq(A.authorOf(`at://${ALEX}/to.atpota.tracker.award/1`), ALEX)
  eq(A.authorOf(`${GROUP}/${ALEX}/to.atpota.tracker.award/1`), ALEX)
})

const issuersByOwner = pub(OWNER, 'badgeIssuers', 'k', { context: CH, issuers: [COACH], createdAt: T(1) })
const issuersByStranger = pub(STRANGER, 'badgeIssuers', 'k', { context: CH, issuers: [STRANGER, JONAS], createdAt: T(2) })
check('trustedIssuers: the owner, plus the owner’s list only', () => {
  eq([...A.trustedIssuers(CH, [issuersByOwner, issuersByStranger])].sort(), [COACH, OWNER].sort())
})
check('trustedIssuers: the newest of the owner’s lists wins', () => {
  const newer = pub(OWNER, 'badgeIssuers', 'k2', { context: CH, issuers: [JONAS], createdAt: T(1), updatedAt: T(5) })
  eq([...A.trustedIssuers(CH, [issuersByOwner, newer])].sort(), [JONAS, OWNER].sort())
})
check('trustedIssuers: a list for another context is ignored', () => {
  const other = pub(OWNER, 'badgeIssuers', 'k3', { context: `at://${OWNER}/to.atpota.tracker.challenge/other`, issuers: [JONAS], createdAt: T(9) })
  eq([...A.trustedIssuers(CH, [other])], [OWNER])
})

const early = pub(OWNER, 'badge', 'b1', { context: CH, name: 'Early bird', kind: 'badge', image: blob('cidA'), createdAt: T(1) })
const rain = pub(COACH, 'badge', 'b2', { context: CH, name: 'Runs in the rain', kind: 'superlative', createdAt: T(2) })
const fake = pub(STRANGER, 'badge', 'b3', { context: CH, name: 'Fake', kind: 'award', createdAt: T(3) })
const trusted = A.trustedIssuers(CH, [issuersByOwner])
check('badgeCounts: owner and listed issuer yes, a stranger no', () => {
  eq(A.badgeCounts(early, trusted).ok, true)
  eq(A.badgeCounts(rain, trusted).ok, true)
  eq(A.badgeCounts(fake, trusted), { ok: false, reason: 'untrusted' })
})
check('kindOf: an unknown kind reads as badge', () => {
  eq(A.kindOf({ value: { kind: 'medal' } }), 'badge')
  eq(A.kindOf(rain), 'superlative')
})

const badges = Object.fromEntries([early, rain, fake].map((b) => [b.uri, b]))
const members = new Set([OWNER, COACH, ALEX, JONAS])
const award = (giver, rkey, badge, subject, extra = {}) =>
  pub(giver, 'award', rkey, { badge: badge.uri, context: CH, subject, name: badge.value.name, ...(badge.value.image ? { image: badge.value.image } : {}), createdAt: T(10), ...extra })

check('awardCounts: a trusted giver, a counting badge, a member', () => {
  eq(A.awardCounts(award(COACH, 'a1', early, ALEX), { badges, trusted, members }), { ok: true, reason: null, changed: false })
})
check('awardCounts: each refusal has its reason', () => {
  const opts = { badges, trusted, members }
  eq(A.awardCounts(award(STRANGER, 'a', early, ALEX), opts).reason, 'untrusted-giver')
  eq(A.awardCounts(award(OWNER, 'a', fake, ALEX), opts).reason, 'badge-untrusted')
  eq(A.awardCounts(award(OWNER, 'a', early, STRANGER), opts).reason, 'not-member')
  eq(A.awardCounts(award(OWNER, 'a', early, ALEX, { context: GROUP }), opts).reason, 'context-mismatch')
  eq(A.awardCounts(award(OWNER, 'a', early, ALEX, { badge: 'at://x/y/z' }), opts).reason, 'badge-missing')
  eq(A.awardCounts(award(OWNER, 'a', early, ALEX), { ...opts, blocked: new Set([ALEX]) }).reason, 'blocked')
})
check('awardCounts: a renamed badge still counts, marked changed', () => {
  const renamed = { ...early, value: { ...early.value, name: 'Dawn patrol' } }
  eq(A.awardCounts(award(OWNER, 'a', early, ALEX), { badges: { [early.uri]: renamed }, trusted, members }), { ok: true, reason: null, changed: true })
})
check('awardCounts: given after the badge was archived does not count', () => {
  const archived = { ...early, value: { ...early.value, archivedAt: T(5) } }
  eq(A.awardCounts(award(OWNER, 'a', early, ALEX), { badges: { [early.uri]: archived }, trusted, members }).reason, 'after-archive')
})

check('readContext: holders, one per person, superlative one per period', () => {
  const awards = [
    award(OWNER, 'a1', early, ALEX, { createdAt: T(10) }),
    award(COACH, 'a2', early, ALEX, { createdAt: T(11) }), // a second give: Alex holds it once
    award(COACH, 'a3', early, JONAS, { createdAt: T(12) }),
    award(COACH, 'r1', rain, ALEX, { period: '2026-10-01/2026-10-31', createdAt: T(13) }),
    award(COACH, 'r2', rain, JONAS, { period: '2026-10-01/2026-10-31', createdAt: T(14) }), // newest holds October
    award(COACH, 'r3', rain, ALEX, { period: '2026-09-01/2026-09-30', createdAt: T(15) }),
    award(STRANGER, 'x', early, ALEX),
    award(OWNER, 'y', fake, ALEX),
  ]
  const r = A.readContext(CH, { issuers: [issuersByOwner], badges: [early, rain, fake], awards }, { members })
  eq(r.badges.map((b) => b.badge.value.name), ['Early bird', 'Runs in the rain'])
  eq(r.badges[0].holders.map((h) => [h.did, h.award.uri.split('/').pop()]), [[JONAS, 'a3'], [ALEX, 'a1']])
  eq(r.badges[1].holders.map((h) => [h.did, h.award.value.period]), [[ALEX, '2026-09-01/2026-09-30'], [JONAS, '2026-10-01/2026-10-31']])
  eq(r.ignored, { 'untrusted-giver': 1, 'badge-missing': 1 })
})
check('readContext: a hidden award drops off and is counted as hidden', () => {
  const a = award(OWNER, 'a1', early, ALEX)
  const r = A.readContext(CH, { badges: [early], awards: [a] }, { members, hidden: { [ALEX]: new Set([a.uri]) } })
  eq(r.badges[0].holders, [])
  eq(r.ignored, { hidden: 1 })
})
check('awardsHeldBy: across contexts, newest first', () => {
  const r = A.readContext(CH, { issuers: [issuersByOwner], badges: [early, rain], awards: [award(OWNER, 'a1', early, ALEX, { createdAt: T(3) }), award(OWNER, 'r', rain, ALEX, { createdAt: T(4) })] }, { members })
  eq(A.awardsHeldBy(ALEX, [r]).map((h) => h.badge.value.name), ['Runs in the rain', 'Early bird'])
})

check('a group space context: records in the space, no pictures', () => {
  eq(A.placementFor(GROUP), { space: GROUP, images: false })
  eq(A.placementFor(CH), { space: null, images: true })
  const gb = inSpace(OWNER, 'badge', 'g1', { context: GROUP, name: 'MVP', kind: 'award', createdAt: T(1) })
  const ga = inSpace(OWNER, 'award', 'g2', { badge: gb.uri, context: GROUP, subject: ALEX, name: 'MVP', createdAt: T(2) })
  const r = A.readContext(GROUP, { badges: [gb], awards: [ga] }, { members })
  eq(r.badges[0].holders.map((h) => h.did), [ALEX])
})
check('buildBadgeRecord: drops the picture for a space context', () => {
  const rec = A.buildBadgeRecord({ name: ' MVP ', kind: 'award', image: blob('c'), imageAlt: 'a cup' }, GROUP, new Date(T(1)))
  eq(rec, { context: GROUP, name: 'MVP', kind: 'award', createdAt: T(1) })
  eq(A.buildBadgeRecord({ name: 'MVP', kind: 'medal', image: blob('c') }, CH, new Date(T(1))).image.ref.$link, 'c')
  eq(A.buildBadgeRecord({ name: 'MVP', kind: 'medal' }, CH, new Date(T(1))).kind, 'badge')
})
check('buildAwardRecord: snapshots name and picture; period only for a superlative', () => {
  eq(A.buildAwardRecord(early, ALEX, { citation: ' first out ', period: 'x' }, new Date(T(9))), {
    badge: early.uri, context: CH, subject: ALEX, name: 'Early bird', createdAt: T(9), image: blob('cidA'), citation: 'first out',
  })
  eq(A.buildAwardRecord(rain, ALEX, { period: '2026-10-01/2026-10-31' }, new Date(T(9))).period, '2026-10-01/2026-10-31')
})
check('buildIssuersRecord: once each, never the owner, keeps createdAt', () => {
  eq(A.buildIssuersRecord(CH, [COACH, COACH, OWNER, 'junk'], { createdAt: T(1) }, new Date(T(2))), {
    context: CH, issuers: [COACH], createdAt: T(1), updatedAt: T(2),
  })
})
check('canIssue', () => {
  eq(A.canIssue(COACH, CH, [issuersByOwner]), true)
  eq(A.canIssue(JONAS, CH, [issuersByOwner]), false)
})
const rk1 = await A.issuersRkey(CH)
const rk2 = await A.issuersRkey(CH)
check('issuersRkey is stable per context', () => {
  eq(rk1, rk2)
  eq(rk1.length, 13)
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
