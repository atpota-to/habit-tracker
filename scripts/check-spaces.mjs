#!/usr/bin/env node
/**
 * check-spaces — asserts utils/spacesView.js, the words and decisions behind
 * Settings → Private spaces, New group, a group page's standings and someone
 * else's tracker in a space (plan P6.10; docs/SPACES.md).
 *
 *   - which gate failed, in plain words, and what a re-check says (only
 *     what changed);
 *   - the Settings row's value ("Not available", "Just you", "2 groups");
 *   - the personal space and group rows;
 *   - a new group's draft: what stops Create, what the foot says, what
 *     createGroup is given, whether a failed create made it, and what a
 *     half-made group is missing;
 *   - making a group step by step (utils/spacesCreate.js#runGroupSteps)
 *     with writes that fail on cue, and the store's createGroupSteps and
 *     refreshSpaces against a fake agent;
 *   - what deleting a group takes with it;
 *   - a group board as Standings rows, your place, the line under it
 *     (the combined total, decision D-9), against the preview fixture's
 *     Crew 400 km league, a member's row opening their tracker in it, and
 *     one shared read for boards that mount together;
 *   - every reason a space tracker can't be shown has its own line (a
 *     lapsed sign-in's and a visitor's too), and a lapsed sign-in isn't
 *     called a refusal;
 *   - a member's tracker in a group marks Friends, and its cloned goal
 *     reads as a total ("400 km in all");
 *   - no copy here carries an em dash, "PDS", "encrypted" or the word
 *     "private" outside "A private space" / "private space(s)" and the
 *     group's own noun ("A private group", D12's "Private groups").
 *
 *   node scripts/check-spaces.mjs     → exits 0, prints a line per group
 */
import { spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'

if (process.env.CHECK_SPACES_CHILD !== '1') {
  const r = spawnSync(process.execPath, [fileURLToPath(import.meta.url), ...process.argv.slice(2)], {
    stdio: 'inherit',
    env: { ...process.env, CHECK_SPACES_CHILD: '1', TZ: 'Europe/London', LC_ALL: 'en_GB.UTF-8', LANG: 'en_GB.UTF-8' },
  })
  process.exit(r.status ?? 1)
}

const V = await import('../src/utils/spacesView.js')
const C = await import('../src/utils/spacesCreate.js')
const { SPACE_COPY } = await import('../src/constants/spaces.js')
const { buildSpaceFixture, PREVIEW_DID, ARTBOARD_NOW } = await import('./preview/fixture.mjs')
const { challengeProgressFor, rankParticipants } = await import('../src/utils/challenge.js')
const { deriveGoalStatus } = await import('../src/utils/goals.js')
const { substrateOf } = await import('../src/constants/kinds.js')
const { rankRows } = await import('../src/utils/groups.js')
const U = await import('../src/utils/units.js')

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

// Every user-facing string the module returns, for the copy checks at the end.
const said = []
const keep = (x) => {
  if (typeof x === 'string') said.push(x)
  else if (x && typeof x === 'object') Object.values(x).forEach(keep)
  return x
}

group('the two gates, in plain words', () => {
  check('checking while nothing is known', () => {
    eq(V.spaceGate({ status: 'idle' }).state, 'checking')
    eq(V.spaceGate({ status: 'checking' }).state, 'checking')
  })
  check('ready once both gates pass, even mid re-check', () => {
    eq(V.spaceGate({ status: 'ready', supported: true }).state, 'ready')
    eq(V.spaceGate({ status: 'checking', supported: true }).state, 'ready')
  })
  check('backend: this app’s server, and sign out and back in', () => {
    const g = keep(V.spaceGate({ status: 'unsupported', supported: false, reason: 'backend' }))
    eq(g.state, 'off')
    eq(g.reason, 'backend')
    ok(/this app’s server/i.test(g.line), g.line)
    ok(/sign out and back in/.test(g.after), g.after)
  })
  check('pds: the account’s server', () => {
    const g = keep(V.spaceGate({ status: 'unsupported', supported: false, reason: 'pds' }))
    eq(g.reason, 'pds')
    ok(/server that hosts your account/.test(g.line), g.line)
    eq(g.after, undefined, 'nothing to do but wait')
  })
  check('no answer: the check, not the server, and offline', () => {
    const on = keep(V.spaceGate({ status: 'unsupported', supported: false, reason: null }, { online: true }))
    const off = keep(V.spaceGate({ status: 'unsupported', supported: false, reason: null }, { online: false }))
    eq(on.reason, null)
    eq(on.line, 'The check didn’t get an answer. Check again in a moment.')
    ok(!/server didn’t answer/.test(on.line), 'no answer is not the server saying so')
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
    ok(!nothing.text.includes(offPds.title), 'never the title the card already shows')
    eq(keep(V.recheckWords(ready, { status: 'ready', supported: true }, { answered: true })).text, 'Checked. Nothing has changed.')
    const flipped = keep(V.recheckWords(offPds, { status: 'ready', supported: true }, { answered: true }))
    eq(flipped, { text: 'Checked. Private spaces work here now.', quiet: true }, 'the page changed: read out, not shown')
    eq(keep(V.recheckWords(ready, { status: 'unsupported', reason: 'pds' }, { answered: true })), { text: 'Checked. Your account’s server doesn’t offer them yet.', quiet: true })
  })
  check('a re-check with no answer never says it worked', () => {
    const ready = V.spaceGate({ status: 'ready', supported: true })
    // spaceStore keeps supported when a probe gets no answer.
    const r = keep(V.recheckWords(ready, { status: 'ready', supported: true }, { answered: false }))
    eq(r, { text: 'Couldn’t check just now. Try again in a moment.', quiet: false })
    const unknown = V.spaceGate({ status: 'unsupported', reason: null })
    eq(keep(V.recheckWords(unknown, { status: 'unsupported', reason: null }, { answered: false })).text, 'Still no answer. Try again in a moment.', 'the card already says it couldn’t check')
    eq(V.recheckWords({}, { status: 'checking' }).text, '')
  })
})

group('the Settings row', () => {
  check('nothing while unknown', () => eq(V.spacesRowValue({ status: 'checking' }), ''))
  check('Not available when a gate failed', () => {
    eq(keep(V.spacesRowValue({ status: 'unsupported', reason: 'pds' })), 'Not available')
    eq(V.spacesRowValue({ status: 'unsupported', reason: 'backend' }), 'Not available')
  })
  check('nothing when the check had no answer (not a no)', () => eq(V.spacesRowValue({ status: 'unsupported', reason: null }), ''))
  check('Just you with no groups', () => eq(keep(V.spacesRowValue({ status: 'ready', supported: true, groups: [] })), 'Just you'))
  check('1 group, 3 groups', () => {
    eq(V.spacesRowValue({ status: 'ready', supported: true, groups: [{}] }), '1 group')
    eq(V.spacesRowValue({ status: 'ready', supported: true, groups: [{}, {}, {}] }), '3 groups')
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
    eq(V.personalWords({ exists: true, count: 1 }), '1 tracker')
    eq(V.personalWords({ exists: true, count: 4 }), '4 trackers')
  })
  check('group rows', () => {
    eq(keep(V.groupRowWords({ mine: true, members: 3 })), 'Yours · 3 members')
    eq(keep(V.groupRowWords({ mine: false, members: 1 })), 'You’re a member · 1 member')
    eq(V.groupRowWords({ mine: true, members: null }), 'Yours', 'an unknown count is never a false 0')
  })
})

group('a new group', () => {
  check('a draft with anything in it asks before leaving', () => {
    eq(V.groupDraftHasContent({}), false)
    eq(V.groupDraftHasContent({ name: '  ' }), false)
    eq(V.groupDraftHasContent({ name: 'Crew' }), true)
    eq(V.groupDraftHasContent({ description: 'x' }), true)
    eq(V.groupDraftHasContent({ members: [{ did: 'did:a' }] }), true)
  })
  check('the name first, then the connection, then spaces at all', () => {
    eq(keep(V.newGroupProblem({ name: '' })), { field: 'name', message: 'Give the group a name.' })
    eq(keep(V.newGroupProblem({ name: 'Crew' }, { online: false })).field, null)
    ok(/offline/.test(V.newGroupProblem({ name: 'Crew' }, { online: false }).message))
    ok(/private spaces/.test(keep(V.newGroupProblem({ name: 'Crew' }, { supported: false })).message))
    eq(V.newGroupProblem({ name: 'Crew' }), null)
  })
  check('what createGroup is given: trimmed, clamped, each DID once, never yours', () => {
    const long = 'x'.repeat(150)
    const d = V.cleanGroupDraft({ name: `  ${long}  `, description: '  ', members: [{ did: 'did:a' }, 'did:b', { did: 'did:a' }, { did: 'did:me' }, { did: 'nope' }, null] }, 'did:me')
    eq(d.name.length, V.GROUP_NAME_MAX)
    eq('description' in d, false, 'an empty description is left out')
    eq(d.members, ['did:a', 'did:b'])
    eq(V.cleanGroupDraft({ name: 'Crew', description: ' For runs ' }).description, 'For runs')
  })
  check('the foot says only what no field shows', () => {
    eq(V.newGroupWhy({ name: '' }, { tried: true }), '', 'a missing name is the field’s own error')
    eq(V.newGroupWhy({ name: '' }, { tried: false }), '')
    eq(keep(V.newGroupWhy({ name: '' }, { online: false })), 'You’re offline. Making a group needs a connection.', 'offline before anything is typed')
    eq(V.newGroupWhy({ name: 'Crew' }, { online: false, tried: true }), 'You’re offline. Making a group needs a connection.')
    eq(keep(V.newGroupWhy({ name: 'Crew' }, { outcome: 'none' })), 'Nothing was made. Try again.')
    eq(V.newGroupWhy({ name: 'Crew' }, { tried: true }), '')
    ok(/private spaces/.test(V.newGroupWhy({ name: 'Crew' }, { supported: false })))
  })
  check('after a failed create: made, none, or can’t tell', () => {
    const before = ['g1']
    eq(V.afterFailedCreate(before, [{ uri: 'g1', mine: true }, { uri: 'g2', mine: true }]), { state: 'made', uri: 'g2' })
    eq(V.afterFailedCreate(before, [{ uri: 'g1', mine: true }]), { state: 'none' }, 'a fresh listing without it')
    eq(V.afterFailedCreate(before, [{ uri: 'g1', mine: true }], { listed: false }), { state: 'unsure' }, 'the listing failed: never “nothing was made”')
    eq(V.afterFailedCreate(before, [{ uri: 'g1', mine: true }, { uri: 'g3', mine: false }]), { state: 'none' }, 'someone else’s group is not it')
    eq(V.afterFailedCreate([], [{ uri: 'a', mine: true }, { uri: 'b', mine: true }]), { state: 'unsure' }, 'two new ones: can’t tell')
    eq(V.halfMadeGroup(before, [{ uri: 'g1', mine: true }, { uri: 'g2', mine: true }]), 'g2')
    eq(V.halfMadeGroup(before, [{ uri: 'g1', mine: true }]), null)
  })
  check('what a half-made group is missing, by where it stopped', () => {
    eq(
      keep(V.halfMadeWords({ failed: 'name', pending: [], owner: 'me', picked: 2 })),
      'Everyone you picked is in it, but its name didn’t save, so it shows as “A private group” for now.',
    )
    ok(!/not everyone/.test(V.halfMadeWords({ failed: 'name', pending: [], owner: 'me', picked: 0 })), 'nobody picked: never “not everyone”')
    eq(keep(V.halfMadeWords({ failed: 'members', pending: ['b'], owner: 'me', picked: 2 })), 'Adding people stopped part way, so 1 of the 2 people you picked isn’t in it yet, and it has no name yet.')
    eq(keep(V.halfMadeWords({ failed: 'members', pending: ['a'], owner: 'me', picked: 1 })), 'Adding people stopped part way, so the person you picked isn’t in it yet, and it has no name yet.')
    eq(keep(V.halfMadeWords({ failed: 'members', pending: ['a', 'b', 'c'], owner: 'me', picked: 3 })), 'Adding people stopped part way, so the 3 people you picked aren’t in it yet, and it has no name yet.')
    eq(keep(V.halfMadeWords({ failed: 'members', pending: ['me'], owner: 'me', picked: 0 })), 'Setting it up stopped part way, so it has no name yet.')
  })
})

// Making a group, step by step, with fakes that fail on cue: `fail` names
// the step ('space', a DID, 'name'). Run first: the checks below are sync.
const stepOps = (fail = null, log = []) => ({
  createSpace: async () => {
    log.push('space')
    if (fail === 'space') throw new Error('net')
    return 'at://me/space/g/1'
  },
  putMember: async (uri, d) => {
    log.push(d)
    if (fail === d) throw new Error('refused')
  },
  writeName: async () => {
    log.push('name')
    if (fail === 'name') throw new Error('net')
  },
})
const stepPlan = { owner: 'me', members: ['a', 'b', 'me', 'a'], name: 'Crew' }
const runSteps = (fail, resume = null, log = []) => C.runGroupSteps(stepPlan, resume, stepOps(fail, log))
const R = {}
R.done = await runSteps(null)
R.space = await runSteps('space')
R.member = await runSteps('b')
R.name = await runSteps('name')
R.resumeLog = []
R.resumed = await runSteps(null, R.member, R.resumeLog)
R.renameLog = []
R.renamed = await runSteps(null, R.name, R.renameLog)
R.again = await runSteps('b', R.member)

group('making a group, step by step', () => {
  check('everyone once, you first', () => eq(C.groupMembersToAdd('me', ['a', 'b', 'me', 'a', null]), ['me', 'a', 'b']))
  check('all done: no failure, named', () => eq([R.done.failed, R.done.uri, R.done.named, R.done.pending], [null, 'at://me/space/g/1', true, []]))
  check('the space step: no uri, everyone still to add', () => eq([R.space.failed, R.space.uri, R.space.pending], ['space', null, ['me', 'a', 'b']]))
  check('a person: the uri, who is left (from them on), no name', () =>
    eq([R.member.failed, R.member.uri, R.member.pending, R.member.named], ['members', 'at://me/space/g/1', ['b'], false]))
  check('the name: everyone in, not named', () => eq([R.name.failed, R.name.pending, R.name.named], ['name', [], false]))
  check('carrying on adds only who is left, then names it', () => {
    eq(R.resumeLog, ['b', 'name'], 'no second space, nobody twice')
    eq([R.resumed.failed, R.resumed.named], [null, true])
  })
  check('carrying on after the name only names it', () => eq(R.renameLog, ['name']))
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
    ok(linked[0].href.endsWith('/did:plc:preview7member7rowan/to.atpota.tracker.number/t1'), linked[0].href)
    eq(linked[1].href, undefined, 'yours is never linked')
  })
  check('bars are a fraction of the leader', () => {
    eq(board[0].fraction, 1)
    ok(board[2].fraction > 0.3 && board[2].fraction < 0.35, String(board[2].fraction))
  })
  check('your place, in ranks', () => {
    eq(V.groupPlace(ranked), { strong: '2nd', rest: 'of 3' })
    eq(V.groupPlace(ranked.filter((r) => r.you)), null, 'alone on it: no place')
  })
  check('the line: the combined total without a target, then what the figures are', () => {
    eq(keep(V.boardLine(ranked, v)), '103 km together. Totals in km, from each person’s tracker for this challenge.')
  })
  check('a streak board has no combined total', () => {
    const sv = { ...v, goal: { type: 'streak', cadence: { frequency: 'daily' } } }
    ok(!/together/.test(V.boardLine(ranked, sv)))
  })
})

