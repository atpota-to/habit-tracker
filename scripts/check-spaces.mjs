#!/usr/bin/env node
/**
 * check-spaces: asserts the private spaces and groups data layer on the
 * October 29 2026 spaces alpha (docs/SPACES.md, design D-24): the words and
 * decisions behind Settings → Private spaces, New group, a group page and
 * its standings and someone else's tracker in a space (utils/spacesView.js),
 * and the store and services under them.
 *
 *   - the three space declarations against constants/spaces.js (byte for
 *     byte), the membership record, the policies, the group kinds
 *     (groupKindOf, hostedSpaceUri) and a member record's key
 *     (recordKeyToDid);
 *   - which gate failed, in plain words (this app's server, a sign-in that
 *     predates spaces or doesn't cover them, a sign-in server that refused
 *     them, the account's host, no answer), and what a re-check says;
 *   - the probe's classification (404, 501 and MethodNotImplemented are the
 *     host; a ScopeMissingError the sign-in; anything else no answer), and
 *     that every listSpaces names its spaceType (the fake agent refuses an
 *     unfiltered call, as typed grants do);
 *   - the Settings row's value, the personal space and both kinds of group
 *     rows, a group's privacy lead, its refusal words, a hosted group not
 *     added yet, the lookup's line, an invitee's line;
 *   - a new group's draft, making it step by step in the order space →
 *     name → people (you never added), what a half-made group is missing;
 *   - the store against a fake agent and a fake group host: the three
 *     filtered listings, createGroupSteps, refreshSpaces' answers, a failed
 *     listing keeping what it had, joinGroup, refusals noted per space,
 *     writableGroups, the hosted lookup only when asked, a stuck or
 *     forbidden add, a lookup a host didn't fully answer keeping what it
 *     didn't mention, an opened group link's row, a space written to while
 *     a listing was out, and your own hosted records never depending on the
 *     host;
 *   - who is in a group: the authority first, the owner seeing who hasn't
 *     joined, everyone else only who has (loadGroupMembers);
 *   - readSpace and groupHost throwing on a refusal, the capabilities read
 *     defensively, a failed sign-in's description on the way back;
 *   - a group board as Standings rows against the preview fixture, and a
 *     member scored only from their own tracker and entries (space-board-1);
 *     the field read in two narrow reads, participants first, then entries
 *     and trackers only from those who count with their own (FE5, D5);
 *   - a failed read of your own records naming the code that closes the
 *     space (failedCode, D6); a session answer that couldn't read the
 *     granted scope kept as unknown, never "not granted" (FE1, D4);
 *   - a challenge link into a group not opened yet stays unread (D1), and
 *     an account where spaces don't work never asks to open a group link
 *     (D7);
 *   - the tracker store: one load at a cold start with spaces (space-1),
 *     the space lane (a held space op never blocks public ones, and a host
 *     without spaces holds it too), the held words, and a write into a
 *     group closed to you refused;
 *   - every reason a space tracker can't be shown has its own line, and a
 *     lapsed sign-in isn't called a refusal;
 *   - no copy here carries an em dash, "PDS", "encrypted" or the word
 *     "private" outside "A private space" / "private space(s)" and the
 *     group's own noun ("A private group", D12's "Private groups").
 *
 *   node scripts/check-spaces.mjs     → exits 0, prints a line per group
 */
import { spawnSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

if (process.env.CHECK_SPACES_CHILD !== '1') {
  const r = spawnSync(process.execPath, [fileURLToPath(import.meta.url), ...process.argv.slice(2)], {
    stdio: 'inherit',
    env: { ...process.env, CHECK_SPACES_CHILD: '1', TZ: 'Europe/London', LC_ALL: 'en_GB.UTF-8', LANG: 'en_GB.UTF-8' },
  })
  process.exit(r.status ?? 1)
}

const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..')

// A browser's storage, for the stores' caches (and so they read back).
function fakeStorage() {
  const m = new Map()
  return { getItem: (k) => (m.has(k) ? m.get(k) : null), setItem: (k, v) => m.set(k, String(v)), removeItem: (k) => m.delete(k), clear: () => m.clear(), _m: m }
}
const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
put('localStorage', fakeStorage())
put('navigator', { onLine: true })

const V = await import('../src/utils/spacesView.js')
const C = await import('../src/utils/spacesCreate.js')
const U = await import('../src/utils/spaceUri.js')
const K = await import('../src/constants/spaces.js')
const { SPACE_COPY, SPACE_TYPES, SPACE_COLLECTIONS, POLICY, MEMBER_COLLECTION } = K
const { NS, TRACKER_COLLECTIONS } = await import('../src/services/trackerService.js')
const svc = await import('../src/services/spaceService.js')
const oauth = await import('../oauth-client-backend.js')
const authWords = await import('../src/screens/auth/authWords.js')
const syncStore = await import('../src/state/syncStore.js')
const { buildSpaceFixture, PREVIEW_DID, ARTBOARD_NOW } = await import('./preview/fixture.mjs')
const { challengeProgressFor, rankParticipants } = await import('../src/utils/challenge.js')
const { deriveGoalStatus } = await import('../src/utils/goals.js')
const { substrateOf } = await import('../src/constants/kinds.js')
const { rankRows, splitMembers } = await import('../src/utils/groups.js')

let failed = 0
let passed = 0
function check(name, fn) {
  try {
    fn()
    passed++
  } catch (e) {
    failed++
    console.error(`  ✗ ${name}\n      ${e.message}`)
  }
}
function eq(a, b, what = '') {
  const A = JSON.stringify(a)
  const B = JSON.stringify(b)
  if (A !== B) throw new Error(`${what}\n        got      ${A}\n        expected ${B}`)
}
function ok(v, what) {
  if (!v) throw new Error(what || 'expected truthy')
}
const group = (title, fn) => {
  const before = failed
  fn()
  console.log(`${failed === before ? '✓' : '✗'} ${title}`)
}
const settle = (ms = 20) => new Promise((r) => setTimeout(r, ms))

// Every user-facing string the module returns, for the copy checks at the end.
const said = []
const keep = (x) => {
  if (typeof x === 'string') said.push(x)
  else if (x && typeof x === 'object') Object.values(x).forEach(keep)
  return x
}

const lexicon = (id) => JSON.parse(readFileSync(path.join(ROOT, 'lexicons', `${id}.json`), 'utf8'))

group('the three space types, as declared', () => {
  check('SPACE_TYPES names the three declarations', () => {
    eq(Object.values(SPACE_TYPES), [`${NS}.personal`, `${NS}.group`, `${NS}.hostedGroup`])
    for (const id of Object.values(SPACE_TYPES)) eq(lexicon(id).defs.main.type, 'space', id)
  })
  check('SPACE_COLLECTIONS mirrors each declaration byte for byte', () => {
    for (const id of Object.values(SPACE_TYPES)) eq(SPACE_COLLECTIONS[id], lexicon(id).defs.main.collections, id)
  })
  check('the keys: personal and a hosted group are self, an app-made group a TID', () => {
    eq(lexicon(SPACE_TYPES.personal).defs.main.key, 'literal:self')
    eq(lexicon(SPACE_TYPES.group).defs.main.key, 'tid')
    eq(lexicon(SPACE_TYPES.hostedGroup).defs.main.key, 'literal:self')
  })
  check('a hosted group holds the group’s collections, without membership', () => {
    eq(SPACE_COLLECTIONS[SPACE_TYPES.hostedGroup], SPACE_COLLECTIONS[SPACE_TYPES.group].filter((c) => c !== TRACKER_COLLECTIONS.membership))
    ok(K.spaceAcceptsCollection(SPACE_TYPES.group, TRACKER_COLLECTIONS.membership), 'the group type takes a membership record')
    ok(!K.spaceAcceptsCollection(SPACE_TYPES.hostedGroup, TRACKER_COLLECTIONS.membership), 'a hosted group doesn’t')
    ok(!K.spaceAcceptsCollection(SPACE_TYPES.personal, TRACKER_COLLECTIONS.challenge), 'nor does the personal space hold challenges')
  })
  check('the membership record: key self, createdAt required, its NSID in TRACKER_COLLECTIONS', () => {
    const m = lexicon(`${NS}.membership`).defs.main
    eq([m.type, m.key, m.record.required], ['record', 'literal:self', ['createdAt']])
    eq(TRACKER_COLLECTIONS.membership, `${NS}.membership`)
  })
  check('every declaration says it isn’t encryption', () => {
    for (const id of Object.values(SPACE_TYPES)) ok(/not encryption/i.test(lexicon(id).defs.main.description), id)
    ok(!/simplespace/i.test(Object.values(SPACE_TYPES).map((id) => lexicon(id).defs.main.description).join(' ')), 'no simplespace left in the declarations')
  })
  check('the policies are the Oct 29 unions', () => {
    eq(POLICY.personal, { $type: 'com.atproto.personalspace.policy' })
    eq(POLICY.group, { $type: 'com.atproto.memberspace.policy', publishMembers: true })
    eq(MEMBER_COLLECTION, 'com.atproto.memberspace.member')
  })
  check('group kinds from the type alone, and the literal copy agrees with SPACE_TYPES', () => {
    eq(U.groupKindOf(U.buildSpaceUri('did:plc:a', SPACE_TYPES.group, '3kabc')), 'own')
    eq(U.groupKindOf(U.buildSpaceUri('did:plc:g', SPACE_TYPES.hostedGroup, 'self')), 'hosted')
    eq(U.groupKindOf(U.buildSpaceUri('did:plc:a', SPACE_TYPES.personal, 'self')), null)
    eq(U.groupKindOf('at://did:plc:a/space/com.example.other/self'), null, 'another app’s type is no group')
    eq(U.groupKindOf('at://did:plc:a/to.atpota.tracker.number/x'), null)
    eq([K.isGroupSpaceType(SPACE_TYPES.group), K.isGroupSpaceType(SPACE_TYPES.hostedGroup), K.isGroupSpaceType(SPACE_TYPES.personal)], [true, true, false])
  })
  check('a hosted group’s space URI is known before it exists', () => {
    eq(U.hostedSpaceUri('did:plc:grp'), `at://did:plc:grp/space/${NS}.hostedGroup/self`)
    eq(U.hostedSpaceUri('rainshadow.example'), null, 'a handle is no authority')
  })
  check('a member record’s key and back (a did:web port is unencoded there)', () => {
    eq(U.recordKeyToDid('did:web:localhost:2583'), 'did:web:localhost%3A2583')
    eq(U.didToRecordKey('did:web:localhost%3A2583'), 'did:web:localhost:2583')
    eq(U.recordKeyToDid('did:plc:abc123'), 'did:plc:abc123')
    eq(U.recordKeyToDid('did:web:example.com'), 'did:web:example.com')
    for (const d of ['did:plc:x', 'did:web:a.example', 'did:web:localhost%3A4000']) eq(U.recordKeyToDid(U.didToRecordKey(d)), d, d)
  })
})

group('the gates, in plain words', () => {
  check('checking while nothing is known', () => {
    eq(V.spaceGate({ status: 'idle' }).state, 'checking')
    eq(V.spaceGate({ status: 'checking' }).state, 'checking')
  })
  check('ready once both gates pass, even mid re-check', () => {
    eq(V.spaceGate({ status: 'ready', supported: true }).state, 'ready')
    eq(V.spaceGate({ status: 'checking', supported: true }).state, 'ready')
  })
  check('env-off: this app’s server, and sign out and back in once it does', () => {
    const g = keep(V.spaceGate({ status: 'unsupported', supported: false, reason: 'env-off' }))
    eq([g.state, g.reason, g.canRecheck], ['off', 'env-off', false])
    ok(/this app’s server/i.test(g.line), g.line)
    ok(/sign out and back in/.test(g.after), g.after)
    eq(V.spaceGate({ status: 'unsupported', reason: 'backend' }).reason, 'env-off', 'the old word reads the same')
  })
  check('not-granted and scope: sign out and back in, nothing a check can change', () => {
    for (const reason of ['not-granted', 'scope']) {
      const g = keep(V.spaceGate({ status: 'unsupported', reason }))
      eq([g.reason, g.canRecheck], [reason, false])
      ok(/Sign out and back in/.test(g.after || ''), `${reason}: ${g.after}`)
    }
  })
  check('refused: the sign-in server; signing in again only once it allows them (FE2: a way back)', () => {
    const g = keep(V.spaceGate({ status: 'unsupported', reason: 'refused' }))
    eq([g.reason, g.canRecheck], ['refused', false])
    ok(/sign-in server doesn’t allow this yet/.test(g.line), g.line)
    ok(/^Once it does, sign out and back in/.test(g.after || ''), `the way back waits on the server, never “sign in again” alone: ${g.after}`)
  })
  check('pds: the account’s server, and a check may change it', () => {
    const g = keep(V.spaceGate({ status: 'unsupported', supported: false, reason: 'pds' }))
    eq([g.reason, g.canRecheck], ['pds', true])
    ok(/server that hosts your account/.test(g.line), g.line)
    eq(g.after, undefined, 'nothing to do but wait')
  })
  check('no answer: the check, not the server, and offline', () => {
    const on = keep(V.spaceGate({ status: 'unsupported', supported: false, reason: null }, { online: true }))
    const off = keep(V.spaceGate({ status: 'unsupported', supported: false, reason: null }, { online: false }))
    eq([on.reason, on.canRecheck], [null, true])
    eq(on.line, 'The check didn’t get an answer. Check again in a moment.')
    ok(/offline/.test(off.line), off.line)
    eq(on.after, undefined, 'no sign-out hint without a refusal')
  })
  check('a refused check (401, 403, a scope) says sign out and back in', () => {
    for (const sp of [{ errorStatus: 401 }, { errorStatus: 403 }, { error: 'InsufficientScope: missing space scope' }]) {
      const g = keep(V.spaceGate({ status: 'unsupported', supported: false, reason: null, ...sp }))
      ok(/sign out and back in/.test(g.after || ''), JSON.stringify(sp))
    }
    eq(V.spaceGate({ status: 'unsupported', reason: null, errorStatus: 503 }).after, undefined, 'a 503 is just no answer')
  })
  check('a re-check says only what changed', () => {
    const offPds = V.spaceGate({ status: 'unsupported', reason: 'pds' })
    const ready = V.spaceGate({ status: 'ready', supported: true })
    const nothing = keep(V.recheckWords(offPds, { status: 'unsupported', reason: 'pds' }, { answered: true }))
    eq(nothing, { text: 'Checked. Nothing has changed.', quiet: false })
    eq(keep(V.recheckWords(offPds, { status: 'ready', supported: true }, { answered: true })), { text: 'Checked. Private spaces work here now.', quiet: true })
    eq(keep(V.recheckWords(ready, { status: 'unsupported', reason: 'pds' }, { answered: true })), { text: 'Checked. Your account’s server doesn’t offer them yet.', quiet: true })
  })
  check('a re-check with no answer never says it worked', () => {
    const ready = V.spaceGate({ status: 'ready', supported: true })
    eq(keep(V.recheckWords(ready, { status: 'ready', supported: true }, { answered: false })), { text: 'Couldn’t check just now. Try again in a moment.', quiet: false })
    const unknown = V.spaceGate({ status: 'unsupported', reason: null })
    eq(keep(V.recheckWords(unknown, { status: 'unsupported', reason: null }, { answered: false })).text, 'Still no answer. Try again in a moment.')
    eq(V.recheckWords({}, { status: 'checking' }).text, '')
  })
})

// ---- the probe, against fake clients ----

const ME = 'did:plc:me'
const probeClient = (listSpaces, caps = { spaces: true }) => ({ agent: { com: { atproto: { space: { listSpaces } } } }, capabilities: caps, session: { did: ME } })
const xrpcError = (status, code, message = code || 'error') => Object.assign(new Error(message), { status, code })
const P = {}
{
  svc.resetSupportCache(ME)
  const asked = []
  const answer = (err) => async (params) => {
    asked.push(params)
    if (err) throw err
    return { data: { spaces: [] } }
  }
  P.yes = await svc.probeSupport(probeClient(answer(null)), { force: true })
  P.yesAsked = asked.at(-1)
  P[404] = await svc.probeSupport(probeClient(answer(xrpcError(404))), { force: true })
  P[501] = await svc.probeSupport(probeClient(answer(xrpcError(501, 'MethodNotImplemented'))), { force: true })
  P.mni = await svc.probeSupport(probeClient(answer(xrpcError(400, 'MethodNotImplemented'))), { force: true })
  P.invalid = await svc.probeSupport(probeClient(answer(xrpcError(400, 'InvalidRequest'))), { force: true })
  P.scope = await svc.probeSupport(probeClient(answer(xrpcError(403, 'ScopeMissingError', 'Missing required scope "space:…"'))), { force: true })
  P.scopeMsg = await svc.probeSupport(probeClient(answer(xrpcError(403, undefined, 'Missing required scope "space:x"'))), { force: true })
  P[500] = await svc.probeSupport(probeClient(answer(xrpcError(500, 'InternalServerError'))), { force: true })
  P.net = await svc.probeSupport(probeClient(answer(Object.assign(new Error('fetch failed'), {}))), { force: true })
  // The cache: a host's "no" is kept a day (per DID); a scope refusal only in memory.
  svc.resetSupportCache(ME)
  await svc.probeSupport(probeClient(answer(xrpcError(501, 'MethodNotImplemented'))), { force: true })
  const n = asked.length
  P.cachedNo = await svc.probeSupport(probeClient(answer(null)))
  P.cachedAsked = asked.length - n
  P.stored = JSON.parse(globalThis.localStorage.getItem(`tracker-spaces-support-${ME}`) || 'null')
  svc.resetSupportCache(ME)
  await svc.probeSupport(probeClient(answer(xrpcError(403, 'ScopeMissingError'))), { force: true })
  P.scopeStored = globalThis.localStorage.getItem(`tracker-spaces-support-${ME}`)
  svc.resetSupportCache(ME)
  // Only a group grant: the probe asks for a group listing, no did.
  await svc.probeSupport(probeClient(answer(null), { spaces: true, spaceTypes: { personal: false, group: true, hostedGroup: false } }), { force: true })
  P.groupAsked = asked.at(-1)
  P.refused = await svc.probeSupport(probeClient(answer(null), { spaces: false, spacesEnv: true, spacesRefused: true }), { force: true })
  P.envOff = await svc.probeSupport(probeClient(answer(null), { spaces: false, spacesEnv: false }), { force: true })
  P.notGranted = await svc.probeSupport(probeClient(answer(null), { spaces: false, spacesEnv: true }), { force: true })
  P.oldBackend = await svc.probeSupport(probeClient(answer(null), { spaces: false }), { force: true })
  svc.resetSupportCache(ME)
  P.noType = await svc.listSpaces({ com: { atproto: { space: { listSpaces: answer(null) } } } }).then(
    () => 'listed',
    (e) => e.message,
  )
}

group('the probe', () => {
  check('a host that answers: supported, asked for your personal spaces only', () => {
    eq(P.yes, { supported: true, reason: null })
    eq(P.yesAsked, { spaceType: SPACE_TYPES.personal, did: ME, limit: 1 })
  })
  check('404, 501 and MethodNotImplemented: the host doesn’t serve them', () => {
    for (const k of ['404', '501', 'mni']) eq([P[k].supported, P[k].reason], [false, 'pds'], k)
  })
  check('InvalidRequest is no proof (a generic 400)', () => eq(P.invalid.reason, null))
  check('a ScopeMissingError: the sign-in doesn’t cover it', () => {
    eq(P.scope.reason, 'scope')
    eq(P.scopeMsg.reason, 'scope', 'the message alone (a 403) says it too')
  })
  check('a 5xx or no network: no answer, never a no', () => {
    eq(P[500].reason, null)
    eq(P.net.reason, null)
  })
  check('a host’s no is cached per account; a scope refusal never on disk', () => {
    eq([P.cachedNo.reason, P.cachedAsked], ['pds', 0])
    eq(P.stored?.reason, 'pds')
    eq(P.scopeStored, null)
  })
  check('only a group grant: a group listing, with no did', () => eq(P.groupAsked, { spaceType: SPACE_TYPES.group, limit: 1 }))
  check('the session’s capabilities answer first', () => {
    eq(P.refused.reason, 'refused')
    eq(P.envOff.reason, 'env-off')
    eq(P.notGranted.reason, 'not-granted')
    eq(P.oldBackend.reason, 'env-off', 'an older backend that names no env: off')
  })
  check('listSpaces needs a spaceType', () => ok(/spaceType/.test(P.noType), P.noType))
})

group('the Settings row', () => {
  check('nothing while unknown', () => eq(V.spacesRowValue({ status: 'checking' }), ''))
  check('Not available when a gate failed', () => {
    eq(keep(V.spacesRowValue({ status: 'unsupported', reason: 'pds' })), 'Not available')
    eq(V.spacesRowValue({ status: 'unsupported', reason: 'env-off' }), 'Not available')
  })
  check('nothing when the check had no answer (not a no)', () => eq(V.spacesRowValue({ status: 'unsupported', reason: null }), ''))
  check('Just you with no groups', () => eq(keep(V.spacesRowValue({ status: 'ready', supported: true, groups: [] })), 'Just you'))
  check('1 group, 3 groups; a group host’s not added yet doesn’t count', () => {
    eq(V.spacesRowValue({ status: 'ready', supported: true, groups: [{ kind: 'own' }] }), '1 group')
    eq(V.spacesRowValue({ status: 'ready', supported: true, groups: [{ kind: 'own' }, { kind: 'hosted', added: true }, { kind: 'hosted', joined: true }, { kind: 'hosted', added: false }] }), '3 groups')
  })
})

group('your space and your groups', () => {
  const sp = 'at://did:x/space/to.atpota.tracker.personal/self'
  const spaceOf = (t) => t.space || null
  const ts = [{ uri: 'a', space: sp }, { uri: 'b', space: null }, { uri: 'c', space: sp, value: { archivedAt: 'x' } }, { uri: 'd', space: 'other' }]
  check('trackers in a space, archived ones too', () => eq(V.trackersInSpace(ts, sp, spaceOf).map((t) => t.uri), ['a', 'c']))
  check('none for no space', () => eq(V.trackersInSpace(ts, null, spaceOf), []))
  check('personal words', () => {
    eq(keep(V.personalWords({ exists: false })), 'Not made yet')
    eq(keep(V.personalWords({ exists: true, count: 0 })), 'Nothing in it yet')
    eq(V.personalWords({ exists: true, count: 4 }), '4 trackers')
  })
  check('an app-made group’s row', () => {
    eq(keep(V.groupRowWords({ mine: true, members: 3 })), 'Yours · 3 members')
    eq(keep(V.groupRowWords({ mine: false, members: 1 })), 'You’re a member · 1 member')
    eq(V.groupRowWords({ mine: true, members: null }), 'Yours', 'an unknown count is never a false 0')
  })
  check('a group host’s row reads its handle, or where adding it stands', () => {
    eq(keep(V.groupRowWords({ kind: 'hosted', handle: 'rainshadow-riders.opensocial.fyi', members: 12 })), 'rainshadow-riders.opensocial.fyi · 12 members')
    eq(keep(V.groupRowWords({ kind: 'hosted', added: false })), 'Not added yet')
    eq(keep(V.groupRowWords({ kind: 'hosted', added: false, stuck: true })), 'Didn’t finish adding')
  })
  check('the privacy note’s lead by kind', () => {
    eq(V.groupPrivacyLead({ kind: 'own' }), SPACE_COPY.ownGroupLead)
    eq(V.groupPrivacyLead({ kind: 'hosted' }), SPACE_COPY.hostedLead)
    eq(V.groupPrivacyLead({ kind: 'hosted', open: true }), SPACE_COPY.hostedOpen)
    eq(V.groupPrivacyLead(null), '')
  })
  check('the new lines are verbatim (design §7)', () => {
    eq(SPACE_COPY.ownGroupLead, 'Whoever made this group decides who’s in it, and anyone in it can read everything here, through any app they use.')
    eq(SPACE_COPY.hostedLead, 'The group’s host keeps a copy, and the group’s admins decide who can read it. They can open it to anyone.')
    eq(SPACE_COPY.hostedLookUp, 'This asks opensocial.fyi which groups you’re in.')
    eq(SPACE_COPY.hostedOpen, 'Anyone can read this group’s [App name] data.')
    eq(SPACE_COPY.inviteSend, 'Adding someone doesn’t tell them. Send them the link privately.')
    eq(SPACE_COPY.openUnknown, 'Opening it tells whoever runs the group who you are.')
    eq(Object.keys(SPACE_COPY).sort(), ['alpha', 'hostedLead', 'hostedLookUp', 'hostedOpen', 'inviteSend', 'notEncrypted', 'openUnknown', 'ownGroupLead'])
  })
  check('a group that isn’t open to you, by its code', () => {
    eq(keep(V.groupRefusedWords('not-member')), 'This group isn’t open to you.')
    eq(keep(V.groupRefusedWords('closed-to-members')), '[App name] isn’t open to this group’s members right now.')
    eq(keep(V.groupRefusedWords('deleted')), 'This group was deleted.')
    eq(keep(V.groupRefusedWords('deactivated')), 'This group is switched off.')
    eq(V.groupRefusedWords('scope'), '', 'the gate words that one')
  })
  check('a group host’s group not added yet: add it, ask an admin, or stuck', () => {
    eq(keep(V.hostedStateWords({ kind: 'hosted', added: false, canAdd: true })).action, 'Add [App name] to this group')
    eq(keep(V.hostedStateWords({ kind: 'hosted', added: false, canAdd: false })), { line: 'An admin of the group can add [App name].' })
    ok(/didn’t finish, or the group removed it/.test(keep(V.hostedStateWords({ kind: 'hosted', added: false, stuck: true, canAdd: true })).line))
    eq(V.hostedStateWords({ kind: 'hosted', added: true }), null)
  })
  check('the lookup’s line names its host; an invitee’s line names the group', () => {
    eq(keep(V.hostedLookUpWords()), SPACE_COPY.hostedLookUp)
    eq(keep(V.hostedLookUpWords('https://groups.example/')), 'This asks groups.example which groups you’re in.')
    eq(keep(V.inviteeWords('Morning run crew')), 'You were added to Morning run crew.')
    eq(keep(V.inviteeWords('')), 'You were added to this group.')
  })
  check('deleting what you wrote in a closed group says how much', () => {
    eq(keep(V.deleteMyDataWords({ trackers: 1, entries: 12 })).description, 'Your 1 tracker and 12 entries in it go for good. What others have already read can’t be recalled.')
    eq(keep(V.deleteMyDataWords({})).description, 'Nothing you wrote in it is left.')
  })
})

group('a new group', () => {
  check('a draft with anything in it asks before leaving', () => {
    eq(V.groupDraftHasContent({}), false)
    eq(V.groupDraftHasContent({ name: '  ' }), false)
    eq(V.groupDraftHasContent({ name: 'Crew' }), true)
    eq(V.groupDraftHasContent({ members: [{ did: 'did:a' }] }), true)
  })
  check('the name first, then the connection, then spaces at all', () => {
    eq(keep(V.newGroupProblem({ name: '' })), { field: 'name', message: 'Give the group a name.' })
    ok(/offline/.test(keep(V.newGroupProblem({ name: 'Crew' }, { online: false })).message))
    ok(/private spaces/.test(keep(V.newGroupProblem({ name: 'Crew' }, { supported: false })).message))
    eq(V.newGroupProblem({ name: 'Crew' }), null)
  })
  check('what a group is made with: trimmed, clamped, each DID once, never yours', () => {
    const d = V.cleanGroupDraft({ name: `  ${'x'.repeat(150)}  `, description: '  ', members: [{ did: 'did:a' }, 'did:b', { did: 'did:a' }, { did: 'did:me' }, { did: 'nope' }, null] }, 'did:me')
    eq(d.name.length, V.GROUP_NAME_MAX)
    eq('description' in d, false)
    eq(d.members, ['did:a', 'did:b'])
  })
  check('the foot says only what no field shows', () => {
    eq(V.newGroupWhy({ name: '' }, { tried: true }), '')
    eq(keep(V.newGroupWhy({ name: '' }, { online: false })), 'You’re offline. Making a group needs a connection.')
    eq(keep(V.newGroupWhy({ name: 'Crew' }, { outcome: 'none' })), 'Nothing was made. Try again.')
  })
  check('after a failed create: made, none, or can’t tell', () => {
    const before = ['g1']
    eq(V.afterFailedCreate(before, [{ uri: 'g1', mine: true }, { uri: 'g2', mine: true }]), { state: 'made', uri: 'g2' })
    eq(V.afterFailedCreate(before, [{ uri: 'g1', mine: true }]), { state: 'none' })
    eq(V.afterFailedCreate(before, [{ uri: 'g1', mine: true }], { listed: false }), { state: 'unsure' })
    eq(V.afterFailedCreate(before, [{ uri: 'g1', mine: true }, { uri: 'g3', mine: false }]), { state: 'none' })
    eq(V.halfMadeGroup(before, [{ uri: 'g1', mine: true }, { uri: 'g2', mine: true }]), 'g2')
  })
  check('what a half-made group is missing (the name goes before the people)', () => {
    eq(
      keep(V.halfMadeWords({ failed: 'name', pending: ['a', 'b'], owner: 'me', picked: 2 })),
      'It’s made, but its name didn’t save, so it shows as “A private group” for now, and the 2 people you picked aren’t in it yet.',
    )
    eq(keep(V.halfMadeWords({ failed: 'name', pending: [], owner: 'me', picked: 0 })), 'It’s made, but its name didn’t save, so it shows as “A private group” for now.')
    eq(keep(V.halfMadeWords({ failed: 'members', pending: ['b'], owner: 'me', picked: 2 })), 'Adding people stopped part way, so 1 of the 2 people you picked isn’t in it yet.')
    eq(keep(V.halfMadeWords({ failed: 'members', pending: ['a'], owner: 'me', picked: 1 })), 'Adding people stopped part way, so the person you picked isn’t in it yet.')
    eq(keep(V.halfMadeWords({ failed: 'members', pending: ['a', 'b', 'c'], owner: 'me', picked: 3 })), 'Adding people stopped part way, so the 3 people you picked aren’t in it yet.')
    ok(!/no name/.test(V.halfMadeWords({ failed: 'members', pending: ['a'], owner: 'me', picked: 1 })), 'a stop at the people has its name')
  })
})

// Making a group, step by step, with fakes that fail on cue: `fail` names
// the step ('space', 'name', a DID). Run first: the checks below are sync.
const stepOps = (fail = null, log = []) => ({
  createSpace: async () => {
    log.push('space')
    if (fail === 'space') throw new Error('net')
    return 'at://me/space/g/1'
  },
  writeName: async () => {
    log.push('name')
    if (fail === 'name') throw new Error('net')
  },
  putMember: async (uri, d) => {
    log.push(d)
    if (fail === d) throw new Error('refused')
  },
})
const stepPlan = { owner: 'me', members: ['a', 'b', 'me', 'a'], name: 'Crew' }
const runSteps = (fail, resume = null, log = []) => C.runGroupSteps(stepPlan, resume, stepOps(fail, log))
const R = {}
R.doneLog = []
R.done = await runSteps(null, null, R.doneLog)
R.space = await runSteps('space')
R.name = await runSteps('name')
R.member = await runSteps('b')
R.resumeLog = []
R.resumed = await runSteps(null, R.member, R.resumeLog)
R.renameLog = []
R.renamed = await runSteps(null, R.name, R.renameLog)
R.again = await runSteps('b', R.member)

group('making a group, step by step', () => {
  check('each person once, never you', () => eq(C.groupMembersToAdd('me', ['a', 'b', 'me', 'a', null]), ['a', 'b']))
  check('the order: the space, its name, then the people', () => eq(R.doneLog, ['space', 'name', 'a', 'b']))
  check('all done: no failure, named', () => eq([R.done.failed, R.done.uri, R.done.named, R.done.pending], [null, 'at://me/space/g/1', true, []]))
  check('the space step: no uri, everyone still to add', () => eq([R.space.failed, R.space.uri, R.space.pending], ['space', null, ['a', 'b']]))
  check('the name: the uri, not named, nobody added yet', () => eq([R.name.failed, R.name.uri, R.name.pending, R.name.named], ['name', 'at://me/space/g/1', ['a', 'b'], false]))
  check('a person: named, who is left (from them on)', () => eq([R.member.failed, R.member.pending, R.member.named], ['members', ['b'], true]))
  check('carrying on adds only who is left', () => {
    eq(R.resumeLog, ['b'], 'no second space, no second name, nobody twice')
    eq([R.resumed.failed, R.resumed.named], [null, true])
  })
  check('carrying on after the name names it, then adds everyone', () => eq(R.renameLog, ['name', 'a', 'b']))
  check('a second stop keeps the same group and who is left', () => eq([R.again.failed, R.again.uri, R.again.pending], ['members', 'at://me/space/g/1', ['b']]))
})

group('a group board (the fixture’s Crew 400 km)', () => {
  const sf = buildSpaceFixture(PREVIEW_DID, new Date(ARTBOARD_NOW))
  const repos = sf.repos[sf.groupUri]
  const all = (c) => Object.entries(repos).flatMap(([did, cols]) => (cols[c] || []).map((r) => ({ ...r, did, uri: `${sf.groupUri}/${did}/${c}/${r.rkey}` })))
  const challenge = all('to.atpota.tracker.challenge')[0]
  const v = challenge.value
  const trackers = all('to.atpota.tracker.number')
  const entries = all('to.atpota.tracker.entry')
  const rows = all('to.atpota.tracker.challengeParticipant').map((p) => {
    const t = trackers.find((x) => x.uri === p.value.tracker)
    const es = entries.filter((e) => e.value.tracker === t.uri)
    const status = challengeProgressFor(v, { ...t, substrate: 'number' }, es, { substrateOf, deriveGoalStatus })
    return { did: p.did, displayName: p.value.displayName || null, status }
  })
  const ranked = rankRows(
    rankParticipants(rows).map((r) => ({ id: r.did, did: r.did, name: r.displayName, current: r.status?.current ?? null, progress: r.status?.progress ?? null, you: r.did === PREVIEW_DID })),
    v,
  )
  const board = V.groupBoardRows(ranked, v, { hrefFor: (did) => `/profile/${did}` })
  const linked = V.groupBoardRows(
    ranked.map((r) => ({ ...r, trackerUri: r.you ? null : `${sf.groupUri}/${r.did}/to.atpota.tracker.number/t1` })),
    v,
    { hrefFor: (did, r) => (r.trackerUri ? `/space/${r.trackerUri.slice(5)}` : `/profile/${did}`) },
  )
  check('ranked by km, yours named You and not linked', () => {
    eq(board.map((r) => [r.rank, r.name, r.value]), [
      [1, 'Rowan', '48.6'],
      [2, 'You', '37.9'],
      [3, 'Imani', '16.3'],
    ])
    eq(board[1].href, undefined)
    eq(board[0].href, '/profile/did:plc:preview7member7rowan')
  })
  check('a member’s row opens their tracker in the group (hrefFor gets the row)', () => {
    ok(linked[0].href.startsWith('/space/'), linked[0].href)
    eq(linked[1].href, undefined, 'yours is never linked')
  })
  check('bars are a fraction of the leader', () => {
    eq(board[0].fraction, 1)
    ok(board[2].fraction > 0.3 && board[2].fraction < 0.35, String(board[2].fraction))
  })
  check('your place, in ranks', () => {
    eq(V.groupPlace(ranked), { strong: '2nd', rest: 'of 3' })
    eq(V.groupPlace(ranked.filter((r) => r.you)), null)
  })
  check('the line: the combined total without a target, then what the figures are', () => {
    eq(keep(V.boardLine(ranked, v)), '103 km together. Totals in km, from each person’s tracker for this challenge.')
  })
})

// space-board-1: Mallory names Alice's tracker in her participant record and
// logs onto it from her own repo, under Alice's name.
const BOARD = {}
{
  const SP = 'at://did:plc:owner/space/to.atpota.tracker.group/3kgrp'
  const NUM = TRACKER_COLLECTIONS.number
  const ENT = TRACKER_COLLECTIONS.entry
  const PART = TRACKER_COLLECTIONS.challengeParticipant
  const CH = `${SP}/did:plc:owner/to.atpota.tracker.challenge/c1`
  const TA = `${SP}/did:plc:alice/${NUM}/ta`
  const TM = `${SP}/did:plc:mal/${NUM}/tm`
  const rec = (did, collection, rkey, value) => ({ uri: `${SP}/${did}/${collection}/${rkey}`, did, collection, rkey, value })
  const records = [
    rec('did:plc:alice', NUM, 'ta', { name: 'Km', inputMethod: 'value', scale: 0 }),
    rec('did:plc:mal', NUM, 'tm', { name: 'Km', inputMethod: 'value', scale: 0 }),
    rec('did:plc:alice', ENT, 'e1', { tracker: TA, date: '2026-10-10', value: 10, createdAt: '2026-10-10T08:00:00Z' }),
    rec('did:plc:mal', ENT, 'e2', { tracker: TA, date: '2026-10-11', value: 900, createdAt: '2026-10-11T08:00:00Z' }),
    rec('did:plc:mal', ENT, 'e3', { tracker: TM, date: '2026-10-11', value: 4, createdAt: '2026-10-11T08:00:00Z' }),
    // A tracker record whose URI names someone else (not what it says it is).
    { uri: `${SP}/did:plc:alice/${NUM}/fake`, did: 'did:plc:mal', collection: NUM, rkey: 'fake', value: { name: 'Km' } },
    rec('did:plc:alice', PART, 'pa', { challenge: CH, tracker: TA, displayName: 'Alice', createdAt: '2026-10-01T00:00:00Z' }),
    rec('did:plc:mal', PART, 'pm', { challenge: CH, tracker: TA, displayName: 'Alice', createdAt: '2026-10-02T00:00:00Z' }),
    rec('did:plc:mal', PART, 'pm2', { challenge: CH, tracker: TA, displayName: 'Alice', createdAt: '2026-10-01T00:00:00Z' }),
    // In another challenge Mallory counts with her own tracker, so her
    // records are read (FE5 reads only those who count with a tracker of
    // their own) and the checks below see the forged ones too.
    rec('did:plc:mal', PART, 'pm3', { challenge: `${SP}/did:plc:owner/to.atpota.tracker.challenge/c2`, tracker: TM, createdAt: '2026-10-03T00:00:00Z' }),
  ]
  const client = { readSpace: async () => ({ space: SP, records, writers: ['did:plc:alice', 'did:plc:mal'], partial: false, truncated: false, failures: [] }) }
  BOARD.field = await svc.loadSpaceChallengeField(client, SP, 'number')
  BOARD.places = V.fieldPlaces(BOARD.field, { space: SP, challengeUri: CH })
  BOARD.TA = TA
  BOARD.skipped = V.fieldPlaces(BOARD.field, { space: SP, challengeUri: CH, skip: 'did:plc:alice' })
}

// FE5 (D5): the field in two narrow reads, the participants first, then
// entries and trackers only from those who count with one of their own.
const FIELD = {}
{
  const SP = 'at://did:plc:owner/space/to.atpota.tracker.group/3kgrp2'
  const NUM = TRACKER_COLLECTIONS.number
  const TIME = TRACKER_COLLECTIONS.time
  const ENT = TRACKER_COLLECTIONS.entry
  const PART = TRACKER_COLLECTIONS.challengeParticipant
  const CH = `${SP}/did:plc:owner/to.atpota.tracker.challenge/c1`
  const rec = (did, collection, rkey, value) => ({ uri: `${SP}/${did}/${collection}/${rkey}`, did, collection, rkey, value })
  const TA = `${SP}/did:plc:alice/${NUM}/ta`
  const TC = `${SP}/did:plc:carol/${NUM}/tc`
  const all = [
    rec('did:plc:alice', PART, 'pa', { challenge: CH, tracker: TA, createdAt: '2026-10-01T00:00:00Z' }),
    // Bob counts with a time tracker (another substrate's board), Dan names Alice's.
    rec('did:plc:bob', PART, 'pb', { challenge: CH, tracker: `${SP}/did:plc:bob/${TIME}/tb`, createdAt: '2026-10-01T00:00:00Z' }),
    rec('did:plc:dan', PART, 'pd', { challenge: CH, tracker: TA, createdAt: '2026-10-01T00:00:00Z' }),
    rec('did:plc:alice', NUM, 'ta', { name: 'Km', inputMethod: 'value', scale: 0 }),
    rec('did:plc:alice', ENT, 'e1', { tracker: TA, date: '2026-10-10', value: 10, createdAt: '2026-10-10T08:00:00Z' }),
    // Carol logs in the group but is in no challenge.
    rec('did:plc:carol', NUM, 'tc', { name: 'Km', inputMethod: 'value', scale: 0 }),
    rec('did:plc:carol', ENT, 'e9', { tracker: TC, date: '2026-10-10', value: 99, createdAt: '2026-10-10T08:00:00Z' }),
  ]
  const writers = ['did:plc:alice', 'did:plc:bob', 'did:plc:carol', 'did:plc:dan']
  const fakeRead = (records, calls, extra = () => ({})) => ({
    readSpace: async (space, collections, opts = {}) => {
      calls.push([collections.join(','), opts.dids || null])
      const want = new Set(collections)
      const who = opts.dids ? new Set(opts.dids) : null
      return { space, records: records.filter((r) => want.has(r.collection) && (!who || who.has(r.did))), writers, partial: false, truncated: false, failures: [], ...extra(calls.length, collections) }
    },
  })
  FIELD.calls = []
  FIELD.field = await svc.loadSpaceChallengeField(fakeRead(all, FIELD.calls), SP, 'number')
  FIELD.places = V.fieldPlaces(FIELD.field, { space: SP, challengeUri: CH })
  // Nobody counts with a number tracker: one read, no second.
  FIELD.noneCalls = []
  FIELD.none = await svc.loadSpaceChallengeField(fakeRead(all.filter((r) => r.did !== 'did:plc:alice'), FIELD.noneCalls), SP, 'number')
  // A first read in part (a member's server didn't answer): the field is too.
  FIELD.partCalls = []
  FIELD.part = await svc.loadSpaceChallengeField(fakeRead(all, FIELD.partCalls, (n) => (n === 1 ? { partial: true, failures: [{ did: 'did:plc:bob', code: 'timeout' }] } : {})), SP, 'number')
  // The second read cut short: so is the field.
  FIELD.cutCalls = []
  FIELD.cut = await svc.loadSpaceChallengeField(fakeRead(all, FIELD.cutCalls, (n) => (n === 2 ? { partial: true, truncated: true } : {})), SP, 'number')
  // More participants than one read may name: the second read asks for everyone.
  const many = Array.from({ length: svc.SPACE_READ_MAX_DIDS + 1 }, (_, i) => {
    const d = `did:plc:m${i}`
    return rec(d, PART, `p${i}`, { challenge: CH, tracker: `${SP}/${d}/${NUM}/t${i}`, createdAt: '2026-10-01T00:00:00Z' })
  })
  FIELD.manyCalls = []
  await svc.loadSpaceChallengeField(fakeRead(many, FIELD.manyCalls), SP, 'number')
  // A refusal of the second read is a refusal of the board.
  FIELD.refused = await svc
    .loadSpaceChallengeField(
      {
        readSpace: async (space, c) => {
          if (c.length === 1) return { space, records: all, writers, partial: false }
          throw Object.assign(new Error('Space read refused'), { code: 'SpaceRefused', refused: 'not-member', status: 200 })
        },
      },
      SP,
      'number',
    )
    .then(() => 'read', (e) => [e.code, e.refused])
  FIELD.TA = TA
  // verify:data6: a group page draws a board per challenge; boards of two
  // substrates that read at once share the participants' read (the same
  // collection from every member), each then reading its own second part.
  FIELD.twoCalls = []
  const two = fakeRead(all, FIELD.twoCalls)
  await Promise.all([svc.loadSpaceChallengeField(two, SP, 'number'), svc.loadSpaceChallengeField(two, SP, 'time')])
  // A read after those have landed is a fresh one.
  await svc.loadSpaceChallengeField(two, SP, 'number')
}

group('a group board in two narrow reads (FE5, D5)', () => {
  const PART = TRACKER_COLLECTIONS.challengeParticipant
  const ENT = TRACKER_COLLECTIONS.entry
  const NUM = TRACKER_COLLECTIONS.number
  check('the participants first, then entries and trackers only from those who count with their own', () =>
    eq(FIELD.calls, [
      [PART, null],
      [`${ENT},${NUM}`, ['did:plc:alice']],
    ]),
  )
  check('what the board needs is all there', () => {
    eq(FIELD.field.participants.map((p) => p.did).sort(), ['did:plc:alice', 'did:plc:bob', 'did:plc:dan'])
    eq(FIELD.field.trackers.map((t) => t.rkey), ['ta'])
    eq((FIELD.field.entriesByTracker[FIELD.TA] || []).map((e) => e.value.value), [10])
    eq(
      FIELD.places.map((p) => [p.did, p.tracker ? p.tracker.rkey : null, p.entries.length]).sort(),
      [
        ['did:plc:alice', 'ta', 1],
        ['did:plc:bob', null, 0],
        ['did:plc:dan', null, 0],
      ],
    )
  })
  check('nobody counts with one: one read, no entries pulled', () => {
    eq(FIELD.noneCalls, [[PART, null]])
    eq([FIELD.none.trackers, FIELD.none.entriesByTracker, FIELD.none.partial], [[], {}, false])
  })
  check('either read in part or cut short makes the field so', () => {
    eq([FIELD.part.partial, FIELD.part.truncated, FIELD.partCalls.length], [true, false, 2])
    eq([FIELD.cut.partial, FIELD.cut.truncated], [true, true])
  })
  check('past SPACE_READ_MAX_DIDS participants the second read names no one (the backend refuses a longer list)', () => {
    eq(FIELD.manyCalls.map((c) => c[1] === null), [true, true])
    eq(svc.SPACE_READ_MAX_DIDS, 500)
  })
  check('a refusal of the second read is the board’s refusal, never an empty board', () => eq(FIELD.refused, ['SpaceRefused', 'not-member']))
  check('boards of two substrates read at once share one read of the participants; a later board reads afresh (verify:data6)', () => {
    const TIME = TRACKER_COLLECTIONS.time
    eq(FIELD.twoCalls, [
      [PART, null],
      [`${ENT},${NUM}`, ['did:plc:alice']],
      [`${ENT},${TIME}`, ['did:plc:bob']],
      [PART, null],
      [`${ENT},${NUM}`, ['did:plc:alice']],
    ])
  })
  check('useSpaceField’s header says how the board reads now: two reads, the participants shared by every substrate (E3)', () => {
    const head = readFileSync(path.join(ROOT, 'src/hooks/useSpaceField.js'), 'utf8').split('\nimport ')[0]
    ok(!/lists every record per member/.test(head), 'no longer “lists every record per member”')
    ok(/readParticipants/.test(head) && /two reads/i.test(head), 'names the two reads and spaceService#readParticipants')
  })
})

group('a member is scored only from their own (space-board-1)', () => {
  check('an entry counts only on its own writer’s tracker', () => eq((BOARD.field.entriesByTracker[BOARD.TA] || []).map((e) => e.did), ['did:plc:alice']))
  check('a tracker counts only under its own author’s URI', () => eq(BOARD.field.trackers.map((t) => t.rkey).sort(), ['ta', 'tm']))
  check('a participant naming someone else’s tracker counts with nothing', () => {
    const mal = BOARD.places.find((p) => p.did === 'did:plc:mal')
    eq([mal.trackerUri, mal.tracker, mal.entries], [null, null, []])
    const alice = BOARD.places.find((p) => p.did === 'did:plc:alice')
    eq([alice.trackerUri, alice.entries.map((e) => e.value.value)], [BOARD.TA, [10]])
  })
  check('one place per member, and `skip` leaves yours out', () => {
    eq(BOARD.places.map((p) => p.did).sort(), ['did:plc:alice', 'did:plc:mal'])
    eq(BOARD.skipped.map((p) => p.did), ['did:plc:mal'])
  })
})

group('someone else’s tracker in a space', () => {
  const reasons = ['unsupported', 'personal', 'offline', 'refused', 'signin', 'signedout', 'missing', 'partial', 'error', 'closed-to-members', 'deleted', 'deactivated', 'scope', 'app-refused', 'version', 'unknown-host']
  check('one line per reason, each different', () => {
    const lines = reasons.map((r) => keep(V.remoteSpaceWhy(r)))
    eq(new Set(lines).size, reasons.length)
    eq(V.remoteSpaceWhy('not-member'), V.remoteSpaceWhy('refused'), 'not a member reads as a refusal')
  })
  check('a lapsed sign-in is not a refusal', () => {
    eq(V.spaceReadReason({ status: 401, code: 'FRONTEND_SESSION_INVALID' }), 'signin')
    eq(V.spaceReadReason({ message: 'Not authenticated' }), 'signin')
    ok(/Sign in again/.test(keep(V.remoteSpaceWhy('signin'))))
  })
  check('a refusal the backend answered reads by its code', () => {
    eq(V.spaceReadReason({ code: 'SpaceRefused', refused: 'deleted', status: 200 }), 'deleted')
    eq(V.spaceReadReason({ code: 'SpaceRefused', refused: 'not-member', status: 200 }), 'not-member')
    eq(V.spaceReadReason({ code: 'SpaceRefused', status: 200 }), 'refused')
    eq(V.spaceReadReason({ status: 403, code: 'Forbidden' }), 'refused')
    eq(V.spaceReadReason({ status: 500, message: 'Could not access the member’s host' }), 'error')
  })
})

group('deleting a group', () => {
  check('nothing of yours in it: what everyone loses', () => {
    const w = keep(V.deleteGroupWords({ trackers: [] }))
    eq(w.button, 'Delete')
    ok(/Everyone loses access/.test(w.description), w.description)
  })
  check('your tracker in it, named, with its entries, and on the button', () => {
    const w = keep(V.deleteGroupWords({ trackers: [{ name: 'Crew km', entries: 12 }] }))
    eq(w.description.split('. ')[0], 'Your tracker in it, Crew km, goes too, with its 12 entries')
    eq(w.button, 'Delete it and 1 tracker')
  })
})

// ---- the store, against a fake agent and a fake group host ----------------

const store = await import('../src/state/spaceStore.js')
const GROUP = (skey) => `at://${ME}/space/${SPACE_TYPES.group}/${skey}`
const THEIRS = `at://did:plc:owner/space/${SPACE_TYPES.group}/3ktheirs`
const PERSONAL = `at://${ME}/space/${SPACE_TYPES.personal}/self`
const HOSTED_A = U.hostedSpaceUri('did:plc:grpa')
const fake = { listed: { [SPACE_TYPES.personal]: [PERSONAL], [SPACE_TYPES.group]: [THEIRS], [SPACE_TYPES.hostedGroup]: [HOSTED_A] }, calls: [], members: [], records: [], failMember: null, failList: null, failHost: false, hostCalls: [] }
const agent = {
  com: {
    atproto: {
      space: {
        listSpaces: async (p) => {
          fake.calls.push(['listSpaces', p])
          // As a typed grant: an unfiltered listing is refused.
          if (!p?.spaceType) throw xrpcError(403, 'ScopeMissingError', 'Missing required scope "space:*?authority=*&action=read_self"')
          if (fake.failList === p.spaceType) throw xrpcError(502, 'BadGateway')
          return { data: { spaces: (fake.listed[p.spaceType] || []).map((uri) => ({ uri })) } }
        },
        createSpace: async (p) => {
          fake.calls.push(['createSpace', p])
          const uri = `at://${ME}/space/${p.spaceType}/${p.skey}`
          fake.listed[p.spaceType] = [...(fake.listed[p.spaceType] || []), uri]
          return { data: { uri } }
        },
        putRecord: async (p) => {
          fake.calls.push(['putRecord', p])
          fake.records.push(p)
          return { data: {} }
        },
        deleteSpace: async (p) => {
          fake.calls.push(['deleteSpace', p])
          return { data: {} }
        },
      },
      memberspace: {
        putMember: async (p) => {
          fake.calls.push(['putMember', p])
          if (p.did === fake.failMember) throw xrpcError(400, 'InvalidRequest', 'No such account')
          fake.members.push(p.did)
          return { data: {} }
        },
      },
    },
  },
}
// The group host: getActorGroups lists two groups; grpa has the app (private),
// grpb doesn't (you may add it), grpc is open to anyone.
const hostView = (did, { added = false, readableBy = ['member'], canAdd = false, member = true } = {}) => ({
  group: { did, handle: `${did.slice(8)}.opensocial.fyi`, displayName: `Group ${did.slice(-1)}`, viewer: { member, roles: ['member'], actions: canAdd ? ['space.create'] : [] } },
  members: [{ actor: { did: 'did:plc:m1', handle: 'm1.test', displayName: 'Mo' }, roles: ['member'] }],
  spaces: added ? [{ uri: U.hostedSpaceUri(did), type: SPACE_TYPES.hostedGroup, readableBy }] : [],
})
const host = {
  getActorGroups: () => ({ groups: [{ did: 'did:plc:grpa', handle: 'grpa.opensocial.fyi', memberCount: 7, host: 'https://opensocial.fyi' }, { did: 'did:plc:grpb', handle: 'grpb.opensocial.fyi' }, { did: 'did:plc:grpc', handle: 'grpc.opensocial.fyi' }], truncated: false }),
  getGroup: ({ group: g }) =>
    g === 'did:plc:grpa'
      ? hostView(g, { added: true })
      : g === 'did:plc:grpb'
        ? hostView(g, { canAdd: true })
        : g === 'did:plc:grpc'
          ? hostView(g, { added: true, readableBy: ['public'] })
          : g === 'did:plc:grpv'
            ? { host: 'opensocial.fyi', group: { did: g, handle: 'grpv.opensocial.fyi', displayName: 'Visitors' }, spaces: [] }
            : null,
}
const groupHost = async (method, params) => {
  fake.hostCalls.push(method)
  if (fake.failHost) throw xrpcError(502, 'host_unreachable')
  if (method === 'createSpace') {
    if (fake.addRefusal) throw Object.assign(new Error('Group host refused'), { code: 'GroupRefused', refused: fake.addRefusal, status: 200 })
    if (params.group === 'did:plc:grpb') throw Object.assign(new Error('Group host refused'), { code: 'GroupRefused', refused: 'stuck', status: 200 })
    return { uri: U.hostedSpaceUri(params.group) }
  }
  const out = host[method]?.(params)
  if (!out) throw Object.assign(new Error('Group host refused'), { code: 'GroupRefused', refused: 'unknown-host', status: 200 })
  return out
}
let readSpaceAnswer = async () => ({ records: [], writers: [], partial: false })
const client = {
  agent,
  session: { did: ME },
  capabilities: { spaces: true, spaceTypes: { personal: true, group: true, hostedGroup: true }, spacesEnv: true, groups: true },
  readSpace: (...a) => readSpaceAnswer(...a),
  groupHost,
}
const S = {}
svc.resetSupportCache(ME)
await store.initSpaces(client, ME)
await settle()
S.ready = store.getSpaceState().supported
S.listings = fake.calls.filter(([n]) => n === 'listSpaces').map(([, p]) => p)
S.uris = store.allSpaceUris()
S.hostedBefore = [...fake.hostCalls]
S.hostedStateBefore = store.getSpaceState().hosted.status
S.hostedRowBefore = store.getSpaceState().groups.find((g) => g.uri === HOSTED_A)
// Make a group: the space, its name, then the people; you are never added.
fake.calls.length = 0
fake.failMember = 'did:plc:b'
S.half = await store.createGroupSteps({ name: 'Crew', members: ['did:plc:a', ME, 'did:plc:b'] })
S.halfCalls = fake.calls.map(([n, p]) => (n === 'putRecord' ? `name:${p.collection}` : n === 'putMember' ? `member:${p.did}` : n))
S.created = fake.calls.find(([n]) => n === 'createSpace')?.[1]
S.halfListed = store.getSpaceState().groups.some((g) => g.uri === S.half.uri)
S.halfLabel = store.getSpaceState().labelsBySpace[S.half.uri]
fake.failMember = null
S.done = await store.createGroupSteps({ name: 'Crew', members: ['did:plc:a', ME, 'did:plc:b'] }, S.half)
S.listed = await store.refreshSpaces()
// A group listing that fails keeps the groups it had.
fake.failList = SPACE_TYPES.group
S.notListed = await store.refreshSpaces()
S.keptAfterFail = store.allSpaceUris().includes(THEIRS)
fake.failList = null
await settle()
// Join a group someone added you to.
const INVITED = `at://did:plc:owner/space/${SPACE_TYPES.group}/3kinvited`
fake.records.length = 0
S.joinOffline = await (async () => {
  syncStore.setSync({ online: false })
  const r = await store.joinGroup(INVITED)
  syncStore.setSync({ online: true })
  return r
})()
S.joinOfflineWrote = fake.records.length
S.join = await store.joinGroup(INVITED)
S.joinRecord = fake.records.at(-1)
S.joinListed = store.allSpaceUris().includes(INVITED)
// A refusal is noted per space, and closes the group to new data.
readSpaceAnswer = async () => {
  throw Object.assign(new Error('Space read refused'), { code: 'SpaceRefused', refused: 'not-member', status: 200 })
}
S.refusedRead = await svc.readAcrossMembers(client, THEIRS, [TRACKER_COLLECTIONS.challenge]).catch((e) => e.refused)
S.refusedNoted = store.getSpaceState().refusedBySpace[THEIRS]
S.closed = store.isGroupClosed(THEIRS)
S.writable = store.writableGroups().map((g) => g.uri)
readSpaceAnswer = async () => ({ records: [], writers: [], partial: false })
await svc.readAcrossMembers(client, THEIRS, [TRACKER_COLLECTIONS.challenge])
S.reopened = store.isGroupClosed(THEIRS)
// What closes a group (isSpaceClosed), what your records there carry
// (spaceHeldCode, this session's word only) and what a write meets
// (spaceWriteState), by what its read said.
const refusedWith = (code) => async () => {
  throw Object.assign(new Error('Space read refused'), { code: 'SpaceRefused', refused: code, status: 200 })
}
const readNow = () => svc.readAcrossMembers(client, THEIRS, [TRACKER_COLLECTIONS.folder]).catch(() => null)
const sayOf = (uri) => [store.isSpaceClosed(uri), store.spaceHeldCode(uri), store.spaceWriteState(uri)]
readSpaceAnswer = refusedWith('deleted')
await readNow()
S.deletedSays = sayOf(THEIRS)
readSpaceAnswer = refusedWith('scope')
await readNow()
S.scopeSays = sayOf(THEIRS)
readSpaceAnswer = async () => ({ records: [], writers: [], partial: false })
await readNow()
S.openSays = sayOf(THEIRS)
S.unreadSays = sayOf(INVITED)
S.yoursSays = [store.spaceWriteState(PERSONAL), store.spaceWriteState(S.half.uri)]
S.ownListingAfterInit = store.getSpaceState().ownListing
S.foreign = await svc.readAcrossMembers(client, 'at://did:plc:x/space/com.example.other/self', ['x']).catch((e) => e.refused)
// The hosted lookup, asked for: the host's groups as rows.
fake.hostCalls.length = 0
await store.lookUpHostedGroups()
S.lookupCalls = [...fake.hostCalls]
S.rows = Object.fromEntries(store.getSpaceState().groups.filter((g) => g.kind === 'hosted').map((g) => [g.did, g]))
S.writableAfter = store.writableGroups().map((g) => g.uri)
S.hostedLabel = store.getSpaceState().labelsBySpace[HOSTED_A]
S.urisWithHost = store.allSpaceUris()
// A hosted group whose host lists you, but whose read is refused: closed to
// its members; then the host answers it with `deactivated` alone, and its
// row keeps the name and handle it last knew.
readSpaceAnswer = refusedWith('not-member')
await svc.readAcrossMembers(client, HOSTED_A, [TRACKER_COLLECTIONS.folder]).catch(() => null)
S.closedToMembers = store.isSpaceClosed(HOSTED_A)
readSpaceAnswer = async () => ({ records: [], writers: [], partial: false })
await svc.readAcrossMembers(client, HOSTED_A, [TRACKER_COLLECTIONS.folder]).catch(() => null)
const fullGroup = host.getGroup
host.getGroup = (p) => (p.group === 'did:plc:grpa' ? { host: 'opensocial.fyi', group: { did: 'did:plc:grpa', deactivated: true } } : fullGroup(p))
await store.refreshHostedGroup(HOSTED_A)
const offRow = store.getSpaceState().groups.find((g) => g.uri === HOSTED_A)
S.switchedOff = [offRow?.name, offRow?.handle, store.isSpaceClosed(HOSTED_A), store.writableGroups().some((g) => g.uri === HOSTED_A)]
S.cachedNames = JSON.parse(localStorage.getItem(`tracker-spaces-${ME}`) || '{}').hostedByDid?.['did:plc:grpa']
host.getGroup = fullGroup
await store.refreshHostedGroup(HOSTED_A)
S.add = await store.addAppToGroup('did:plc:grpb')
S.stuckRow = store.getSpaceState().groups.find((g) => g.did === 'did:plc:grpb')
// The host goes down: your own hosted space stays among the spaces read.
fake.failHost = true
await store.refreshHosted({ force: true })
S.hostDown = store.getSpaceState().hosted.status
S.urisHostDown = store.allSpaceUris()
fake.failHost = false
// Turned off: the host is no longer asked for groups you hold nothing in.
await store.setHostedLookup(false)
S.offRows = store.getSpaceState().groups.filter((g) => g.kind === 'hosted').map((g) => g.did)
// Back on, then a lookup where one host didn't answer: what it didn't say stays.
await store.setHostedLookup(true)
const fullList = host.getActorGroups
host.getActorGroups = () => ({ groups: [{ did: 'did:plc:grpa', handle: 'grpa.opensocial.fyi', host: 'https://opensocial.fyi' }], truncated: false, partial: true, failures: [{ host: 'other.test', code: 'host-unreachable' }] })
await store.refreshHosted({ force: true })
S.partialRows = store.getSpaceState().groups.filter((g) => g.kind === 'hosted').map((g) => g.did).sort()
host.getActorGroups = fullList
// The host's no to an add, said and shown.
fake.addRefusal = 'forbidden'
S.forbidden = await store.addAppToGroup('did:plc:grpb')
S.forbiddenRow = store.getSpaceState().groups.find((g) => g.did === 'did:plc:grpb')
fake.addRefusal = null
// A group link that isn't yours, opened: its row carries what the host said,
// and a later lookup that doesn't list it keeps it.
const VISITED = U.hostedSpaceUri('did:plc:grpv')
S.visit = await store.openGroup(VISITED)
S.visitedRow = store.groupRowFor(VISITED)
await store.refreshHosted({ force: true })
S.visitedAfter = store.groupRowFor(VISITED)
S.visitedOneRead = (fake.hostCalls.length = 0, await store.refreshHostedGroup(VISITED), [...fake.hostCalls])
// A write into a space while a listing is out: the listing doesn't drop it.
const WRITTEN = `at://did:plc:owner/space/${SPACE_TYPES.group}/3kwritten`
const listSpaces = agent.com.atproto.space.listSpaces
agent.com.atproto.space.listSpaces = async (p) => {
  const out = await listSpaces(p)
  if (p.spaceType === SPACE_TYPES.group) store.noteSpaceWrite(WRITTEN)
  return out
}
await store.refreshSpaces({ force: true })
agent.com.atproto.space.listSpaces = listSpaces
S.writtenKept = store.allSpaceUris().includes(WRITTEN)
// The last refusal is kept in this device's cache: a cold launch knows the
// group is closed before any read (writes refused), and its records carry
// the code at once (interface item 4); a read this session that comes back
// open clears both.
readSpaceAnswer = refusedWith('deleted')
await readNow()
store.resetSpaces()
const relaunch = store.initSpaces(client, ME)
S.coldSays = sayOf(THEIRS)
await relaunch
await settle()
S.coldAfterRead = sayOf(THEIRS)
readSpaceAnswer = async () => ({ records: [], writers: [], partial: false })
await readNow()
S.coldThenOpen = sayOf(THEIRS)
// ownListing: 'error' while your own groups haven't been listed whole this
// session (an empty list isn't none), 'ready' once they have, and it stays.
store.resetSpaces()
fake.failList = SPACE_TYPES.group
await store.initSpaces(client, ME)
S.ownListingFailed = store.getSpaceState().ownListing
fake.failList = null
await store.refreshSpaces()
S.ownListingThen = store.getSpaceState().ownListing
fake.failList = SPACE_TYPES.hostedGroup
await store.refreshSpaces()
S.ownListingSticks = store.getSpaceState().ownListing
fake.failList = null
// Before an account is here (the drain at boot), a space type is never
// counted as not covered: the PDS says.
store.resetSpaces()
S.ownListingReset = store.getSpaceState().ownListing
S.coveredBeforeInit = [SPACE_TYPES.personal, SPACE_TYPES.group, SPACE_TYPES.hostedGroup].map((t) => store.spaceTypeCovered(t))

group('the store against a fake agent and group host', () => {
  check('the fake agent passes both gates', () => eq(S.ready, true))
  check('three listings, each with its spaceType; the personal one with did = you', () => {
    eq(S.listings.slice(0, 4).map((p) => [p.spaceType, p.did || null].join(' ')), [
      `${SPACE_TYPES.personal} ${ME}`,
      `${SPACE_TYPES.personal} ${ME}`,
      `${SPACE_TYPES.group} `,
      `${SPACE_TYPES.hostedGroup} `,
    ], 'the probe, then the three')
    ok(S.listings.every((p) => p.spaceType), 'never an unfiltered listSpaces')
  })
  check('the spaces your own records are read from come from your PDS, the hosted one too', () => eq(S.uris, [PERSONAL, THEIRS, HOSTED_A]))
  check('with a hosted space listed and the lookup off, only that group is asked about', () => {
    eq(S.hostedBefore, ['getGroup'])
    eq([S.hostedRowBefore?.joined, S.hostedRowBefore?.added, S.hostedStateBefore], [true, true, 'ready'])
  })
  check('a group is made with the group type and its policy, then named, then its people', () => {
    eq([S.created.spaceType, S.created.policy], [SPACE_TYPES.group, POLICY.group])
    eq(S.halfCalls, ['createSpace', `name:${TRACKER_COLLECTIONS.folder}`, 'member:did:plc:a', 'member:did:plc:b'])
  })
  check('a stop at a person: listed, already named', () => {
    eq([S.half.failed, S.half.pending, S.half.named], ['members', ['did:plc:b'], true])
    eq([S.halfListed, S.halfLabel], [true, 'Crew'])
  })
  check('carrying on adds who was left; you are never added', () => {
    eq([S.done.failed, S.done.uri], [null, S.half.uri])
    eq(fake.members, ['did:plc:a', 'did:plc:b'])
  })
  check('refreshSpaces says whether it listed; a failed listing keeps what it had', () => {
    eq(S.listed, { answered: true, listed: true })
    eq(S.notListed, { answered: true, listed: false })
    eq(S.keptAfterFail, true)
  })
  check('joining: offline refuses and writes nothing; online writes membership/self and lists it', () => {
    eq([S.joinOffline.ok, S.joinOfflineWrote], [false, 0])
    eq(S.join.ok, true)
    eq([S.joinRecord.space, S.joinRecord.collection, S.joinRecord.rkey, S.joinRecord.repo, S.joinRecord.record.$type], [INVITED, TRACKER_COLLECTIONS.membership, 'self', ME, TRACKER_COLLECTIONS.membership])
    eq(S.joinListed, true)
  })
  check('a refused read is noted, closes the group to new data, and a read that came back opens it', () => {
    eq([S.refusedRead, S.refusedNoted, S.closed], ['not-member', 'not-member', true])
    ok(!S.writable.includes(THEIRS), 'not offered as a place for data')
    eq(S.reopened, false)
  })
  check('another app’s space is never read', () => eq(S.foreign, 'app-refused'))
  check('the lookup: the host’s groups, each one’s detail', () => {
    eq(S.lookupCalls.filter((m) => m === 'getActorGroups').length, 1)
    eq(S.lookupCalls.filter((m) => m === 'getGroup').length, 3)
    const a = S.rows['did:plc:grpa']
    eq([a.added, a.private, a.open, a.handle, a.memberCount, a.joined], [true, true, false, 'grpa.opensocial.fyi', 7, true])
    eq([S.rows['did:plc:grpb'].added, S.rows['did:plc:grpb'].canAdd, S.rows['did:plc:grpb'].joined], [false, true, false])
    eq([S.rows['did:plc:grpc'].open, S.rows['did:plc:grpc'].private], [true, false])
    eq(S.hostedLabel, 'Group a', 'its name, for every reader of labelsBySpace')
  })
  check('writableGroups: yours and joined app-made ones, a hosted one added and private', () => {
    ok(S.writableAfter.includes(S.half.uri) && S.writableAfter.includes(INVITED), 'app-made')
    ok(S.writableAfter.includes(HOSTED_A), 'hosted, added, private')
    ok(!S.writableAfter.includes(U.hostedSpaceUri('did:plc:grpb')), 'not added')
    ok(!S.writableAfter.includes(U.hostedSpaceUri('did:plc:grpc')), 'open to anyone: not a private place')
  })
  check('host-only rows never join the spaces your records are read from', () => eq(S.urisWithHost.filter((u) => U.groupKindOf(u) === 'hosted'), [HOSTED_A]))
  check('a stuck add: the row says so, and nothing is added', () => {
    eq(S.add, { ok: false, stuck: true })
    eq([S.stuckRow.stuck, S.stuckRow.added], [true, false])
  })
  check('the host down: an error, and your own hosted space still read', () => {
    eq(S.hostDown, 'error')
    ok(S.urisHostDown.includes(HOSTED_A))
  })
  check('the lookup off: only groups you hold data in stay', () => eq(S.offRows, ['did:plc:grpa']))
  check('a lookup a host didn’t fully answer keeps the groups it didn’t mention', () => eq(S.partialRows, ['did:plc:grpa', 'did:plc:grpb', 'did:plc:grpc']))
  check('a forbidden add: no Add any more, and a toast, not "try again"', () => {
    eq([S.forbidden.ok, S.forbidden.refused], [false, 'forbidden'])
    eq(S.forbiddenRow.canAdd, false)
  })
  check('an opened group link: its row has the host’s word, and a lookup keeps it', () => {
    eq(S.visit.status, 'ready')
    eq([S.visitedRow?.kind, S.visitedRow?.handle, S.visitedRow?.added, S.visitedRow?.joined, S.visitedRow?.host], ['hosted', 'grpv.opensocial.fyi', false, false, 'opensocial.fyi'])
    eq(S.visitedAfter?.handle, 'grpv.opensocial.fyi')
    eq(S.visitedOneRead, ['getGroup'], 'its page reads that one group, not every group')
  })
  check('a space written to while a listing was out stays among yours', () => eq(S.writtenKept, true))
  check('isSpaceClosed, spaceHeldCode and spaceWriteState follow what the read said (D1)', () => {
    eq(S.deletedSays, ['deleted', 'deleted', 'closed'], 'deleted: closed, held, a put held')
    eq(S.scopeSays, [null, 'scope', 'held'], 'refused for the sign-in: not closed, held, a write held for a new sign-in')
    eq(S.openSays, [null, null, 'open'], 'a read that came back: open')
    eq(S.unreadSays, [null, null, 'unread'], 'joined, never read this session: a write waits for the read')
    eq(S.yoursSays, ['open', 'open'], 'your private space and a group you made never wait')
  })
  check('a hosted group that lists you but refused the read is closed to its members', () => eq(S.closedToMembers, 'closed-to-members'))
  check('a host that answers a group with `deactivated` alone: switched off, and its name and handle kept (D8)', () => {
    eq(S.switchedOff, ['Group a', 'grpa.opensocial.fyi', 'deactivated', false])
    eq([S.cachedNames?.name, S.cachedNames?.handle], ['Group a', 'grpa.opensocial.fyi'], 'kept in this device’s cache too')
  })
  check('a cold launch takes the last refusal from the cache: closed, and its records held at once (I4)', () => {
    eq(S.coldSays, ['deleted', 'deleted', 'closed'])
    eq(S.coldAfterRead, ['deleted', 'deleted', 'closed'], 'the listing’s read this session says it again')
    eq(S.coldThenOpen, [null, null, 'open'], 'a read this session that came back open clears it')
  })
  check('ownListing: ready once your own groups listed whole this session, else error; idle signed out (D7)', () => {
    eq(S.ownListingAfterInit, 'ready')
    eq([S.ownListingFailed, S.ownListingThen, S.ownListingSticks, S.ownListingReset], ['error', 'ready', 'ready', 'idle'])
  })
  check('no account yet: every space type counts as covered (the PDS says)', () => eq(S.coveredBeforeInit, [true, true, true]))
})

// ---- who is in a group ----

const M = {}
{
  const SP = THEIRS
  const writers = ['did:plc:owner', 'did:plc:joined', 'did:web:localhost%3A2583']
  const memberRecords = ['did:plc:joined', 'did:plc:added', 'did:web:localhost:2583'].map((rkey) => ({ uri: `${SP}/did:plc:owner/${MEMBER_COLLECTION}/${rkey}`, did: 'did:plc:owner', collection: MEMBER_COLLECTION, rkey, value: { read: true, write: true } }))
  // A member record in someone else's repo is not the published list.
  memberRecords.push({ uri: `${SP}/did:plc:joined/${MEMBER_COLLECTION}/did:plc:fake`, did: 'did:plc:joined', collection: MEMBER_COLLECTION, rkey: 'did:plc:fake', value: {} })
  const asked = []
  const c = {
    readSpace: async (space, collections, opts) => {
      asked.push({ space, collections, opts })
      return { records: memberRecords, writers, partial: false }
    },
    agent: { com: { atproto: { memberspace: { listMembers: async () => ({ data: { members: [{ did: 'did:plc:joined', read: true, write: true }, { did: 'did:plc:added', read: true, write: true }] } }) } } } },
  }
  M.member = await svc.loadGroupMembers(c, SP, { me: 'did:plc:joined' })
  M.asked = asked[0]
  M.owner = await svc.loadGroupMembers(c, SP, { me: 'did:plc:owner' })
  // E1: the writer list cut short (writersTruncated, as the backend answers
  // when the authority lists more writers than it reads): Rowan, past the
  // cut, wrote there, so nobody past it is "hasn’t joined yet".
  const cutRecords = ['did:plc:joined', 'did:plc:added', 'did:plc:rowan'].map((rkey) => ({ uri: `${SP}/did:plc:owner/${MEMBER_COLLECTION}/${rkey}`, did: 'did:plc:owner', collection: MEMBER_COLLECTION, rkey, value: { read: true, write: true } }))
  const cut = {
    readSpace: async () => ({ records: cutRecords, writers: ['did:plc:owner', 'did:plc:joined'], partial: true, truncated: true, writersTruncated: true, failures: [] }),
    agent: { com: { atproto: { memberspace: { listMembers: async () => ({ data: { members: ['did:plc:joined', 'did:plc:added', 'did:plc:rowan'].map((did) => ({ did, read: true, write: true })) } }) } } } },
  }
  M.cutOwner = await svc.loadGroupMembers(cut, SP, { me: 'did:plc:owner' })
  M.cutMember = await svc.loadGroupMembers(cut, SP, { me: 'did:plc:joined' })
  M.cutSplit = splitMembers(M.cutOwner.members, 'did:plc:owner')
  // A whole writer list still says who hasn't joined.
  M.wholeSplit = splitMembers(M.owner.members, 'did:plc:owner')
}

group('who is in a group (loadGroupMembers)', () => {
  check('it reads the authority’s published list only', () => eq([M.asked.collections, M.asked.opts], [[MEMBER_COLLECTION], { dids: ['did:plc:owner'] }]))
  check('a member sees the authority first, then who has joined (a did:web port mapped back)', () =>
    eq(M.member.members.map((m) => m.did), ['did:plc:owner', 'did:plc:joined', 'did:web:localhost%3A2583']))
  check('the owner also sees who was added and hasn’t joined', () =>
    eq(M.owner.members.map((m) => [m.did, m.joined]), [['did:plc:owner', true], ['did:plc:joined', true], ['did:plc:added', false]]))
  check('a writer list cut short: past the cut is joined null, never “hasn’t joined yet”, and the read is partial (E1)', () => {
    eq(M.cutOwner.members.map((m) => [m.did, m.joined]), [['did:plc:owner', true], ['did:plc:joined', true], ['did:plc:added', null], ['did:plc:rowan', null]], 'the owner’s list')
    eq(M.cutOwner.partial, true, 'someone may be missing, or listed as in it before they joined')
    eq([M.cutSplit.joined.map((m) => m.did), M.cutSplit.pending.map((m) => m.did)], [['did:plc:owner', 'did:plc:joined', 'did:plc:added', 'did:plc:rowan'], []], 'the group page lists them with the people in it')
    eq([M.wholeSplit.pending.map((m) => m.did)], [['did:plc:added']], 'a whole writer list still says who hasn’t joined')
    eq([M.cutMember.members.map((m) => m.did), M.cutMember.partial], [['did:plc:owner', 'did:plc:joined'], true], 'a member sees only who is known to have joined, and that it is in part')
  })
})

// ---- your own records read whole, why a read failed, links into a group ----
//
// critic-1 / B2-1 (I1): listSpaceRecords pages to the end at the alpha's
// largest page, says when it stopped short, and loadSpaceBundle names how
// sure each failed collection is (failedWhy) and which were cut (truncated).
// A /spaces/read answer naming failures is partial whatever their codes.
// F2-2: a sign-in that doesn't cover a type keeps that type's last listing.
// F2-1 (I3): Delete what I wrote says what it cleared. The loadMembers note:
// a partial read of who is in a group is kept as partial. F2-5: a record's
// link into a group that isn't yours reads nothing until you say to.

const W = {}
// An export these checks name, or a stand-in that says it is missing (so a
// tree without it fails the check rather than the run).
const exp = (mod, name) => (typeof mod?.[name] === 'function' ? mod[name] : () => `no ${name}`)
{
  const ENTRY = TRACKER_COLLECTIONS.entry
  const NUMBER = TRACKER_COLLECTIONS.number
  // A host with the alpha's com.atproto.space.listRecords: newest key first,
  // 1 to 1000 a page, a cursor only with a full page.
  const alphaHost = (n, { failAbove = null, endless = false, loop = false } = {}) => {
    const rows = Array.from({ length: n }, (_, i) => ({
      collection: ENTRY,
      rkey: `e${String(i).padStart(6, '0')}`,
      cid: `c${i}`,
      value: { $type: ENTRY, tracker: `${PERSONAL}/${ME}/${NUMBER}/t${i % 10}`, trackerKind: 'number', date: '2026-10-01', value: 1 },
    })).sort((a, b) => (a.rkey < b.rkey ? 1 : -1))
    const asked = []
    let served = 0
    const listRecords = async (p) => {
      const limit = Number(p.limit ?? 50)
      asked.push(limit)
      if (!(limit >= 1 && limit <= 1000)) throw xrpcError(400, 'InvalidRequest', 'limit must be 1 to 1000')
      // The backend couldn't hand a page this long back (no JSON answer).
      if (failAbove && limit > failAbove) throw Object.assign(new Error('Proxy call failed (500)'), { status: 500, bodyless: true })
      if (p.collection !== ENTRY) return { data: { records: [] } }
      // A broken host: always one more page (endless), or the same cursor again (loop).
      if (endless) return { data: { records: [{ ...rows[0], rkey: `x${served}` }], cursor: `k${served++}` } }
      if (loop) return { data: { records: [{ ...rows[0], rkey: `y${served++}` }], cursor: 'same' } }
      const from = p.cursor ? rows.findIndex((r) => r.rkey < p.cursor) : 0
      const page = from < 0 ? [] : rows.slice(from, from + limit)
      return { data: { records: page, ...(page.length === limit ? { cursor: page.at(-1).rkey } : {}) } }
    }
    return { asked, agent: { com: { atproto: { space: { listRecords } } } } }
  }
  const whole = alphaHost(6200)
  const rows = await svc.listSpaceRecords(whole.agent, PERSONAL, ME, ENTRY)
  W.whole = [rows.length, rows.truncated === true, new Set(rows.map((r) => r.rkey)).size, whole.asked]
  const bundleHost = alphaHost(6200)
  const bundle = await svc.loadSpaceBundle(bundleHost.agent, ME, PERSONAL)
  W.bundle = [Object.values(bundle.entriesByTracker).reduce((n, l) => n + l.length, 0), bundle.failed, bundle.truncated, bundle.failedWhy]
  const halving = alphaHost(600, { failAbove: 250 })
  const halved = await svc.listSpaceRecords(halving.agent, PERSONAL, ME, ENTRY)
  W.halved = [halved.length, halving.asked]
  const smallest = alphaHost(600, { failAbove: 50 })
  W.tooLarge = await svc.listSpaceRecords(smallest.agent, PERSONAL, ME, ENTRY).then(
    () => 'read',
    (e) => [e.status, smallest.asked],
  )
  const endless = alphaHost(1, { endless: true })
  const cut = await svc.listSpaceRecords(endless.agent, PERSONAL, ME, ENTRY)
  W.endless = [cut.length, cut.truncated === true, endless.asked.length]
  const endlessBundle = await svc.loadSpaceBundle(alphaHost(1, { endless: true }).agent, ME, PERSONAL)
  W.endlessBundle = [endlessBundle.truncated, endlessBundle.failed, Object.values(endlessBundle.entriesByTracker).reduce((n, l) => n + l.length, 0)]
  const looping = alphaHost(1, { loop: true })
  const looped = await svc.listSpaceRecords(looping.agent, PERSONAL, ME, ENTRY)
  W.loop = [looped.length, looped.truncated === true]

  // How sure each failed collection's failure is, in a group space (its
  // challenges and participants are read too).
  const C = TRACKER_COLLECTIONS
  const refusedAs = (code) => Object.assign(new Error('Space read refused'), { code: 'SpaceRefused', refused: code, status: 200 })
  const failures = {
    [C.entry]: xrpcError(503, 'Unavailable'),
    [C.folder]: xrpcError(400, 'SpaceNotFound', 'Space not found'),
    [C.number]: xrpcError(403, 'ScopeMissingError', 'Missing required scope'),
    [C.time]: refusedAs('deleted'),
    [C.list]: Object.assign(new Error('The server didn’t answer in time.'), { code: 'TIMEOUT', name: 'TimeoutError' }),
    [C.dataset]: refusedAs('scope'),
    [C.game]: xrpcError(429, 'RateLimitExceeded'),
    [C.challenge]: refusedAs('a-code-from-a-newer-backend'),
    [C.challengeParticipant]: xrpcError(404, 'XRPCNotSupported'),
  }
  const whyAgent = {
    com: {
      atproto: {
        space: {
          listRecords: async (p) => {
            if (failures[p.collection]) throw failures[p.collection]
            return { data: { records: [] } }
          },
        },
      },
    },
  }
  const why = await svc.loadSpaceBundle(whyAgent, ME, THEIRS)
  W.why = [why.failed, why.failedWhy, why.truncated]
  W.whyCode = why.failedCode
  // D6: the alpha's own answers that name the code closing a space to you.
  const alphaFailures = {
    [C.entry]: xrpcError(400, 'SpaceDeleted', 'Space has been deleted'),
    [C.folder]: xrpcError(403, 'AppNotAuthorized', 'App not authorized'),
    [C.number]: xrpcError(400, 'SpaceNotFound', 'Space not found'),
    [C.time]: xrpcError(401, 'InvalidClientAttestation', 'Invalid client attestation'),
  }
  const alphaAgent = { com: { atproto: { space: { listRecords: async (p) => {
    if (alphaFailures[p.collection]) throw alphaFailures[p.collection]
    return { data: { records: [] } }
  } } } } }
  const alpha = await svc.loadSpaceBundle(alphaAgent, ME, THEIRS)
  W.alphaWhy = [alpha.failedWhy, alpha.failedCode]
  W.closedCodes = [
    svc.spaceReadClosedCode(xrpcError(400, 'SpaceNotFound')),
    svc.spaceReadClosedCode(xrpcError(503, 'Unavailable')),
    svc.spaceReadClosedCode(refusedAs('deactivated')),
    svc.spaceReadClosedCode(refusedAs('scope')),
    svc.spaceReadClosedCode(null),
  ]

  // A /spaces/read answer that names failures is a partial read, whatever
  // the codes; never a refusal.
  W.readCalls = []
  let answer = null
  const readClient = { readSpace: async (...a) => (W.readCalls.push(a), answer) }
  const failuresRead = async (failuresList, extra = {}) => {
    answer = { space: THEIRS, records: [], writers: [], partial: false, truncated: false, failures: failuresList, ...extra }
    return svc.readAcrossMembers(readClient, THEIRS, [C.folder]).then(
      (out) => [out.partial, out.truncated, out.failures.length],
      (e) => ['threw', e.code, e.refused],
    )
  }
  W.failureCodes = [
    await failuresRead([{ did: 'did:plc:a', code: 'budget', collections: [C.folder] }]),
    await failuresRead([{ did: 'did:plc:a', code: 'refused' }]),
    await failuresRead([{ did: 'did:plc:a', code: 'a-code-from-a-newer-backend' }, 'junk', null]),
    await failuresRead([], { truncated: true }),
    await failuresRead([]),
  ]
  const cutOut = { failures: [{ did: 'did:plc:a', code: 'truncated', collections: [C.entry] }, { did: 'did:plc:b', code: 'timeout', collections: [C.entry] }, { did: 'did:plc:c', code: 'truncated' }] }
  const cutShort = exp(svc, 'readCutShort')
  W.cutShort = [cutShort(cutOut, 'did:plc:a', C.entry), cutShort(cutOut, 'did:plc:a', C.number), cutShort(cutOut, 'did:plc:b', C.entry), cutShort(cutOut, 'did:plc:c', C.entry), cutShort({}, 'did:plc:a', C.entry)]

  // The store: a sign-in whose grant doesn't cover hosted groups keeps the
  // hosted group last listed (F2-2), and reads nothing from it.
  store.resetSpaces()
  localStorage.setItem(`tracker-spaces-${ME}`, JSON.stringify({ v: 2, supported: true, personal: PERSONAL, listed: { personal: [PERSONAL], group: [THEIRS], hostedGroup: [HOSTED_A] } }))
  localStorage.setItem(`tracker-spaces-support-${ME}`, JSON.stringify({ v: true }))
  svc.resetSupportCache()
  localStorage.setItem(`tracker-spaces-support-${ME}`, JSON.stringify({ v: true }))
  const cleared = []
  let failClear = false
  let membersAnswer = async () => ({ records: [], writers: [], partial: false })
  W.storeReads = []
  const agent2 = {
    com: {
      atproto: {
        space: {
          ...agent.com.atproto.space,
          clearRecords: async (p) => {
            // While the clear is out, `clearing` says since when (item 8).
            W.clearingOut = W.clearingOut || []
            W.clearingOut.push(typeof store.getSpaceState().clearing?.[p.space])
            if (failClear) throw xrpcError(503, 'Unavailable')
            cleared.push(p)
            return { data: {} }
          },
        },
        memberspace: agent.com.atproto.memberspace,
      },
    },
  }
  const noHosted = {
    agent: agent2,
    session: { did: ME },
    capabilities: { spaces: true, spaceTypes: { personal: true, group: true, hostedGroup: false }, spacesEnv: true, groups: false },
    readSpace: async (space, collections, opts) => {
      W.storeReads.push([space, collections])
      if (collections.includes(MEMBER_COLLECTION)) return membersAnswer(space, collections, opts)
      return { space, records: [], writers: [], partial: false }
    },
  }
  const linkState = exp(store, 'spaceLinkState')
  W.waitBefore = linkState(THEIRS)
  // A challenge link read before this store knows the account waits for it.
  const { loadGroupChallenges } = await import('../src/hooks/useGroupsChallenges.js')
  const early = loadGroupChallenges(noHosted, THEIRS, { force: true })
  await store.initSpaces(noHosted, ME)
  await settle(40)
  W.earlyRead = (await early)?.status
  W.uncovered = [store.allSpaceUris().includes(HOSTED_A), JSON.parse(localStorage.getItem(`tracker-spaces-${ME}`) || '{}').listed?.hostedGroup, store.getSpaceState().ownListing, store.spaceTypeCovered(SPACE_TYPES.hostedGroup)]
  W.uncoveredRead = W.storeReads.filter(([sp]) => sp === HOSTED_A).length

  // Delete what I wrote: `cleared` says when, only once the clear came back (I3).
  const epoch = store.getSpaceState().dataEpoch
  W.clearOk = await store.deleteMyData(THEIRS)
  W.cleared = [typeof store.getSpaceState().cleared?.[THEIRS], store.getSpaceState().dataEpoch - epoch, cleared.map((p) => [p.space, p.repo])]
  failClear = true
  const OTHER = `at://did:plc:owner/space/${SPACE_TYPES.group}/3kother`
  W.clearFail = [await store.deleteMyData(OTHER), store.getSpaceState().cleared?.[OTHER] === undefined]
  failClear = false
  W.clearingAfter = [store.getSpaceState().clearing?.[THEIRS], store.getSpaceState().clearing?.[OTHER]]

  // Who is in a group, read in part: kept as partial (the loadMembers note).
  const memberRec = (rkey) => ({ uri: `${THEIRS}/did:plc:owner/${MEMBER_COLLECTION}/${rkey}`, did: 'did:plc:owner', collection: MEMBER_COLLECTION, rkey, value: {} })
  membersAnswer = async () => ({ records: [memberRec('did:plc:joined')], writers: ['did:plc:owner', 'did:plc:joined'], partial: false, failures: [{ did: 'did:plc:owner', code: 'timeout' }] })
  await store.loadMembers(THEIRS)
  W.membersPartial = [store.getSpaceState().membersStateBySpace[THEIRS], store.getSpaceState().membersPartialBySpace?.[THEIRS], store.getSpaceState().membersBySpace[THEIRS].map((m) => m.did)]
  membersAnswer = async () => ({ records: [memberRec('did:plc:joined')], writers: ['did:plc:owner', 'did:plc:joined'], partial: false })
  await store.loadMembers(THEIRS)
  W.membersWhole = [store.getSpaceState().membersStateBySpace[THEIRS], THEIRS in (store.getSpaceState().membersPartialBySpace || {})]
  // verify:data6: a group's page asks for its members from three places as
  // it opens (the rows, the page, Friends' strip): one read answers them all.
  let memberReads = 0
  membersAnswer = async () => (memberReads++, await settle(20), { records: [memberRec('did:plc:joined')], writers: ['did:plc:owner', 'did:plc:joined'], partial: false })
  const asks = await Promise.all([store.loadMembers(THEIRS), store.loadMembers(THEIRS), store.loadMembers(THEIRS)])
  W.membersOnce = [memberReads, asks.map((m) => m.length)]
  await store.loadMembers(THEIRS)
  W.membersOnce.push(memberReads)

  // A record's link into a group (F2-5): read at once only where the group is yours.
  const STRANGER = `at://did:plc:stranger/space/${SPACE_TYPES.group}/3kstranger`
  const NEW_HOSTED = U.hostedSpaceUri('did:plc:grpq')
  W.links = [PERSONAL, THEIRS, GROUP('3kmine'), STRANGER, NEW_HOSTED].map((u) => linkState(u))
  const readsBefore = W.storeReads.length
  W.strangerChallenges = (await loadGroupChallenges(noHosted, STRANGER))?.status
  W.strangerRead = W.storeReads.length - readsBefore
  exp(store, 'confirmSpaceLink')(STRANGER)
  W.strangerOpened = [linkState(STRANGER), store.getSpaceState().opened?.[STRANGER] === true, store.groupConfirmed(STRANGER)]
  W.strangerThen = (await loadGroupChallenges(noHosted, STRANGER))?.status
  W.strangerReadThen = W.storeReads.length - readsBefore
  store.resetSpaces()
  W.linkReset = [linkState(STRANGER), Object.keys(store.getSpaceState().opened || {}).length, Object.keys(store.getSpaceState().cleared || {}).length]
}

group('your own records in a space, read whole; why a read failed (I1)', () => {
  check('6200 entries: every one, at the largest page the alpha allows, not 5000 (critic-1, B2-1)', () => {
    eq(W.whole, [6200, false, 6200, [1000, 1000, 1000, 1000, 1000, 1000, 1000]])
    eq(W.bundle, [6200, [], [], {}], 'the bundle holds them all, nothing failed or cut')
  })
  check('a page too long for the backend to hand back is asked again shorter, and only so far', () => {
    eq(W.halved, [600, [1000, 500, 250, 250, 250]], 'then on at the shorter page: 250, 250, 100')
    eq(W.tooLarge, [500, [1000, 500, 250, 125, 100]], 'at the floor it fails as a failed read')
  })
  check('a listing that stops before its end says so (truncated), never passes for the whole', () => {
    eq(W.endless, [svc.SPACE_LIST_MAX_PAGES, true, svc.SPACE_LIST_MAX_PAGES])
    eq(W.endlessBundle, [[TRACKER_COLLECTIONS.entry], [], svc.SPACE_LIST_MAX_PAGES], 'the bundle names it, with what it read')
    eq(W.loop, [2, true], 'a host handing back the same cursor')
  })
  check('failedWhy: definite only where the space itself said no for good', () => {
    const C = TRACKER_COLLECTIONS
    eq(W.why[0], [C.number, C.time, C.list, C.dataset, C.game, C.entry, C.folder, C.challenge, C.challengeParticipant])
    eq(W.why[1], {
      [C.number]: 'transient',
      [C.time]: 'definite',
      [C.list]: 'transient',
      [C.dataset]: 'transient',
      [C.game]: 'transient',
      [C.entry]: 'transient',
      [C.folder]: 'definite',
      [C.challenge]: 'transient',
      [C.challengeParticipant]: 'transient',
    })
    eq(W.why[2], [])
  })
  check('failedCode: the closed code a definite failure named, and only that (D6)', () => {
    const C = TRACKER_COLLECTIONS
    eq(W.whyCode, { [C.time]: 'deleted' }, 'a refusal’s own code; SpaceNotFound names none')
    eq(W.alphaWhy[0], { [C.number]: 'definite', [C.time]: 'definite', [C.entry]: 'definite', [C.folder]: 'definite' })
    eq(W.alphaWhy[1], { [C.time]: 'app-refused', [C.entry]: 'deleted', [C.folder]: 'app-refused' }, 'the alpha’s SpaceDeleted, AppNotAuthorized and InvalidClientAttestation')
    eq(W.closedCodes, [null, null, 'deactivated', null, null], 'never for SpaceNotFound, a failure for now, or a code that isn’t a closed one')
  })
  check('a /spaces/read answer naming failures is partial, whatever their codes, never a refusal', () => {
    eq(W.failureCodes, [
      [true, false, 1],
      [true, false, 1],
      [true, false, 1],
      [true, true, 0],
      [false, false, 0],
    ])
  })
  check('readCutShort: only the backend’s truncated, for that member and collection', () => eq(W.cutShort, [true, false, false, true, false]))
})

group('the space store: uncovered types, Delete what I wrote, members read in part, links into a group', () => {
  check('a sign-in that doesn’t cover hosted groups keeps the one last listed, and reads nothing from it (F2-2)', () => {
    eq(W.uncovered, [true, [HOSTED_A], 'ready', false])
    eq(W.uncoveredRead, 0)
  })
  check('Delete what I wrote: cleared[space] once the clear came back, never on a failure (I3, F2-1)', () => {
    eq(W.clearOk, true)
    eq(W.cleared, ['number', 1, [[THEIRS, ME]]])
    eq(W.clearFail, [false, true])
  })
  check('Delete what I wrote: clearing[space] while the clear is out, gone once it came back or failed (item 8)', () => {
    eq(W.clearingOut, ['number', 'number'])
    eq(W.clearingAfter, [undefined, undefined])
  })
  check('who is in a group, read in part: ready, partial kept, who was found (loadMembers)', () => {
    eq(W.membersPartial, ['ready', true, ['did:plc:owner', 'did:plc:joined']])
    eq(W.membersWhole, ['ready', false], 'a whole read clears it')
  })
  check('who is in a group, asked for three times at once: one read answers them all; a later ask reads again (verify:data6)', () => eq(W.membersOnce, [1, [2, 2, 2], 2]))
  check('a link into a group: open where it is yours, confirm where it isn’t, wait before the store knows (F2-5)', () => {
    eq(W.waitBefore, 'wait')
    eq(W.earlyRead, 'ready', 'a read asked before the store knew waits, then goes for a listed group')
    eq(W.links, ['open', 'open', 'open', 'confirm', 'confirm'])
    eq([W.strangerChallenges, W.strangerRead], ['confirm', 0], 'a challenge link reads nothing before the confirm')
    eq(W.strangerOpened, ['open', true, true])
    eq([W.strangerThen, W.strangerReadThen], ['ready', 1], 'then it reads')
    eq(W.linkReset, ['wait', 0, 0], 'signed out: forgotten')
  })
})

// ---- the BFF client: refusals throw, capabilities read defensively --------

const O = {}
{
  const self = {
    sessionToken: 'tok',
    backendUrl: 'https://bff.test',
    _failure: oauth.BackendOAuthClient.prototype._failure,
    _setSignIn() {},
    _noteSuccess() {},
  }
  const answer = (body, status = 200) => async () => ({ ok: status < 400, status, json: async () => body })
  const saved = globalThis.fetch
  try {
    put('fetch', answer({ success: true, data: { space: THEIRS, refused: 'deleted' } }))
    O.refused = await oauth.BackendOAuthClient.prototype.readSpace.call(self, THEIRS, ['x']).catch((e) => [e.code, e.refused])
    put('fetch', answer({ success: true, data: { space: THEIRS, records: [], writers: [], partial: false } }))
    O.read = await oauth.BackendOAuthClient.prototype.readSpace.call(self, THEIRS, ['x'])
    put('fetch', answer({ success: true, data: {} }))
    O.malformed = await oauth.BackendOAuthClient.prototype.readSpace.call(self, THEIRS, ['x']).then(
      () => 'read',
      (e) => e.code,
    )
    put('fetch', answer({ success: true, data: { refused: 'stuck' } }))
    O.stuck = await oauth.BackendOAuthClient.prototype.groupHost.call(self, 'createSpace', { group: 'did:plc:g' }).catch((e) => [e.code, e.refused])
    put('fetch', answer({ success: false, code: 'host_unreachable', error: 'x' }, 502))
    O.hostFail = await oauth.BackendOAuthClient.prototype.groupHost.call(self, 'getGroup', { group: 'did:plc:g' }).catch((e) => [e.code, e.status])
    // A failure that isn't the backend's own answer (no JSON body) says so,
    // for listSpaceRecords' shorter page.
    put('fetch', async () => ({ ok: false, status: 500, json: async () => Promise.reject(new SyntaxError('not JSON')) }))
    O.bodyless = await oauth.BackendOAuthClient.prototype.proxyCall.call(self, 'GET', 'com.atproto.space.listRecords', { limit: 1000 }).catch((e) => [e.status, e.code ?? null, e.bodyless === true])
    put('fetch', answer({ success: false, error: 'Upstream failed', code: 'UpstreamFailure' }, 502))
    O.withBody = await oauth.BackendOAuthClient.prototype.proxyCall.call(self, 'GET', 'com.atproto.space.listRecords', { limit: 1000 }).catch((e) => [e.status, e.code, e.bodyless === true])
    // A call's own wait (proxyCall's timeoutMs) is the one it gets.
    put('fetch', (url, init) => new Promise((resolve, reject) => init?.signal?.addEventListener('abort', () => reject(Object.assign(new Error('aborted'), { name: 'AbortError' })))))
    O.ownWait = await Promise.race([
      oauth.BackendOAuthClient.prototype.proxyCall.call(self, 'POST', 'com.atproto.space.clearRecords', {}, {}, { timeoutMs: 30 }).catch((e) => e.code),
      settle(1500).then(() => 'still waiting'),
    ])
  } finally {
    put('fetch', saved)
  }
  // Delete what I wrote waits longer than an ordinary call (verify_data.still_open).
  {
    const asked = []
    const built = oauth.BackendOAuthClient.prototype._buildAgent.call({ proxyCall: (...a) => (asked.push(a), Promise.resolve({})) })
    await built.com.atproto.space.clearRecords({ space: THEIRS, repo: ME })
    await built.com.atproto.space.listRecords({ space: THEIRS, repo: ME })
    O.clearWait = [asked[0][1], asked[0][4]?.timeoutMs ?? null, asked[1][4]?.timeoutMs ?? null]
  }
  O.capsOld = oauth.normalizeCapabilities({ spaces: true })
  O.capsNone = oauth.normalizeCapabilities(null)
  O.capsFull = oauth.normalizeCapabilities({ spaces: true, spaceTypes: { personal: true, group: true, hostedGroup: true }, spacesEnv: true, groups: true, spacesWildcard: true })
  O.capsNoHosted = oauth.normalizeCapabilities({ spaces: true, spaceTypes: { personal: true, group: true, hostedGroup: false }, groups: true })
  O.capsHosts = oauth.normalizeCapabilities({ spaces: true, groupHosts: ['opensocial.fyi', 'bad host!', 7] })
  O.trip = oauth.readCallbackQuery('?group=at%3A%2F%2Fx&signin=n1&error=invalid_scope&error_description=Unable+to+retrieve+space+declarations')

  // FE1 (D4): a /oauth/session answer that couldn't read the granted scope
  // (backend/api/oauth/session.js#buildCapabilities, scopeUnknown).
  const UNKNOWN = { spaces: null, spaceTypes: { personal: null, group: null, hostedGroup: null }, spacesEnv: true, spacesRefused: false, groups: null, spacesWildcard: null, groupHosts: ['opensocial.fyi'], scopeUnknown: true }
  const KNOWN = { spaces: true, spaceTypes: { personal: true, group: true, hostedGroup: false }, spacesEnv: true, groups: false }
  const capsDid = 'did:plc:capsme'
  const profileKey = `tracker-backend-profile-${capsDid}`
  const cachedCaps = () => JSON.parse(localStorage.getItem(profileKey) || '{}').capabilities
  const fresh = () => Object.assign(Object.create(oauth.BackendOAuthClient.prototype), { capabilities: oauth.normalizeCapabilities(null), _capsConfirmedFor: null, agent: {}, _listeners: new Set() })
  localStorage.removeItem(profileKey)
  const a = fresh()
  a._applySession({ user: { did: capsDid }, capabilities: KNOWN })
  a._applySession({ user: { did: capsDid }, capabilities: UNKNOWN })
  O.capsKept = [a.capabilities.spaces, a.capabilities.spaceTypes.personal, a.capabilities.scopeUnknown === true, cachedCaps()?.spaces]
  // A relaunch (a new client) whose answer couldn't read it: the cached profile's.
  const b = fresh()
  b._applySession({ user: { did: capsDid }, capabilities: UNKNOWN })
  O.capsCached = [b.capabilities.spaces, b.capabilities.scopeUnknown === true, cachedCaps()?.spaces]
  // Another account's confirmed capabilities never stand for this one.
  const other = fresh()
  other._applySession({ user: { did: 'did:plc:someoneelse' }, capabilities: KNOWN })
  localStorage.removeItem(profileKey)
  other._applySession({ user: { did: capsDid }, capabilities: UNKNOWN })
  // Nothing known before: the unknown answer, held as unknown, never cached.
  O.capsUnknown = [other.capabilities.scopeUnknown === true, other.capabilities.spaces, svc.capabilityReason(other.capabilities), cachedCaps() === undefined]
  O.normalUnknown = [oauth.normalizeCapabilities(UNKNOWN).scopeUnknown, 'scopeUnknown' in oauth.normalizeCapabilities(KNOWN), oauth.normalizeCapabilities(oauth.normalizeCapabilities(UNKNOWN)).scopeUnknown]
  // probeSupport on it: nothing known, nothing probed, nothing cached.
  let probed = 0
  const probeOn = (caps) => ({ agent: { com: { atproto: { space: { listSpaces: async () => (probed++, { data: { spaces: [] } }) } } } }, session: { did: capsDid }, capabilities: caps })
  svc.resetSupportCache(capsDid)
  O.probeUnknown = [await svc.probeSupport(probeOn(other.capabilities), { did: capsDid }), probed, localStorage.getItem(`tracker-spaces-support-${capsDid}`)]
  // What this device last learned still answers.
  localStorage.setItem(`tracker-spaces-support-${capsDid}`, JSON.stringify({ v: true }))
  svc.resetSupportCache()
  localStorage.setItem(`tracker-spaces-support-${capsDid}`, JSON.stringify({ v: true }))
  O.probeCached = [(await svc.probeSupport(probeOn(other.capabilities), { did: capsDid })).supported, probed]
  svc.resetSupportCache(capsDid)
  // A known answer after it is taken as it is.
  other._applySession({ user: { did: capsDid }, capabilities: { spaces: false, spacesEnv: true } })
  O.capsThen = [other.capabilities.scopeUnknown === true, svc.capabilityReason(other.capabilities), cachedCaps()?.spacesEnv]
  // The spaces store on it: no probe, no listing, and no type taken as
  // uncovered (the host says, as with a backend that names no types).
  localStorage.removeItem(`tracker-spaces-${capsDid}`)
  probed = 0
  await store.initSpaces(probeOn(oauth.normalizeCapabilities(UNKNOWN)), capsDid)
  O.storeUnknown = [store.getSpaceState().status, store.getSpaceState().reason, store.spaceTypeCovered(SPACE_TYPES.group), store.spaceTypeCovered(SPACE_TYPES.personal), probed]
  store.resetSpaces()
}

group('the BFF client', () => {
  check('a refused read throws SpaceRefused with its code (never an empty space)', () => eq(O.refused, ['SpaceRefused', 'deleted']))
  check('a read that came back is the backend’s answer', () => eq(O.read.records, []))
  check('an answer with no records is no answer either', () => eq(O.malformed, 'SpaceReadMalformed'))
  check('the group host’s refusals and failures throw with their codes', () => {
    eq(O.stuck, ['GroupRefused', 'stuck'])
    eq(O.hostFail, ['host_unreachable', 502])
  })
  check('a failure with no answer of the backend’s own is marked bodyless; one with an answer isn’t', () => {
    eq(O.bodyless, [500, null, true])
    eq(O.withBody, [502, 'UpstreamFailure', false])
  })
  check('clearRecords waits CLEAR_RECORDS_TIMEOUT_MS, not the 30 s every other call gets; a call’s own wait holds', () => {
    eq(O.clearWait, ['com.atproto.space.clearRecords', oauth.CLEAR_RECORDS_TIMEOUT_MS, null])
    ok(oauth.CLEAR_RECORDS_TIMEOUT_MS > oauth.PROXY_TIMEOUT_MS, 'longer than an ordinary call')
    eq(O.ownWait, 'TIMEOUT')
  })
  check('capabilities: an older backend’s `spaces` covers personal and group, never hosted', () => {
    eq(O.capsOld.spaceTypes, { personal: true, group: true, hostedGroup: false })
    eq([O.capsOld.spacesEnv, O.capsOld.groups, O.capsOld.spacesRefused], [true, false, false])
    eq([O.capsNone.spaces, O.capsNone.spacesEnv], [false, false])
    eq([O.capsFull.groups, O.capsFull.spacesWildcard], [true, true])
    eq(O.capsNoHosted.groups, false, 'groups need the hosted grant too')
    eq([O.capsHosts.groupHosts, O.capsNone.groupHosts], [['opensocial.fyi'], []], 'the host names, for the lookup’s words')
  })
  check('an answer that couldn’t read the scope keeps what this client confirmed, else the cached profile’s, and is never cached (FE1, D4)', () => {
    eq(O.capsKept, [true, true, false, true], 'confirmed this session: kept, and the cache keeps it')
    eq(O.capsCached, [true, false, true], 'a relaunch: the cached profile’s')
    eq(O.capsUnknown, [true, false, null, true], 'nothing known: unknown, no reason, nothing cached')
    eq(O.normalUnknown, [true, false, true], 'normalizeCapabilities carries the flag only when it is set')
  })
  check('probeSupport on an unknown scope: nothing known, never not-granted; nothing probed or cached (FE1, D4)', () => {
    eq(O.probeUnknown, [{ supported: false, reason: null }, 0, null])
    eq(O.probeCached, [true, 0], 'what this device last learned still answers')
    eq(O.capsThen, [false, 'not-granted', true], 'a known answer after it is taken, and cached')
  })
  check('the spaces store on an unknown scope: no answer yet, and no type taken as uncovered (D4)', () => eq(O.storeUnknown, ['unsupported', null, true, true, 0]))
  check('a failed sign-in comes back to its own page, its code and description apart', () => {
    eq([O.trip.error, O.trip.description, O.trip.signin, O.trip.search], ['invalid_scope', 'Unable to retrieve space declarations', 'n1', '?group=at%3A%2F%2Fx'])
    eq(authWords.returnPathFor('/friends/groups?group=x&error=e&error_description=d'), '/friends/groups?group=x')
    eq(authWords.signInErrorWords('server_error', 'Request timed out'), authWords.SIGN_IN_WORDS.unavailable, 'the description, when the code says nothing')
    eq(authWords.signInErrorWords('access_denied', 'timed out'), authWords.SIGN_IN_WORDS.cancelled, 'the code first')
  })
})

// ---- the tracker store: one load at a cold start, the space lane ----------

let esbuild = null
try {
  esbuild = await import('esbuild')
} catch {
  esbuild = null
}
const OUTBOX_STUB = `
const ops = (globalThis.__spaceOps = new Map())
export const opKey = (did, collection, rkey, space = null) => (space ? did + '::' + space + '::' + collection + '::' + rkey : did + '::' + collection + '::' + rkey)
export async function addOp(op) { ops.set(op.key, op) }
export async function addOps(list) { for (const op of list) ops.set(op.key, op) }
export async function deleteOp(key) { ops.delete(key) }
export async function deleteOpIf(key, op) { if (ops.get(key)?.id === op.id) ops.delete(key) }
export async function getOps(did) { return [...ops.values()].filter((o) => o.did === did).sort((a, b) => a.ts - b.ts) }
export async function getOp(key) { return ops.get(key) }
export async function countOps(did) { return (await getOps(did)).length }
`
const TOAST_STUB = `
const T = (globalThis.__spaceToasts = [])
let n = 0
export function pushToast(message, type = 'info') { const id = ++n; T.push({ id, message, type }); return id }
export function dismissToast(id) { const i = T.findIndex((t) => t.id === id); if (i >= 0) T.splice(i, 1) }
export function toastShowing(id) { return T.some((t) => t.id === id) }
export const useToasts = () => T
`
async function bundleStores() {
  const custom = { 'src/state/outbox.js': OUTBOX_STUB, 'src/state/toastStore.js': TOAST_STUB }
  const customAbs = Object.fromEntries(Object.entries(custom).map(([k, v]) => [path.join(ROOT, k), v]))
  const out = await esbuild.build({
    stdin: {
      contents: "export * from './trackerStore.js'; export * as spaces from './spaceStore.js'; export * as sync from './syncStore.js'",
      loader: 'js',
      resolveDir: path.join(ROOT, 'src/state'),
      sourcefile: 'check-spaces-store.js',
    },
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
    plugins: [
      {
        name: 'store-stubs',
        setup(build) {
          build.onResolve({ filter: /^\./ }, async (args) => {
            if (args.pluginData?.skip) return undefined
            const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
            return customAbs[r.path] != null ? { path: r.path, namespace: 'custom' } : r
          })
          build.onLoad({ filter: /.*/, namespace: 'custom' }, (a) => ({ contents: customAbs[a.path], loader: 'js' }))
        },
      },
    ],
  })
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}

// ---- the page hooks over a record's link into a group (F2-5, F4-5) --------
//
// useSpaceRecord and useActivityItem, run in a small stand-in for React (one
// mounted hook at a time, effects after each render, a state change renders
// again) against the real space store and service, with the session,
// profiles and public reads stubbed.

const REACT_STUB = `
let slots = []
let at = 0
let effects = []
let queued = false
let renderFn = null
const same = (a, b) => !!a && !!b && a.length === b.length && a.every((x, i) => Object.is(x, b[i]))
function schedule() {
  if (queued || !renderFn) return
  queued = true
  queueMicrotask(() => {
    queued = false
    if (renderFn) renderFn()
  })
}
export function useState(init) {
  const k = at++
  if (!(k in slots)) slots[k] = { v: typeof init === 'function' ? init() : init }
  const h = slots[k]
  return [h.v, (n) => { const v = typeof n === 'function' ? n(h.v) : n; if (!Object.is(v, h.v)) { h.v = v; schedule() } }]
}
export function useRef(v) { const k = at++; if (!(k in slots)) slots[k] = { current: v }; return slots[k] }
export function useMemo(fn, deps) { const k = at++; const h = slots[k]; if (h && same(h.deps, deps)) return h.v; const v = fn(); slots[k] = { v, deps }; return v }
export function useCallback(fn, deps) { return useMemo(() => fn, deps) }
export function useEffect(fn, deps) {
  const k = at++
  const h = slots[k]
  if (h && deps && same(h.deps, deps)) return
  const prev = h && h.cleanup
  slots[k] = { deps, cleanup: null }
  effects.push(() => { if (prev) prev(); const c = fn(); slots[k].cleanup = typeof c === 'function' ? c : null })
}
export const useLayoutEffect = useEffect
export function useSyncExternalStore(sub, get) { const k = at++; if (!(k in slots)) slots[k] = { un: sub(schedule) }; return get() }
export function useId() { return ':r' + at++ + ':' }
export function __mount(hook) {
  __unmount()
  const box = { value: undefined }
  renderFn = () => { at = 0; effects = []; box.value = hook(); const run = effects; effects = []; for (const e of run) e() }
  renderFn()
  return box
}
export function __unmount() {
  for (const s of slots) { if (s && s.cleanup) s.cleanup(); if (s && typeof s.un === 'function') s.un() }
  slots = []
  renderFn = null
}
export default { useState, useRef, useMemo, useCallback, useEffect, useLayoutEffect, useSyncExternalStore, useId }
`
const HOOK_STUBS = {
  'src/hooks/useAuth.js': 'export function useAuth() { return globalThis.__hookAuth } export function hadSession() { return true } export default useAuth',
  'src/hooks/useSignedOut.js': 'export function useSignedOut() { return false } export default useSignedOut',
  'src/state/trackerStore.js': 'export function useTrackers() { return globalThis.__hookTrackers || { trackers: [], entriesByTracker: {} } } export function spaceOf() { return null }',
  'src/services/bskyService.js': 'export async function getProfiles(dids) { (globalThis.__hookEvents ||= []).push("profiles"); return new Map() }',
  'src/utils/didResolver.js': 'export async function getRecordFromPds() { throw Object.assign(new Error("RecordNotFound"), { status: 400 }) }',
  'src/state/toastStore.js': 'export function pushToast() { return 1 } export function dismissToast() {} export function toastShowing() { return false } export const useToasts = () => []',
}
async function bundleHooks() {
  const customAbs = Object.fromEntries(Object.entries(HOOK_STUBS).map(([k, v]) => [path.join(ROOT, k), v]))
  const out = await esbuild.build({
    stdin: {
      contents:
        "export * from './useSpaceRecord.js'; export * from './useActivityItem.js'; export { readChallenge, readState as challengeReadState } from './useChallengeRecord.js'; export { useChallengeList } from './useChallengeList.js'; export { resetSupportCache } from '../services/spaceService.js'; export * as spaces from '../state/spaceStore.js'; export * as sync from '../state/syncStore.js'; export { __mount, __unmount } from 'react'",
      loader: 'js',
      resolveDir: path.join(ROOT, 'src/hooks'),
      sourcefile: 'check-spaces-hooks.js',
    },
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
    plugins: [
      {
        name: 'hook-stubs',
        setup(build) {
          build.onResolve({ filter: /^react$/ }, () => ({ path: 'react', namespace: 'custom-react' }))
          build.onLoad({ filter: /.*/, namespace: 'custom-react' }, () => ({ contents: REACT_STUB, loader: 'js' }))
          build.onResolve({ filter: /^\./ }, async (args) => {
            if (args.pluginData?.skip) return undefined
            const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
            return customAbs[r.path] != null ? { path: r.path, namespace: 'custom' } : r
          })
          build.onLoad({ filter: /.*/, namespace: 'custom' }, (a) => ({ contents: customAbs[a.path], loader: 'js' }))
        },
      },
    ],
  })
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}

const H = { skipped: !esbuild }
const ENTRY_NSID = TRACKER_COLLECTIONS.entry
const NUMBER_NSID = TRACKER_COLLECTIONS.number
const MEMBER_DID = 'did:plc:mem'
if (esbuild) {
  const HB = await bundleHooks()
  const ENTRY = TRACKER_COLLECTIONS.entry
  const NUMBER = TRACKER_COLLECTIONS.number
  const MEMBER = 'did:plc:mem'
  const STRANGER = `at://did:plc:stranger/space/${SPACE_TYPES.group}/3kstranger`
  const LISTED = THEIRS
  const trackerIn = (sp) => `${sp}/${MEMBER}/${NUMBER}/3ktrack`
  const entryIn = (sp, rkey = '3kentry') => `${sp}/${MEMBER}/${ENTRY}/${rkey}`
  const recordsIn = (sp) => [
    { uri: trackerIn(sp), did: MEMBER, collection: NUMBER, rkey: '3ktrack', value: { $type: NUMBER, name: 'Laps', inputMethod: 'counter' } },
    { uri: entryIn(sp), did: MEMBER, collection: ENTRY, rkey: '3kentry', value: { $type: ENTRY, tracker: trackerIn(sp), trackerKind: 'number', date: '2026-10-30', value: 3 } },
  ]
  const events = (globalThis.__hookEvents = [])
  const reads = []
  const readAsks = []
  let answerFor = (sp) => ({ space: sp, records: recordsIn(sp), writers: [MEMBER], partial: false })
  const hookClient = {
    agent: { com: { atproto: { space: { listSpaces: async (p) => ({ data: { spaces: (p.spaceType === SPACE_TYPES.group ? [LISTED] : p.spaceType === SPACE_TYPES.personal ? [PERSONAL] : []).map((uri) => ({ uri })) } }) } } } },
    session: { did: ME },
    capabilities: { spaces: true, spaceTypes: { personal: true, group: true, hostedGroup: false }, spacesEnv: true },
    readSpace: async (space, collections, opts) => {
      reads.push(space)
      readAsks.push({ collections, record: opts?.record || null })
      events.push('read')
      await settle(15)
      events.push('read-done')
      return answerFor(space)
    },
  }
  globalThis.__hookAuth = { oauthClient: hookClient, session: { did: ME, handle: 'me.test' } }
  localStorage.removeItem(`tracker-spaces-${ME}`)
  localStorage.setItem(`tracker-spaces-support-${ME}`, JSON.stringify({ v: true }))
  HB.sync.setSync({ online: true })
  await HB.spaces.initSpaces(hookClient, ME)
  await settle(60)
  reads.length = 0

  // A tracker's link into a group that isn't yours: nothing read, then Open.
  let box = HB.__mount(() => HB.useSpaceRecord(trackerIn(STRANGER)))
  await settle(60)
  H.trackerAsk = [box.value.status, box.value.reason, reads.length]
  box.value.retry()
  await settle(60)
  H.trackerRetry = [box.value.status, reads.length]
  ;(box.value.open || (() => {}))()
  await settle(80)
  H.trackerOpened = [box.value.status, box.value.record?.rkey || null, reads.filter((sp) => sp === STRANGER).length]
  // One in a group of yours reads at once.
  reads.length = 0
  box = HB.__mount(() => HB.useSpaceRecord(trackerIn(LISTED)))
  await settle(80)
  H.trackerListed = [box.value.status, reads.length]

  // An entry's link into a group that isn't yours: the same, and its owner's
  // profile is asked beside the records, not after them.
  const STRANGER2 = `at://did:plc:stranger/space/${SPACE_TYPES.group}/3kstranger2`
  reads.length = 0
  box = HB.__mount(() => HB.useActivityItem(MEMBER, '3kentry', { uri: entryIn(STRANGER2) }))
  await settle(60)
  H.entryAsk = [box.value.confirm, box.value.failed, box.value.loading, !!box.value.item, reads.length]
  box.value.retry()
  await settle(60)
  H.entryRetry = reads.length
  events.length = 0
  readAsks.length = 0
  ;(box.value.open || (() => {}))()
  await settle(140)
  H.entryOpened = [box.value.confirm, box.value.failed, box.value.item?.name || null, reads.length]
  H.entryOrder = [...events]
  // F4-5: the entry, then its tracker, each asked for as the one record.
  H.entryAsks = readAsks.map((a) => [a.collections.join(','), a.record ? `${a.record.did}/${a.record.collection}/${a.record.rkey}` : null])
  // A listing cut short before the entry, for good: `cut`; a timeout isn't.
  answerFor = (sp) => ({ space: sp, records: [], writers: [MEMBER], partial: true, truncated: true, failures: [{ did: MEMBER, code: 'truncated', collections: [ENTRY] }] })
  box = HB.__mount(() => HB.useActivityItem(MEMBER, '3kcut', { uri: entryIn(LISTED, '3kcut') }))
  await settle(100)
  H.entryCut = [box.value.failed, box.value.cut, box.value.confirm]
  answerFor = (sp) => ({ space: sp, records: [], writers: [MEMBER], partial: true, truncated: false, failures: [{ did: MEMBER, code: 'timeout', collections: [ENTRY] }] })
  box = HB.__mount(() => HB.useActivityItem(MEMBER, '3kslow', { uri: entryIn(LISTED, '3kslow') }))
  await settle(100)
  H.entrySlow = [box.value.failed, box.value.cut]
  HB.__unmount()

  // D1: a challenge's link into a group that isn't yours reads nothing and
  // stays 'unread' (never 'unreachable') until the person says to open it.
  const STRANGER3 = `at://did:plc:stranger/space/${SPACE_TYPES.group}/3kstranger3`
  const CHALL = `${STRANGER3}/did:plc:stranger/${TRACKER_COLLECTIONS.challenge}/3kch`
  reads.length = 0
  const asked = await HB.readChallenge(CHALL, { oauthClient: hookClient, did: ME })
  H.challengeAsk = [asked, HB.challengeReadState(CHALL), reads.length]
  HB.spaces.confirmSpaceLink(STRANGER3)
  answerFor = (sp) => ({ space: sp, records: [{ uri: CHALL, did: 'did:plc:stranger', collection: TRACKER_COLLECTIONS.challenge, rkey: '3kch', value: { $type: TRACKER_COLLECTIONS.challenge, name: 'Swim 20 km' } }], writers: ['did:plc:stranger'], partial: false })
  const got = await HB.readChallenge(CHALL, { oauthClient: hookClient, did: ME, force: true })
  H.challengeOpened = [got?.value?.name || null, HB.challengeReadState(CHALL), reads.filter((sp) => sp === STRANGER3).length]

  // E4: Your challenges (useChallengeList) never spins on a challenge whose
  // group only waits for Open: the row says so ('confirm'), and once the
  // link opens, whoever opened it, the list reads it.
  const STRANGER4 = `at://did:plc:stranger/space/${SPACE_TYPES.group}/3kstranger4`
  const CHALL4 = `${STRANGER4}/did:plc:stranger/${TRACKER_COLLECTIONS.challenge}/3kch4`
  globalThis.__hookTrackers = { trackers: [], entriesByTracker: {}, challenges: [], participations: [{ uri: `${STRANGER4}/${ME}/${TRACKER_COLLECTIONS.challengeParticipant}/3kpart4`, value: { challenge: CHALL4 } }] }
  answerFor = (sp) => ({ space: sp, records: [{ uri: CHALL4, did: 'did:plc:stranger', collection: TRACKER_COLLECTIONS.challenge, rkey: '3kch4', value: { $type: TRACKER_COLLECTIONS.challenge, name: 'Climb 1000 m' } }], writers: ['did:plc:stranger'], partial: false })
  reads.length = 0
  box = HB.__mount(() => HB.useChallengeList(new Date('2026-10-30T12:00:00Z')))
  await settle(60)
  H.listAsk = [box.value.items.map((it) => it.state), box.value.loading, reads.length]
  HB.spaces.confirmSpaceLink(STRANGER4)
  await settle(100)
  H.listOpened = [box.value.items.map((it) => [it.state, it.challenge?.value?.name || null]), box.value.loading, reads.filter((sp) => sp === STRANGER4).length]
  HB.__unmount()
  globalThis.__hookTrackers = null
  HB.spaces.resetSpaces()

  // D7: an account where spaces don't work never asks to open a group link:
  // it can't be opened here, and nothing is read.
  const offClient = { ...hookClient, capabilities: { spaces: false, spacesEnv: false } }
  globalThis.__hookAuth = { oauthClient: offClient, session: { did: ME, handle: 'me.test' } }
  localStorage.removeItem(`tracker-spaces-${ME}`)
  await HB.spaces.initSpaces(offClient, ME)
  await settle(40)
  reads.length = 0
  box = HB.__mount(() => HB.useActivityItem(MEMBER, '3kentry', { uri: entryIn(STRANGER) }))
  await settle(60)
  H.offEntry = [box.value.confirm, box.value.failed, box.value.refused, box.value.loading, reads.length]
  box.value.retry()
  await settle(40)
  H.offRetry = reads.length
  box = HB.__mount(() => HB.useSpaceRecord(trackerIn(STRANGER)))
  await settle(60)
  H.offTracker = [box.value.status, box.value.reason, reads.length]
  HB.__unmount()
  HB.spaces.resetSpaces()
  // Where the check that says so got no answer, it is no "can't": it didn't
  // load, nothing asks or is read, and Try again asks the check again.
  let probes = 0
  const downClient = {
    ...hookClient,
    agent: {
      com: {
        atproto: {
          space: {
            listSpaces: async () => {
              probes++
              throw Object.assign(new Error('Service unavailable'), { status: 503 })
            },
          },
        },
      },
    },
  }
  globalThis.__hookAuth = { oauthClient: downClient, session: { did: ME, handle: 'me.test' } }
  localStorage.removeItem(`tracker-spaces-${ME}`)
  localStorage.removeItem(`tracker-spaces-support-${ME}`)
  HB.resetSupportCache()
  await HB.spaces.initSpaces(downClient, ME)
  await settle(40)
  H.downState = [HB.spaces.getSpaceState().status, HB.spaces.getSpaceState().reason]
  reads.length = 0
  box = HB.__mount(() => HB.useActivityItem(MEMBER, '3kentry', { uri: entryIn(STRANGER) }))
  await settle(60)
  H.downEntry = [box.value.confirm, box.value.failed, box.value.refused, reads.length]
  let before = probes
  box.value.retry()
  await settle(60)
  H.downEntryRetry = [probes - before, reads.length]
  box = HB.__mount(() => HB.useSpaceRecord(trackerIn(STRANGER)))
  await settle(60)
  H.downTracker = [box.value.status, box.value.reason, reads.length]
  before = probes
  box.value.retry()
  await settle(60)
  H.downTrackerRetry = probes - before
  HB.__unmount()
  HB.spaces.resetSpaces()
  globalThis.__hookAuth = { oauthClient: hookClient, session: { did: ME, handle: 'me.test' } }
}

// verify:data6 (D1): a challenge link into a group of yours while the spaces
// store is still finding out which groups those are, for longer than
// loadGroupChallenges waits (whenSpacesKnown; 60 ms in this copy of the
// store, 10 s in the app). Nothing was asked of the person, so it is no
// 'unread' (a page that would wait for good, since nothing reads it again):
// it couldn't be read, with Try again, as before D1.
if (esbuild) {
  const SS = path.join(ROOT, 'src/state/spaceStore.js')
  const slowStubs = {
    ...Object.fromEntries(Object.entries(HOOK_STUBS).map(([k, v]) => [path.join(ROOT, k), v])),
    [SS]: `import * as real from 'real:${SS}'\nexport * from 'real:${SS}'\nexport function whenSpacesKnown() { return real.whenSpacesKnown(60) }`,
  }
  const out = await esbuild.build({
    stdin: { contents: "export { readChallenge, readState } from './useChallengeRecord.js'; export * as spaces from '../state/spaceStore.js'", loader: 'js', resolveDir: path.join(ROOT, 'src/hooks'), sourcefile: 'check-spaces-slow.js' },
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
    plugins: [
      {
        name: 'slow-spaces',
        setup(build) {
          build.onResolve({ filter: /^react$/ }, () => ({ path: 'react', namespace: 'custom-react' }))
          build.onLoad({ filter: /.*/, namespace: 'custom-react' }, () => ({ contents: REACT_STUB, loader: 'js' }))
          build.onResolve({ filter: /^real:/ }, (args) => ({ path: args.path.slice(5) }))
          build.onResolve({ filter: /^\./ }, async (args) => {
            if (args.pluginData?.skip) return undefined
            const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
            return slowStubs[r.path] != null ? { path: r.path, namespace: 'custom' } : r
          })
          build.onLoad({ filter: /.*/, namespace: 'custom' }, (a) => ({ contents: slowStubs[a.path], loader: 'js' }))
        },
      },
    ],
  })
  const SL = await import(`data:text/javascript;base64,${Buffer.from(`${out.outputFiles[0].text}\n// slow`).toString('base64')}`)
  const MINE = `at://did:plc:owner/space/${SPACE_TYPES.group}/3kmineslow`
  const CHS = `${MINE}/did:plc:owner/${TRACKER_COLLECTIONS.challenge}/3kchslow`
  let release
  const listed = new Promise((r) => (release = r))
  let slowReads = 0
  const slowClient = {
    session: { did: ME },
    capabilities: { spaces: true, spacesEnv: true, spaceTypes: { personal: true, group: true, hostedGroup: false } },
    agent: { com: { atproto: { space: { listSpaces: async ({ spaceType }) => (await listed, { data: { spaces: spaceType === SPACE_TYPES.group ? [{ uri: MINE }] : [] } }) } } } },
    readSpace: async (space, collections) => {
      if (collections.includes(TRACKER_COLLECTIONS.challenge)) slowReads++
      return { space, records: [{ uri: CHS, did: 'did:plc:owner', collection: TRACKER_COLLECTIONS.challenge, rkey: '3kchslow', value: { $type: TRACKER_COLLECTIONS.challenge, name: 'Row 50 km' } }], writers: ['did:plc:owner'], partial: false }
    },
  }
  const meSlow = 'did:plc:meslow'
  localStorage.removeItem(`tracker-spaces-${meSlow}`)
  localStorage.removeItem(`tracker-spaces-support-${meSlow}`)
  SL.spaces.initSpaces(slowClient, meSlow)
  const first = await SL.readChallenge(CHS, { oauthClient: slowClient, did: meSlow })
  H.slowWait = [first, SL.spaces.getSpaceState().status, SL.readState(CHS), slowReads]
  release()
  await settle(80)
  const again = await SL.readChallenge(CHS, { oauthClient: slowClient, did: meSlow, force: true })
  H.slowAfter = [SL.spaces.spaceLinkState(MINE), again?.value?.name || null, SL.readState(CHS), slowReads]
  SL.spaces.resetSpaces()
}

group('a record’s link into a group: asked first, then read (F2-5); one entry’s read (F4-5)', () => {
  if (H.skipped) {
    console.log('  (skipped: esbuild is not installed)')
    return
  }
  check('a tracker in a group that isn’t yours: confirm, nothing read; Try again reads nothing', () => {
    eq(H.trackerAsk, ['confirm', 'confirm', 0])
    eq(H.trackerRetry, ['confirm', 0])
  })
  check('open() says to, then it reads that group once', () => eq(H.trackerOpened, ['ready', '3ktrack', 1]))
  check('a tracker in a group of yours reads at once', () => eq(H.trackerListed, ['ready', 1]))
  check('an entry in a group that isn’t yours: confirm (with failed, never gone), nothing read until open()', () => {
    eq(H.entryAsk, [true, true, false, false, 0])
    eq(H.entryRetry, 0)
    eq(H.entryOpened, [false, false, 'Laps', 2])
  })
  check('an entry and its tracker are each read as one record, never the member’s whole listing (F4-5)', () =>
    eq(H.entryAsks, [
      [ENTRY_NSID, `${MEMBER_DID}/${ENTRY_NSID}/3kentry`],
      [NUMBER_NSID, `${MEMBER_DID}/${NUMBER_NSID}/3ktrack`],
    ]),
  )
  check('its owner’s profile is asked beside the records, not after them', () => ok(H.entryOrder.indexOf('profiles') >= 0 && H.entryOrder.indexOf('profiles') < H.entryOrder.indexOf('read-done'), H.entryOrder.join(' ')))
  check('a listing cut short before the entry for good says cut; a timeout is only a failed read', () => {
    eq(H.entryCut, [true, true, false])
    eq(H.entrySlow, [true, false])
  })
  check('a challenge in a group not opened yet reads nothing and stays unread, never unreachable (D1)', () => {
    eq(H.challengeAsk, [null, 'unread', 0])
    eq(H.challengeOpened, ['Swim 20 km', 'ready', 1], 'once it is opened, it reads')
  })
  check('Your challenges: a challenge whose group only needs Open says confirm, never loading, and reads once it opens (E4)', () => {
    eq(H.listAsk, [['confirm'], false, 0], 'the row waits for Open; the list isn’t loading')
    eq(H.listOpened, [[['ready', 'Climb 1000 m']], false, 1], 'opened: read once, and ready')
  })
  check('a challenge link while the spaces store is still finding out your groups: unreachable with Try again, never unread for good (verify:data6, D1)', () => {
    eq(H.slowWait, [null, 'checking', 'unreachable', 0], 'nothing read, nothing asked of the person: it couldn’t be read yet')
    eq(H.slowAfter, ['open', 'Row 50 km', 'ready', 1], 'once the store knows it is yours, Try again reads it')
  })
  check('spaces off for the account: a group link never asks, says it can’t be opened here, reads nothing (D7)', () => {
    eq(H.offEntry, [false, true, 'unsupported', false, 0], 'an entry: failed, refused unsupported, no confirm')
    eq(H.offRetry, 0, 'Try again reads nothing')
    eq(H.offTracker, ['unavailable', 'unsupported', 0], 'a tracker, as before')
  })
  check('the spaces check got no answer: no ask, no “can’t”, it didn’t load; Try again asks the check again (D7)', () => {
    eq(H.downState, ['unsupported', null])
    eq(H.downEntry, [false, true, null, 0])
    ok(H.downEntryRetry[0] >= 1 && H.downEntryRetry[1] === 0, `the check is asked again, the group isn’t read (${H.downEntryRetry})`)
    eq(H.downTracker, ['unavailable', 'error', 0])
    ok(H.downTrackerRetry >= 1, `a tracker’s Try again asks the check again too (${H.downTrackerRetry})`)
  })
})

const T = { skipped: !esbuild }
if (esbuild) {
  const B = await bundleStores()
  const toasts = globalThis.__spaceToasts
  const ops = globalThis.__spaceOps
  const reads = []
  const empty = async () => ({ data: { records: [] } })
  const none = async () => {
    throw Object.assign(new Error('RecordNotFound'), { status: 400, error: 'RecordNotFound' })
  }
  let spacePut = async () => ({ data: {} })
  let publicPut = async () => ({ data: {} })
  const written = []
  const repo = {
    listRecords: async (p) => {
      reads.push(`repo ${p.collection}`)
      return empty()
    },
    getRecord: none,
    describeRepo: async () => ({ data: { collections: [] } }),
    putRecord: async (p) => {
      await publicPut(p)
      written.push(`public ${p.collection}`)
      return { data: {} }
    },
    deleteRecord: async () => ({ data: {} }),
    createRecord: async () => ({ data: {} }),
  }
  const space = {
    listRecords: async (p) => {
      reads.push(`space ${p.space} ${p.collection}`)
      return empty()
    },
    listSpaces: async (p) => ({ data: { spaces: (p.spaceType === SPACE_TYPES.personal ? [PERSONAL] : []).map((uri) => ({ uri })) } }),
    putRecord: async (p) => {
      await spacePut(p)
      written.push(`space ${p.collection}`)
      return { data: {} }
    },
    deleteRecord: async () => ({ data: {} }),
  }
  const ag = { com: { atproto: { repo, space } } }
  const cl = { agent: ag, session: { did: ME }, capabilities: { spaces: true, spaceTypes: { personal: true, group: true, hostedGroup: false }, spacesEnv: true }, readSpace: async () => ({ records: [], writers: [] }) }
  // A device that has seen this account's spaces before: its cache paints them.
  globalThis.localStorage.setItem(`tracker-spaces-${ME}`, JSON.stringify({ v: 2, supported: true, personal: PERSONAL, listed: { personal: [PERSONAL], group: [], hostedGroup: [] } }))
  globalThis.localStorage.setItem(`tracker-spaces-support-${ME}`, JSON.stringify({ v: true }))
  // As useBoot does: the tracker store, then the spaces store, in one effect.
  B.initTrackers(ag, ME, 'me.test')
  B.spaces.initSpaces(cl, ME)
  await settle(80)
  T.loads = reads.filter((r) => r === `repo ${TRACKER_COLLECTIONS.number}`).length
  T.spaceReads = reads.filter((r) => r === `space ${PERSONAL} ${TRACKER_COLLECTIONS.number}`).length
  T.personalCollections = [...new Set(reads.filter((r) => r.startsWith(`space ${PERSONAL}`)).map((r) => r.split(' ').pop()))].length

  // The space lane: a space write the sign-in can't make is held; public
  // writes behind it still go.
  written.length = 0
  spacePut = async () => {
    throw xrpcError(403, 'ScopeMissingError', 'Missing required scope "space:to.atpota.tracker.personal"')
  }
  const priv = await B.createTracker('number', { name: 'Pulse', inputMethod: 'value' }, { space: PERSONAL })
  const pub = await B.createTracker('number', { name: 'Run', inputMethod: 'value' })
  await B.flush()
  await settle()
  T.heldWritten = [...written]
  T.held = B.sync.getSync().held
  T.pending = B.sync.getSync().pending
  T.kept = [...ops.values()].some((o) => o.space === PERSONAL && o.rkey === priv.rkey)
  T.heldWords = B.sync.heldWords(T.held)
  // Not sent again in a loop: the next pass leaves it alone.
  let tried = 0
  spacePut = async () => {
    tried++
    throw xrpcError(403, 'ScopeMissingError', 'Missing required scope')
  }
  await B.flush()
  T.retried = tried
  T.pubWritten = !!pub
  // A space host failing for now stops only the space lane.
  B.resetTrackers()
  ops.clear()
  written.length = 0
  B.initTrackers(ag, ME, 'me.test')
  await settle(60)
  written.length = 0
  spacePut = async () => {
    throw xrpcError(503, 'Unavailable')
  }
  await B.createTracker('number', { name: 'Pulse two', inputMethod: 'value' }, { space: PERSONAL })
  await B.createTracker('number', { name: 'Walk', inputMethod: 'value' })
  await B.flush()
  await settle()
  T.laneWritten = [...written]
  T.laneKept = [...ops.values()].filter((o) => o.space === PERSONAL).length
  // A host that doesn't serve spaces at all: held as well, never dropped.
  B.resetTrackers()
  ops.clear()
  B.initTrackers(ag, ME, 'me.test')
  await settle(60)
  written.length = 0
  spacePut = async () => {
    throw xrpcError(404, 'XRPCNotSupported')
  }
  await B.createTracker('number', { name: 'Pulse three', inputMethod: 'value' }, { space: PERSONAL })
  await B.flush()
  await settle()
  T.unsupportedKept = [...ops.values()].filter((o) => o.space === PERSONAL).length
  T.unsupportedHeld = B.sync.getSync().held
  // A group closed to you: a new tracker in it is refused, with one toast.
  const CLOSED = `at://did:plc:owner/space/${SPACE_TYPES.group}/3kclosed`
  B.spaces.noteSpaceRead(CLOSED, 'deleted')
  toasts.length = 0
  const before = ops.size
  T.closedTracker = await B.createTracker('number', { name: 'Nope', inputMethod: 'value' }, { space: CLOSED })
  T.closedQueued = ops.size - before
  T.closedToasts = toasts.map((t) => t.message)
  // Adding the app to a group: each no says what utils/spacesView.js#
  // addAppRefusedWords says (D9).
  let addRefusal = null
  cl.groupHost = async () => {
    if (addRefusal === 'error') throw xrpcError(502, 'host-unreachable')
    throw Object.assign(new Error('Group host refused'), { code: 'GroupRefused', refused: addRefusal, status: 200 })
  }
  T.addToasts = []
  for (const code of ['forbidden', 'deactivated', 'unknown-host', 'error', 'offline']) {
    toasts.length = 0
    addRefusal = code
    if (code === 'offline') B.sync.setSync({ online: false })
    await B.spaces.addAppToGroup('did:plc:grpz')
    if (code === 'offline') B.sync.setSync({ online: true })
    T.addToasts.push([code, toasts.map((t) => t.message).join(' | ')])
  }
  B.resetTrackers()
}

group('the tracker store and spaces', () => {
  if (T.skipped) {
    console.log('  (skipped: esbuild is not installed)')
    return
  }
  check('a cold start with spaces makes one load, not two (space-1)', () => {
    eq(T.loads, 1, 'the public reads once')
    eq(T.spaceReads, 1, 'the personal space’s bundle once')
    eq(T.personalCollections, 8, 'six substrates, entries and folders: no challenges in a personal space')
  })
  check('a space write the sign-in can’t make is held, not dropped; the public one goes', () => {
    eq(T.heldWritten, [`public ${TRACKER_COLLECTIONS.number}`])
    eq([T.held, T.pending, T.kept], [1, 0, true])
    eq(T.heldWords, '1 private change is waiting. Sign in again to save it.')
  })
  check('a held write isn’t sent again in a loop', () => eq(T.retried, 0))
  check('a space host failing for now stops only the space lane', () => {
    eq(T.laneWritten, [`public ${TRACKER_COLLECTIONS.number}`])
    eq(T.laneKept, 1)
  })
  check('a host that doesn’t serve spaces: the write is held, not dropped', () => eq([T.unsupportedKept, T.unsupportedHeld], [1, 1]))
  check('a new tracker in a group closed to you is refused, with one toast', () => {
    eq([T.closedTracker, T.closedQueued], [null, 0])
    eq(T.closedToasts, ['This group was deleted. That change wasn’t saved.'])
  })
  check('the held words, plural', () => eq(syncStore.heldWords(3), '3 private changes are waiting. Sign in again to save them.'))
  check('adding the app: every no in addAppRefusedWords’ words, none worded twice (D9)', () => {
    for (const [code, said] of T.addToasts) eq(said, V.addAppRefusedWords(code), code)
  })
})

group('copy (spec §7, the honesty rule)', () => {
  for (const v of Object.values(SPACE_COPY)) keep(v)
  check('no em dash, no PDS, never encrypted, no jargon', () => {
    // A reason code ('scope') is a value, not words: only sentences are read.
    for (const t of said.filter((x) => /\s/.test(x))) {
      ok(!/—/.test(t), `em dash in: ${t}`)
      ok(!/\bPDS\b/.test(t), `jargon in: ${t}`)
      ok(!/\b(credential|scope|repo)\b/i.test(t), `jargon in: ${t}`)
      ok(!/encrypt/i.test(t.replace(SPACE_COPY.notEncrypted, '')), `encryption claim in: ${t}`)
    }
  })
  check('"private" only as a private space (or a private group)', () => {
    for (const t of said) {
      // "privately" is how to send a link (SPACE_COPY.inviteSend), and a held
      // write is a "private change": neither says what a space is.
      const stripped = t.replace(/private (spaces?|groups?|changes?)|privately/gi, '')
      ok(!/private/i.test(stripped), `"private" outside a space in: ${t}`)
    }
  })
  check('the not-encrypted sentence is the constant, never reworded here', () => {
    ok(SPACE_COPY.notEncrypted.length > 20)
    for (const t of said) ok(!t.includes('not encryption'), `rewords the sentence: ${t}`)
  })
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