// The fixture's Crew 400 km measured (D-24): the harness's `measured`
// variant where it has one, else the same records turned by hand (km at
// scale 1 → metres at scale 3, the template and every member's tracker).
function measuredSpaceFixture() {
  const sf = buildSpaceFixture(PREVIEW_DID, new Date(ARTBOARD_NOW), { variant: 'measured' })
  const repos = sf.repos[sf.groupUri]
  const chal = Object.values(repos).flatMap((cols) => cols['to.atpota.tracker.challenge'] || [])[0]
  if (chal?.value?.template?.dimension) return sf
  const KM = { unit: 'm', scale: 3, dimension: 'distance' }
  const toBase = (n) => n * 100000
  for (const cols of Object.values(repos)) {
    for (const c of cols['to.atpota.tracker.challenge'] || []) {
      c.value = { ...c.value, template: { ...c.value.template, ...KM }, goal: c.value.goal?.targetValue ? { ...c.value.goal, targetValue: toBase(c.value.goal.targetValue) } : c.value.goal }
    }
    for (const t of cols['to.atpota.tracker.number'] || []) {
      if (t.value.unit === 'km') t.value = { ...t.value, ...KM, goal: t.value.goal?.targetValue ? { ...t.value.goal, targetValue: toBase(t.value.goal.targetValue) } : t.value.goal }
    }
    for (const e of cols['to.atpota.tracker.entry'] || []) e.value = { ...e.value, value: toBase(e.value.value) }
  }
  return sf
}

group('a measured group board, in each reader’s units (D-25)', () => {
  const sf = measuredSpaceFixture()
  const repos = sf.repos[sf.groupUri]
  const all = (c) => Object.entries(repos).flatMap(([did, cols]) => (cols[c] || []).map((r) => ({ ...r, did, uri: `${sf.groupUri}/${did}/${c}/${r.rkey}` })))
  const v = all('to.atpota.tracker.challenge')[0].value
  const trackers = all('to.atpota.tracker.number')
  const entries = all('to.atpota.tracker.entry')
  const ranked = rankRows(
    all('to.atpota.tracker.challengeParticipant').map((p) => {
      const t = trackers.find((x) => x.uri === p.value.tracker)
      const status = challengeProgressFor(v, { ...t, substrate: 'number' }, entries.filter((e) => e.value.tracker === t.uri), { substrateOf, deriveGoalStatus })
      return { id: p.did, did: p.did, name: p.value.displayName || null, current: status?.current ?? null, you: p.did === PREVIEW_DID }
    }),
    v,
  )
  const read = (system) => {
    U.setUnitsViewer({ system, did: PREVIEW_DID })
    try {
      return { rows: V.groupBoardRows(ranked, v).map((r) => [r.rank, r.name, r.value]), line: V.boardLine(ranked, v) }
    } finally {
      U.setUnitsViewer({ system: null, did: null })
    }
  }
  check('the template measures, the figures are metres', () => eq([v.template.dimension, ranked[0].current], ['distance', 48600]))
  check('on metric: the same ranks, km at their places', () => {
    const m = read('metric')
    eq(m.rows, [
      [1, 'Rowan', '48.60'],
      [2, 'You', '37.90'],
      [3, 'Imani', '16.30'],
    ])
    eq(keep(m.line), '103 km together. Totals in km, from each person’s tracker for this challenge.')
  })
  check('on imperial: miles, the ranks unchanged', () => {
    const i = read('imperial')
    eq(i.rows, [
      [1, 'Rowan', '30.20'],
      [2, 'You', '23.55'],
      [3, 'Imani', '10.13'],
    ])
    eq(keep(i.line), '64 mi together. Totals in mi, from each person’s tracker for this challenge.')
  })
})

group('someone else’s tracker in a space', () => {
  const reasons = ['unsupported', 'personal', 'offline', 'refused', 'signin', 'signedout', 'missing', 'partial', 'error']
  check('one line per reason, each different', () => {
    const lines = reasons.map((r) => keep(V.remoteSpaceWhy(r)))
    eq(new Set(lines).size, reasons.length)
  })
  check('an unknown reason still says something', () => ok(V.remoteSpaceWhy('?').length > 10))
  check('a lapsed sign-in is not a refusal', () => {
    eq(V.spaceReadReason({ status: 401, code: 'FRONTEND_SESSION_INVALID' }), 'signin')
    eq(V.spaceReadReason({ status: 401, code: 'OAUTH_SESSION_MISSING' }), 'signin')
    eq(V.spaceReadReason({ message: 'Not authenticated' }), 'signin')
    ok(/Sign in again/.test(keep(V.remoteSpaceWhy('signin'))))
  })
  check('a refusal is a 403, or a 401 from the space’s credential', () => {
    eq(V.spaceReadReason({ status: 403, code: 'Forbidden' }), 'refused')
    eq(V.spaceReadReason({ status: 401, code: 'InvalidToken' }), 'refused')
    eq(V.spaceReadReason({ status: 500, message: 'Could not access the member’s host' }), 'error', 'no bare “access” match')
    eq(V.spaceReadReason({ status: 502 }), 'error')
    eq(V.spaceReadReason(null), 'error')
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
  check('several: a count, the names (the first three), their entries', () => {
    const w = keep(V.deleteGroupWords({ trackers: [{ name: 'A', entries: 1 }, { name: 'B', entries: 0 }, { name: 'C', entries: 2 }, { name: 'D', entries: 0 }] }))
    ok(w.description.startsWith('Your 4 trackers in it (A, B, C and 1 more) go too, with their 3 entries.'), w.description)
    eq(w.button, 'Delete it and 4 trackers')
    ok(!/with (its|their)/.test(V.deleteGroupWords({ trackers: [{ name: 'A', entries: 0 }] }).description), 'no entries: not “with its 0 entries”')
  })
  check('copies already synced can’t be recalled, always', () => {
    for (const n of [0, 1, 2]) ok(/can’t be recalled/.test(V.deleteGroupWords({ trackers: Array.from({ length: n }, (_, i) => ({ name: `T${i}` })) }).description))
  })
})

// ---- the store, the shared field read, the goal words and the tab ---------

// spaceStore against a fake agent: refreshSpaces says whether it listed, and
// createGroupSteps puts a made-but-not-finished group in the list without
// naming it, then names it on the carry-on.
const store = await import('../src/state/spaceStore.js')
const ME = 'did:plc:me'
const fake = { spaces: [], members: [], records: [], failMember: null, failList: false }
const xrpcError = (status, message) => Object.assign(new Error(message), { status })
const agent = {
  com: {
    atproto: {
      space: {
        listSpaces: async () => {
          if (fake.failList) throw xrpcError(502, 'Bad gateway')
          return { data: { spaces: fake.spaces.map((uri) => ({ uri })) } }
        },
        putRecord: async (p) => {
          fake.records.push(p)
          return { data: {} }
        },
      },
      simplespace: {
        createSpace: async (p) => {
          const uri = `at://${ME}/space/${p.type}/${p.skey}`
          fake.spaces.push(uri)
          return { data: { uri } }
        },
        putMember: async (p) => {
          if (p.did === fake.failMember) throw xrpcError(400, 'No such account')
          fake.members.push(p.did)
          return { data: {} }
        },
      },
    },
  },
}
const client = { agent, capabilities: { spaces: true }, readSpace: async () => ({ records: [], members: [], partial: false }) }
await store.initSpaces(client, ME)
const S = {}
S.ready = store.getSpaceState().supported
fake.failMember = 'did:plc:b'
S.half = await store.createGroupSteps({ name: 'Crew', members: ['did:plc:a', 'did:plc:b'] })
S.halfListed = store.getSpaceState().groups.some((g) => g.uri === S.half.uri)
S.halfLabel = store.getSpaceState().labelsBySpace[S.half.uri]
fake.failMember = null
S.done = await store.createGroupSteps({ name: 'Crew', members: ['did:plc:a', 'did:plc:b'] }, S.half)
S.doneLabel = store.getSpaceState().labelsBySpace[S.half.uri]
S.listed = await store.refreshSpaces()
fake.failList = true
S.notListed = await store.refreshSpaces()
fake.failList = false
S.named = await store.nameGroup(S.half.uri, { name: '  Crew two ' })
S.renamedLabel = store.getSpaceState().labelsBySpace[S.half.uri]

// The shared field read: boards that mount together make one request.
const { loadSpaceFieldShared } = await import('../src/hooks/useSpaceField.js')
let reads = 0
const counting = { readSpace: async () => (reads++, { records: [], members: [], partial: false }) }
const sp1 = 'at://did:plc:me/space/to.atpota.tracker.group/x1'
const shared = [loadSpaceFieldShared(counting, sp1, 'number'), loadSpaceFieldShared(counting, sp1, 'number'), loadSpaceFieldShared(counting, sp1, 'time')]
await Promise.all(shared)
const readsTogether = reads
await new Promise((r) => setTimeout(r, 450))
await loadSpaceFieldShared(counting, sp1, 'number')
const readsLater = reads

const { goalRowWords } = await import('../src/utils/trackerPage.js')
const { tabForPath } = await import('../src/app/nav.js')

group('the store’s group steps and listing', () => {
  check('the fake agent passes both gates', () => eq(S.ready, true))
  check('a stop at a person: the group is in the list, not named, no toast needed', () => {
    eq([S.half.failed, S.half.pending], ['members', ['did:plc:b']])
    eq(S.halfListed, true, 'it can be opened')
    eq(S.halfLabel, undefined, 'no name it never got')
  })
  check('carrying on adds who was left and names it', () => {
    eq([S.done.failed, S.done.uri], [null, S.half.uri])
    eq(fake.members.filter((d) => d === 'did:plc:a').length, 1, 'nobody added twice')
    eq(S.doneLabel, 'Crew')
    eq(fake.spaces.length, 1, 'one space, not two')
  })
  check('refreshSpaces says whether it listed', () => {
    eq(S.listed, { answered: true, listed: true })
    eq(S.notListed, { answered: true, listed: false }, 'a failed listing is never “it isn’t there”')
  })
  check('nameGroup writes the trimmed name and caches it', () => eq([S.named, S.renamedLabel], [true, 'Crew two']))
})

group('one read for boards that mount together', () => {
  check('the same space and substrate share a read; another substrate has its own', () => eq(readsTogether, 2))
  check('a later ask reads afresh (never a stale field)', () => eq(readsLater, 3))
})

group('a member’s tracker in a group', () => {
  const crew = { uri: 'at://did:plc:rowan/space/to.atpota.tracker.group/x1/did:plc:rowan/to.atpota.tracker.number/t1', substrate: 'number', value: { name: 'Crew km', inputMethod: 'value', unit: 'km', scale: 1, goal: { type: 'reach', aggregation: 'sum', targetValue: 4000 } } }
  check('a cloned challenge goal (a sum, no cadence) reads as a total, not a day', () => eq(goalRowWords(crew), '400 km in all'))
  check('a sum per week still reads a week; one with a cadence keeps it', () => {
    eq(goalRowWords({ ...crew, value: { ...crew.value, goal: { type: 'reach', aggregation: 'sum', targetValue: 200, period: 'week', scope: 'current' } } }), '20 km a week')
    eq(goalRowWords({ ...crew, value: { ...crew.value, goal: { type: 'reach', aggregation: 'sum', targetValue: 80, cadence: { frequency: 'daily' } } } }), '8 km a day')
  })
  const NS = 'to.atpota.tracker'
  const path = (did) => `/space/did:plc:rowan/${NS}.group/x1/${did}/${NS}.number/t1`
  check('someone else’s marks Friends, yours Trackers', () => {
    eq(tabForPath(path('did:plc:rowan'), { did: ME }), 'friends')
    eq(tabForPath(path(ME), { did: ME }), 'trackers')
    eq(tabForPath(`/space/${ME}/${NS}.personal/self/${ME}/${NS}.number/r2`, ME), 'trackers')
  })
})

group('copy (spec §7, the honesty rule)', () => {
  check('no em dash, no PDS, never encrypted', () => {
    for (const t of said) {
      ok(!/—/.test(t), `em dash in: ${t}`)
      ok(!/\bPDS\b/.test(t), `jargon in: ${t}`)
      ok(!/encrypt/i.test(t), `encryption claim in: ${t}`)
    }
  })
  check('"private" only as a private space (or a private group)', () => {
    for (const t of said) {
      const stripped = t.replace(/private (spaces?|groups?)/gi, '')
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
