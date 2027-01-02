#!/usr/bin/env node
/**
 * check-spaces — asserts utils/spacesView.js, the words and decisions behind
 * Settings → Private spaces, New group, a group page's standings and someone
 * else's tracker in a space (plan P6.10; docs/SPACES.md).
 *
 *   - which gate failed, in plain words, and what a re-check says (only
 *     what changed);
 *   - the Settings row's value ("Not available", "Just you", "2 groups");
 *   - the personal space and group rows, and Just you's forms: their
 *     private columns and a workout's private routes (D-28, P8.6);
 *   - a new group's draft: what stops Create, what the foot says, what
 *     createGroupSteps is given, whether a failed create made it, and what a
 *     half-made group is missing;
 *   - making a group step by step (utils/spacesCreate.js#runGroupSteps)
 *     with writes that fail on cue, and the store's createGroupSteps and
 *     refreshSpaces against a fake agent; and press by press
 *     (utils/groupMaking.js): one that stopped is gone on with, never made
 *     twice, and whoever is picked meanwhile is added or still to add;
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
 *   - the private parts of form rows (D-26, P8.3): the bundle reads them
 *     from the personal space only, and the store joins, splits and
 *     refuses them; a part whose entry is gone is kept and ignored after
 *     a whole load (never joined, never deleted: there is no sweep), and
 *     deleteRow deletes only a part it holds (an Undo puts it back), never
 *     one blind; the drain sends every part after the public write it
 *     follows (its entry and its tracker; an area's part after its folder)
 *     whatever its op's age, none while that write keeps failing; a refused
 *     entry or folder write takes the part op versions that rode with
 *     refused writes (back to the oldest unsent write it coalesced, never
 *     one riding with a write that landed, even in flight, merging those
 *     whose answer never came), leaves them for the next pass while a
 *     newer write is queued, and
 *     decides them before it is itself dropped (a sign-out part-way leaves
 *     it to be refused again); write by write, the value is kept, and so
 *     it is when the refused write may have landed (an op this page didn't
 *     queue, after a relaunch or a sign-out mid-request, or one whose
 *     request got no answer, refused when sent again: a row, a flip, an
 *     import, an area) and when a pass starts while an edit is being
 *     written (the drain's snapshot waits for the outbox lock);
 *   - the private part of an area (D-27, P8.4: app.ethogram.folderPart):
 *     the bundle reads `folderParts` from the personal space only (never
 *     through `folders`), and the store holds them (snapshot, a failed read,
 *     spaces off), joins them (areaMembersOf, areasContaining), splits every
 *     write of an area's members between the folder and its part
 *     (createFolder, setAreaMembers, toggleFolderMember, updateFolder,
 *     deleteTracker, createArea, seedArea), deletes and restores it with its
 *     area (and, where the part can't be written, never queues it), moves a
 *     legacy folder's private tracker to the part or refuses the edit, takes
 *     a deleted or left challenge out of your areas, keeps a plain area's
 *     raw writes as they were, sweeps the parts of gone folders after a
 *     whole load, refuses a
 *     part anywhere but the personal space and a public folder naming a
 *     space, and refuses everything with no account;
 *   - an imported workout's route (D-28, P8.6: trackerStore#importWorkouts):
 *     a Public route trimmed in the entry, a private one only in the row's
 *     part (fields: [] when it holds nothing else) queued and sent after
 *     its entry, no route anywhere where the part can't be written, nothing
 *     while the space check hasn't settled, a re-import upserting the same
 *     rkey (a hand note and the old backfill flag kept, a stale part
 *     deleted), an rkey another tracker holds skipped, a note-only edit,
 *     a delete and its Undo, a delete or an import leaving a part it
 *     doesn't hold while the parts are unread (never blind; deleteTracker's
 *     blind deletes, never for Public routes), the route backstop at enqueue (priorRoute
 *     keeps an old public route where it was), and never the full track,
 *     a post or a haptic;
 *   - no copy here carries an em dash, "PDS", "encrypted" or the word
 *     "private" outside "A private space" / "private space(s)", the
 *     circle's own noun ("A circle", "Circles": D-84), a form's
 *     private columns and an area's private trackers.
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
const WKs = await import('../src/utils/workout.js')
const C = await import('../src/utils/spacesCreate.js')
const { SPACE_COPY } = await import('../src/constants/spaces.js')
const { buildFixture, buildSpaceFixture, PREVIEW_DID, ARTBOARD_NOW } = await import('./preview/fixture.mjs')
const { challengeProgressFor, rankParticipants } = await import('../src/utils/challenge.js')
const { deriveGoalStatus } = await import('../src/utils/goals.js')
const { substrateOf } = await import('../src/constants/kinds.js')
const { boardRows, rankRows } = await import('../src/utils/groups.js')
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
  check('1 circle, 3 circles, an Atmosphere Group’s space never one (D-84)', () => {
    eq(V.spacesRowValue({ status: 'ready', supported: true, groups: [{}] }), '1 circle')
    eq(V.spacesRowValue({ status: 'ready', supported: true, groups: [{}, {}, {}] }), '3 circles')
    eq(V.spacesRowValue({ status: 'ready', supported: true, groups: [{ uri: 'a' }, { uri: 'b' }] }, { kindOf: (u) => (u === 'a' ? 'group' : 'circle') }), '1 circle')
  })
})

group('your space and your groups', () => {
  const sp = 'at:space/did:plc:x/app.ethogram.personal/self'
  const spaceOf = (t) => t.space || null
  const ts = [{ uri: 'a', space: sp }, { uri: 'b', space: null }, { uri: 'c', space: sp, value: { archivedAt: 'x' } }, { uri: 'd', space: 'other' }]
  check('trackers in a space, archived ones too', () => eq(V.trackersInSpace(ts, sp, spaceOf).map((t) => t.uri), ['a', 'c']))
  check('none for no space', () => eq(V.trackersInSpace(ts, null, spaceOf), []))
  check('personal words', () => {
    eq(keep(V.personalWords({ exists: false })), 'Not made yet')
    eq(keep(V.personalWords({ exists: true, count: 0 })), 'Nothing in it yet')
    eq(V.personalWords({ exists: true, count: 1 }), '1 tracker')
    eq(V.personalWords({ exists: true, count: 4 }), '4 trackers')
    eq(V.personalWords({ exists: true, count: 1, checkins: 1, boards: 2 }), '1 tracker, 1 check-in and 2 boards')
    eq([V.personalWords({ exists: true, settings: true }), V.personalWords({ exists: true, boards: 1, settings: true })], ['Your settings', '1 board'])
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
    eq(keep(V.newGroupProblem({ name: '' })), { field: 'name', message: 'Give the circle a name.' })
    eq(keep(V.newGroupProblem({ name: 'Crew' }, { online: false })).field, null)
    ok(/offline/.test(V.newGroupProblem({ name: 'Crew' }, { online: false }).message))
    ok(/private spaces/.test(keep(V.newGroupProblem({ name: 'Crew' }, { supported: false })).message))
    eq(V.newGroupProblem({ name: 'Crew' }), null)
  })
  check('what createGroupSteps is given: trimmed, clamped, each DID once, never yours', () => {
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
    eq(keep(V.newGroupWhy({ name: '' }, { online: false })), 'You’re offline. Making a circle needs a connection.', 'offline before anything is typed')
    eq(V.newGroupWhy({ name: 'Crew' }, { online: false, tried: true }), 'You’re offline. Making a circle needs a connection.')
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
      'Everyone you picked is in it, but its name didn’t save, so it shows as “A circle” for now.',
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
    return 'at:space/did:plc:me/g/1'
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
  check('all done: no failure, named', () => eq([R.done.failed, R.done.uri, R.done.named, R.done.pending], [null, 'at:space/did:plc:me/g/1', true, []]))
  check('the space step: no uri, everyone still to add', () => eq([R.space.failed, R.space.uri, R.space.pending], ['space', null, ['me', 'a', 'b']]))
  check('a person: the uri, who is left (from them on), no name', () =>
    eq([R.member.failed, R.member.uri, R.member.pending, R.member.named], ['members', 'at:space/did:plc:me/g/1', ['b'], false]))
  check('the name: everyone in, not named', () => eq([R.name.failed, R.name.pending, R.name.named], ['name', [], false]))
  check('carrying on adds only who is left, then names it', () => {
    eq(R.resumeLog, ['b', 'name'], 'no second space, nobody twice')
    eq([R.resumed.failed, R.resumed.named], [null, true])
  })
  check('carrying on after the name only names it', () => eq(R.renameLog, ['name']))
  check('a second stop keeps the same group and who is left', () => eq([R.again.failed, R.again.uri, R.again.pending], ['members', 'at:space/did:plc:me/g/1', ['b']]))
})

group('a group board (the fixture’s Crew 400 km)', () => {
  const sf = buildSpaceFixture(PREVIEW_DID, new Date(ARTBOARD_NOW))
  const repos = sf.repos[sf.groupUri]
  const all = (c) => Object.entries(repos).flatMap(([did, cols]) => (cols[c] || []).map((r) => ({ ...r, did, uri: `${sf.groupUri}/${did}/${c}/${r.rkey}` })))
  const challenge = all('app.ethogram.challenge')[0]
  const v = challenge.value
  const trackers = all('app.ethogram.number')
  const entries = all('app.ethogram.entry')
  const rows = all('app.ethogram.challengeParticipant').map((p) => {
    const t = trackers.find((x) => x.uri === p.value.tracker)
    const es = entries.filter((e) => e.value.tracker === t.uri)
    const status = challengeProgressFor(v, { ...t, substrate: 'number' }, es, { substrateOf, deriveGoalStatus })
    return { did: p.did, displayName: p.value.displayName || null, status }
  })
  const ranked = rankRows(
    rankParticipants(rows).map((r) => ({ id: r.did, did: r.did, name: r.displayName, current: r.status?.current ?? null, progress: r.status?.progress ?? null, you: r.did === PREVIEW_DID })),
    v,
  )
  const board = boardRows(ranked, v, { hrefFor: (did) => `/profile/${did}` })
  const linked = boardRows(
    ranked.map((r) => ({ ...r, trackerUri: r.you ? null : `${sf.groupUri}/${r.did}/app.ethogram.number/t1` })),
    v,
    { hrefFor: (did, r) => (r.trackerUri ? `/space/${r.trackerUri.slice('at:space/'.length)}` : `/profile/${did}`) },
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
    ok(linked[0].href.endsWith('/did:plc:preview7member7rowan/app.ethogram.number/t1'), linked[0].href)
    eq(linked[1].href, undefined, 'yours is never linked')
  })
  check('bars are a fraction of the leader', () => {
    eq(board[0].fraction, 1)
    ok(board[2].fraction > 0.3 && board[2].fraction < 0.35, String(board[2].fraction))
  })
  check('who went in is named, never one who was refused', () => {
    eq(V.addedWords(['Sam Lee'], 'Crew km'), 'Sam Lee is in Crew km now.')
    eq(V.addedWords(['Sam Lee', 'Ana Ruiz'], 'Crew km'), '2 people are in Crew km now.')
    eq([V.addedWords([], 'Crew km'), V.addedWords([''], '')], ['', 'A member is in the circle now.'])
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
  const chal = Object.values(repos).flatMap((cols) => cols['app.ethogram.challenge'] || [])[0]
  if (chal?.value?.template?.dimension) return sf
  const KM = { unit: 'm', scale: 3, dimension: 'distance' }
  const toBase = (n) => n * 100000
  for (const cols of Object.values(repos)) {
    for (const c of cols['app.ethogram.challenge'] || []) {
      c.value = { ...c.value, template: { ...c.value.template, ...KM }, goal: c.value.goal?.targetValue ? { ...c.value.goal, targetValue: toBase(c.value.goal.targetValue) } : c.value.goal }
    }
    for (const t of cols['app.ethogram.number'] || []) {
      if (t.value.unit === 'km') t.value = { ...t.value, ...KM, goal: t.value.goal?.targetValue ? { ...t.value.goal, targetValue: toBase(t.value.goal.targetValue) } : t.value.goal }
    }
    for (const e of cols['app.ethogram.entry'] || []) e.value = { ...e.value, value: toBase(e.value.value) }
  }
  return sf
}

group('a measured group board, in each reader’s units (D-25)', () => {
  const sf = measuredSpaceFixture()
  const repos = sf.repos[sf.groupUri]
  const all = (c) => Object.entries(repos).flatMap(([did, cols]) => (cols[c] || []).map((r) => ({ ...r, did, uri: `${sf.groupUri}/${did}/${c}/${r.rkey}` })))
  const v = all('app.ethogram.challenge')[0].value
  const trackers = all('app.ethogram.number')
  const entries = all('app.ethogram.entry')
  const ranked = rankRows(
    all('app.ethogram.challengeParticipant').map((p) => {
      const t = trackers.find((x) => x.uri === p.value.tracker)
      const status = challengeProgressFor(v, { ...t, substrate: 'number' }, entries.filter((e) => e.value.tracker === t.uri), { substrateOf, deriveGoalStatus })
      return { id: p.did, did: p.did, name: p.value.displayName || null, current: status?.current ?? null, you: p.did === PREVIEW_DID }
    }),
    v,
  )
  const read = (system) => {
    U.setUnitsViewer({ system, did: PREVIEW_DID })
    try {
      return { rows: boardRows(ranked, v).map((r) => [r.rank, r.name, r.value]), line: V.boardLine(ranked, v) }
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
const fake = { spaces: [], members: [], policies: [], records: [], failMember: null, failList: false }
const xrpcError = (status, message) => Object.assign(new Error(message), { status })
const agent = {
  com: {
    atproto: {
      space: {
        // As the reference host: a listing needs a type (and, for the personal
        // space, its authority), or the sign-in's grants don't cover it.
        listSpaces: async ({ limit, spaceType, spaceDid } = {}) => {
          if (fake.failList === true || (fake.failList === 'pages' && limit !== 1)) throw xrpcError(502, 'Bad gateway')
          if (!spaceType || (spaceType.endsWith('.personal') && spaceDid !== ME)) throw xrpcError(403, 'Missing required scope')
          return { data: { spaces: fake.spaces.filter((uri) => uri.split('/')[2] === spaceType).map((space) => ({ space })) } }
        },
        putRecord: async (p) => {
          if (fake.failName) throw xrpcError(502, 'Bad gateway')
          fake.records.push(p)
          return { data: {} }
        },
        createSpace: async (p) => {
          if (!p.policy?.$type) throw xrpcError(400, 'policy is required')
          fake.beforeCreate?.()
          const space = `at:space/${ME}/${p.spaceType}/${p.skey}`
          fake.spaces.push(space)
          fake.policies.push(p.policy)
          fake.onCreate?.()
          return { data: { space } }
        },
      },
      memberspace: {
        putMembers: async (p) => {
          await fake.onMember?.()
          if (p.members.some((m) => m.did === fake.failMember)) throw xrpcError(400, 'No such account')
          for (const m of p.members) fake.members.push(m.did)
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

// Delete account's words and its plan, from this same store.
const AD = await import('../src/utils/accountDeletion.js')
const DW = {}
{
  const words = () => AD.spacesForWords(store.getSpaceState(), { did: ME })
  const theirs = 'at:space/did:plc:else/app.ethogram.group/g9'
  const plan = async (known) => AD.spacesPlan({ ...(await store.refreshSpaces({ force: true })), reason: store.getSpaceState().reason, known })
  fake.spaces.push(theirs)
  DW.listed = [await plan(true), words()]
  fake.failList = true
  DW.unread = [await plan(true), await plan(false)]
  fake.failList = 'pages' // it says it has spaces, and doesn't list them
  DW.unread.push(await plan(false))
  fake.failList = false
  fake.spaces.pop()
  DW.left = [await plan(true), words().theirs]
}

// Making a group press by press (utils/groupMaking.js), over the same store
// and host: New group's and Start something together's one way to make one.
const { groupMaker, unfinished } = await import('../src/utils/groupMaking.js')
const G = {}
{
  const person = (did) => ({ did, handle: did.slice(8), displayName: '' })
  const [a, b, c, d] = ['a', 'b', 'c', 'd'].map((x) => person(`did:plc:${x}`))
  const start = () => {
    Object.assign(fake, { spaces: [], members: [], records: [], failMember: null, failList: false, onMember: null, onCreate: null })
    const form = { name: 'Crew', members: [a, b] }
    const maker = groupMaker({ owner: () => ME, draft: () => form, groups: () => store.getSpaceState().groups, steps: store.createGroupSteps, relist: store.refreshSpaces })
    return { form, maker }
  }
  const listed = () => store.getSpaceState().groups.filter((g) => fake.spaces.includes(g.uri)).map((g) => g.uri)
  const words = (maker, online = true) => V.stoppedGroup(maker.read(), { owner: ME, online })

  // A person the host won't add, and the button pressed twice.
  let { form, maker } = start()
  fake.failMember = 'did:plc:b'
  G.first = await maker.press()
  G.line = words(maker)
  G.held = unfinished(maker.read())
  G.second = await maker.press()
  G.retried = words(maker)
  G.offline = words(maker, false).status
  fake.failMember = null
  G.third = await maker.press()
  G.oneGroup = [fake.spaces.length, listed().length, G.third === fake.spaces[0], store.getSpaceState().labelsBySpace[G.third]]
  G.once = [...fake.members].sort()
  G.after = unfinished(maker.read())

  // Someone left out of the draft after it stopped is not waited for; someone new is added.
  ;({ form, maker } = start())
  fake.failMember = 'did:plc:b'
  await maker.press()
  form.members = [a, c]
  G.swapped = [!!(await maker.press()), [...fake.members], maker.late().length]

  // Picked while it was being made.
  ;({ form, maker } = start())
  fake.onMember = () => (form.members = [a, b, c])
  G.late = [!!(await maker.press()), [...fake.members], maker.late().map((p) => p.did)]
  ;({ form, maker } = start())
  fake.failMember = 'did:plc:b'
  fake.onMember = () => (form.members = [a, b, c])
  await maker.press()
  G.lateHalf = [unfinished(maker.read()).pending, words(maker).line]
  fake.failMember = null
  G.lateDone = [!!(await maker.press()), fake.members.slice(2), maker.late()]
  // Everyone was in it and only the name stopped, but for someone picked since.
  ;({ form, maker } = start())
  fake.failName = true
  fake.onMember = () => (form.members = [a, b, d])
  await maker.press()
  fake.failName = false
  G.nameStop = [unfinished(maker.read()).failed, unfinished(maker.read()).pending]

  // The answer to making the space was lost on the way back.
  ;({ form, maker } = start())
  fake.onCreate = () => {
    throw xrpcError(502, 'Bad gateway')
  }
  await maker.press()
  fake.onCreate = null
  G.lost = [unfinished(maker.read())?.uri === fake.spaces[0], unfinished(maker.read())?.pending]
  G.lostDone = [!!(await maker.press()), fake.spaces.length]
  // Lost, and the listing failed too: it looks again before it makes another.
  ;({ form, maker } = start())
  fake.onCreate = () => {
    fake.failList = true
    throw xrpcError(502, 'Bad gateway')
  }
  await maker.press()
  fake.onCreate = null
  G.unsure = [maker.read().outcome, words(maker).action, (await maker.press(), words(maker).status)]
  fake.failList = false
  await maker.press()
  G.unsureFound = [unfinished(maker.read())?.uri === fake.spaces[0], fake.spaces.length]
  // Nothing was made.
  ;({ form, maker } = start())
  fake.beforeCreate = () => {
    throw xrpcError(400, 'No')
  }
  await maker.press()
  fake.beforeCreate = null
  G.none = [maker.read().outcome, words(maker), V.newGroupWhy({ name: 'Crew' }, { outcome: maker.read().outcome })]
  maker.edited()
  G.edited = maker.read().outcome
  // The spaces read again while it is made: one row.
  ;({ form, maker } = start())
  fake.onMember = async () => {
    fake.onMember = null
    await store.refreshSpaces()
  }
  await maker.press()
  G.rows = listed().length
}

// The shared field read: boards that mount together make one request.
const { loadSpaceFieldShared } = await import('../src/hooks/useSpaceField.js')
let reads = 0
const counting = { readSpace: async () => (reads++, { records: [], members: [], partial: false }) }
const sp1 = 'at:space/did:plc:me/app.ethogram.group/x1'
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
  check('a friends group is a memberspace that publishes its policy and members to readers', () => {
    const p = fake.policies[0] || {}
    eq([p.$type, p.publicRead, p.publishPolicy, p.publishMembers], ['com.atproto.memberspace.policy', false, true, true])
  })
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

group('making a group, press by press', () => {
  const [A, B, C, D] = ['did:plc:a', 'did:plc:b', 'did:plc:c', 'did:plc:d']
  check('someone the host won’t add: the group is kept, and what is missing is said', () => {
    eq([G.first, G.held.pending], [null, [B]])
    eq(G.line, { title: 'The circle is made, but not finished', line: 'Adding people stopped part way, so 1 of the 2 people you picked isn’t in it yet, and it has no name yet.', status: '', action: 'Finish it', busyLabel: 'Finishing' })
  })
  check('the next press goes on with that one: one group on the host, one in the list, nobody added twice', () => {
    eq(G.second, null)
    eq(G.retried.status, 'It still didn’t finish. Try again in a moment.')
    eq(G.offline, 'You’re offline. Finishing it needs a connection.')
    eq(G.oneGroup, [1, 1, true, 'Crew'])
    eq(G.once, [A, B, ME].sort())
    eq(G.after, null)
  })
  check('someone taken out of the draft isn’t waited for, someone put in is added', () => eq(G.swapped, [true, [ME, A, C], 0]))
  check('someone picked while it is made is still to add, never left out unsaid', () => {
    eq(G.late, [true, [ME, A, B], [C]])
    eq(G.lateHalf, [[B, C], 'Adding people stopped part way, so 2 of the 3 people you picked aren’t in it yet, and it has no name yet.'])
    eq(G.lateDone, [true, [B, C], []])
    eq(G.nameStop, ['members', [D]])
  })
  check('an answer lost on the way back: the spaces are listed before another is made', () => {
    eq(G.lost, [true, [ME, A, B]])
    eq(G.lostDone, [true, 1])
    eq(G.unsure, ['unsure', 'Check again', 'Still couldn’t tell. Try again in a moment.'])
    eq(G.unsureFound, [true, 1])
  })
  check('nothing was made: said until the draft changes', () => {
    eq(G.none, ['none', null, 'Nothing was made. Try again.'])
    eq(G.edited, null)
  })
  check('the spaces read again while it is made: it is listed once', () => eq(G.rows, 1))
})

group('one read for boards that mount together', () => {
  check('the same space and substrate share a read; another substrate has its own', () => eq(readsTogether, 2))
  check('a later ask reads afresh (never a stale field)', () => eq(readsLater, 3))
})

group('a member’s tracker in a group', () => {
  const crew = { uri: 'at:space/did:plc:rowan/app.ethogram.group/x1/did:plc:rowan/app.ethogram.number/t1', substrate: 'number', value: { name: 'Crew km', inputMethod: 'value', unit: 'km', scale: 1, goal: { type: 'reach', aggregation: 'sum', targetValue: 4000 } } }
  check('a cloned challenge goal (a sum, no cadence) reads as a total, not a day', () => eq(goalRowWords(crew), '400 km in all'))
  check('a sum per week still reads a week; one with a cadence keeps it', () => {
    eq(goalRowWords({ ...crew, value: { ...crew.value, goal: { type: 'reach', aggregation: 'sum', targetValue: 200, period: 'week', scope: 'current' } } }), '20 km a week')
    eq(goalRowWords({ ...crew, value: { ...crew.value, goal: { type: 'reach', aggregation: 'sum', targetValue: 80, cadence: { frequency: 'daily' } } } }), '8 km a day')
  })
  const NS = 'app.ethogram'
  const path = (did) => `/space/did:plc:rowan/${NS}.group/x1/${did}/${NS}.number/t1`
  check('someone else’s marks Friends, yours Trackers', () => {
    eq(tabForPath(path('did:plc:rowan'), { did: ME }), 'friends')
    eq(tabForPath(path(ME), { did: ME }), 'trackers')
    eq(tabForPath(`/space/${ME}/${NS}.personal/self/${ME}/${NS}.number/r2`, ME), 'trackers')
  })
})

// ---- private fields (D-26, P8.3): the personal space keeps form rows' parts --

const fs = await import('node:fs')
const path = await import('node:path')
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const { SPACE_COLLECTIONS, SPACE_TYPES } = await import('../src/constants/spaces.js')
const { TRACKER_COLLECTIONS: TC } = await import('../src/services/trackerService.js')
const spaceSvc = await import('../src/services/spaceService.js')
const PERS = `at:space/${ME}/${SPACE_TYPES.personal}/self`
const GRP = `at:space/${ME}/${SPACE_TYPES.group}/g1`
const RIDE = `at://${ME}/${TC.dataset}/ride`
const T0 = '2026-10-01T08:00:00.000Z'
const partRec = (rkey, fields, tracker = RIDE) => ({ $type: TC.entryPart, entry: `at://${ME}/${TC.entry}/${rkey}`, tracker, fields, createdAt: T0 })

group('the space declarations, item for item', () => {
  for (const type of [SPACE_TYPES.personal, SPACE_TYPES.group]) {
    const lex = JSON.parse(fs.readFileSync(path.join(ROOT, 'lexicons', `${type}.json`), 'utf8'))
    check(`${type}: SPACE_COLLECTIONS is its declaration's collections`, () => eq(SPACE_COLLECTIONS[type], lex.defs.main.collections))
  }
  check('the personal space keeps parts; a group space never does', () => {
    ok(SPACE_COLLECTIONS[SPACE_TYPES.personal].includes(TC.entryPart), 'personal')
    ok(!SPACE_COLLECTIONS[SPACE_TYPES.group].includes(TC.entryPart), 'group')
  })
  check('the personal space keeps an area’s part (folderPart, after entryPart); a group space never does', () => {
    const pers = SPACE_COLLECTIONS[SPACE_TYPES.personal]
    ok(pers.includes(TC.folderPart), 'personal')
    eq(pers.indexOf(TC.folderPart), pers.indexOf(TC.entryPart) + 1, 'right after entryPart')
    ok(!SPACE_COLLECTIONS[SPACE_TYPES.group].includes(TC.folderPart), 'group')
    const lex = (type) => JSON.parse(fs.readFileSync(path.join(ROOT, 'lexicons', `${type}.json`), 'utf8')).defs.main.collections
    ok(lex(SPACE_TYPES.personal).includes(TC.folderPart) && !lex(SPACE_TYPES.group).includes(TC.folderPart), 'the declarations themselves')
  })
})

// What a host lists of a space: one collection, or with none named everything
// there, each row saying its own. `recs` is that space's { collection: [[rkey,
// value]] }; a collection `refuse` throws for fails the listing of them all.
function listed(recs, collection, refuse = () => {}) {
  const names = collection ? [collection] : Object.keys(recs || {})
  for (const c of collection ? names : new Set([...names, ...Object.values(TC)])) refuse(c, !collection)
  return { data: { records: names.flatMap((c) => (recs?.[c] || []).map(([rkey, value]) => ({ rkey, cid: `c-${rkey}`, collection: c, value }))) } }
}

// loadSpaceBundle against a fake agent that logs what it is asked: a row's
// part (r1) and an area's part (body) in whichever space is asked.
const BODY_FOLDER = `at://${ME}/${TC.folder}/body`
const RESTING_IN = (space) => `${space}/${ME}/${TC.number}/resting`
const folderPartRec = (rkey, members) => ({ $type: TC.folderPart, folder: `at://${ME}/${TC.folder}/${rkey}`, members, createdAt: T0, updatedAt: T0 })
function bundleAgent({ failParts = false, failFolderParts = false, whole = true } = {}) {
  const asked = []
  const failing = new Set([failParts && TC.entryPart, failFolderParts && TC.folderPart])
  const rows = (space) => [
    { rkey: 'body', cid: 'cb', collection: TC.folderPart, value: folderPartRec('body', [`at://${ME}/${TC.number}/run`, RESTING_IN(space)]) },
    { rkey: 'r1', cid: 'c1', collection: TC.entryPart, value: partRec('r1', [{ key: 'hr', value: 150 }]) },
  ]
  const agent = {
    com: {
      atproto: {
        space: {
          listRecords: async ({ space, collection }) => {
            asked.push(collection || 'everything')
            if (!collection && !whole) throw xrpcError(400, 'collection is required')
            if (collection ? failing.has(collection) : failParts || failFolderParts) throw xrpcError(502, 'Bad gateway')
            return { data: { records: rows(space).filter((r) => !collection || r.collection === collection) } }
          },
        },
      },
    },
  }
  return { agent, asked }
}
const Bn = {}
{
  const p = bundleAgent()
  Bn.personal = await spaceSvc.loadSpaceBundle(p.agent, ME, PERS)
  Bn.personalAsked = p.asked
  const g = bundleAgent()
  Bn.group = await spaceSvc.loadSpaceBundle(g.agent, ME, GRP)
  Bn.groupAsked = g.asked
  const f = bundleAgent({ failParts: true })
  Bn.failed = await spaceSvc.loadSpaceBundle(f.agent, ME, PERS)
  const ff = bundleAgent({ failFolderParts: true })
  Bn.folderFailed = await spaceSvc.loadSpaceBundle(ff.agent, ME, PERS)
  // A host that wants a collection named: what is asked, and that it isn't
  // asked for everything again until the account signs out.
  spaceSvc.resetSupportCache(ME)
  const one = bundleAgent({ whole: false })
  Bn.named = await spaceSvc.loadSpaceBundle(one.agent, ME, PERS)
  Bn.namedGroup = await spaceSvc.loadSpaceBundle(one.agent, ME, GRP)
  Bn.namedAsked = one.asked.splice(0)
  await spaceSvc.loadSpaceBundle(one.agent, ME, PERS)
  Bn.namedAgain = one.asked.splice(0)
  spaceSvc.resetSupportCache(ME)
  await spaceSvc.loadSpaceBundle(one.agent, ME, PERS)
  Bn.namedAfter = one.asked
  spaceSvc.resetSupportCache(ME)
}

group('a space is read whole, in one listing', () => {
  check('the personal space, and a group’s: nothing asked for by name', () => eq([Bn.personalAsked, Bn.groupAsked], [['everything'], ['everything']]))
  check('a host that won’t: a collection at a time, the same rows', () => {
    eq(Bn.named, Bn.personal)
    eq(Bn.namedGroup, Bn.group)
    eq([Bn.namedAsked.filter((c) => c === 'everything').length, Bn.namedAsked.length], [2, 2 + 18 + 10], 'asked for everything once a space, then for eighteen and ten')
  })
  check('…until the account signs out', () => eq([Bn.namedAgain.includes('everything'), Bn.namedAgain.length, Bn.namedAfter[0]], [false, 18, 'everything']))
})

group('a space bundle reads the parts from the personal space only', () => {
  check('the personal space: one read of the parts, as rows', () => {
    eq(Bn.namedAgain.filter((c) => c === TC.entryPart).length, 1)
    eq(Bn.personal.parts.map((p) => [p.uri, p.rkey, p.space, p.value.fields]), [[`${PERS}/${ME}/${TC.entryPart}/r1`, 'r1', PERS, [{ key: 'hr', value: 150 }]]])
    eq(Bn.personal.failed, [])
  })
  check('never through the entries: a part’s tracker is public', () => eq(Object.keys(Bn.personal.entriesByTracker), []))
  check('a group space: no request, no parts, not even one its host lists', () => {
    eq(Bn.namedAsked.filter((c) => c === TC.entryPart).length, 1, 'the personal space’s')
    eq(Bn.group.parts, [])
  })
  check('a failed read is named, never read as none', () => {
    eq(Bn.failed.failed, [TC.entryPart])
    eq(Bn.failed.parts, [])
  })
})

group('a space bundle reads an area’s parts from the personal space only (D-27)', () => {
  check('the personal space: one read of folderParts, as rows', () => {
    eq(Bn.namedAgain.filter((c) => c === TC.folderPart).length, 1)
    eq(
      Bn.personal.folderParts.map((p) => [p.uri, p.cid, p.rkey, p.space, p.value.folder, p.value.members]),
      [[`${PERS}/${ME}/${TC.folderPart}/body`, 'cb', 'body', PERS, BODY_FOLDER, [`at://${ME}/${TC.number}/run`, RESTING_IN(PERS)]]],
    )
    eq(Object.keys(Bn.personal.folderParts[0]), ['uri', 'cid', 'rkey', 'space', 'value'])
  })
  check('never through `folders` (a row there would be a folder in the space, a descriptor)', () => {
    eq(Bn.personal.folders, [])
    eq(Bn.namedAgain.filter((c) => c === TC.folder).length, 1, 'the folders read is its own')
  })
  check('`parts` stays the rows’ parts', () => eq(Bn.personal.parts.map((p) => p.rkey), ['r1']))
  check('a group space: no folderPart request, none, nothing failed', () => {
    eq(Bn.namedAsked.filter((c) => c === TC.folderPart).length, 1, 'the personal space’s')
    eq([Bn.group.folderParts, Bn.group.failed], [[], []])
  })
  check('a failed read is named in `failed`, never read as none', () => {
    eq(Bn.folderFailed.failed, [TC.folderPart])
    eq(Bn.folderFailed.folderParts, [])
    eq(Bn.folderFailed.parts.map((p) => p.rkey), ['r1'], 'the rows’ parts still read')
  })
})

group('Just you counts the forms whose private columns it keeps', () => {
  check('only private columns: never “Nothing in it yet”', () => {
    eq(keep(V.personalWords({ exists: true, count: 0, forms: 1 })), 'Private columns of 1 form')
    eq(keep(V.personalWords({ exists: true, count: 0, forms: 3 })), 'Private columns of 3 forms')
  })
  check('trackers and private columns', () => {
    eq(keep(V.personalWords({ exists: true, count: 2, forms: 1 })), '2 trackers and private columns of 1 form')
    eq(V.personalWords({ exists: true, count: 1, forms: 0 }), '1 tracker')
  })
  check('not made yet is still not made yet', () => eq(V.personalWords({ exists: false, forms: 2 }), 'Not made yet'))
  check('counted by column, as Just you lists them under their forms', () => {
    eq(keep(V.personalWords({ exists: true, count: 0, columns: 1 })), '1 column')
    eq(keep(V.personalWords({ exists: true, count: 2, columns: 3 })), '2 trackers and 3 columns')
    eq(V.personalWords({ exists: true, count: 1, columns: 0 }), '1 tracker')
    eq(V.personalWords({ exists: true, count: 0, columns: 0, forms: 2 }), 'Nothing in it yet', 'columns wins over forms')
    eq(V.personalWords({ exists: false, columns: 2 }), 'Not made yet')
  })
  check('names in a list', () => {
    eq(V.namesWords(['A']), 'A')
    eq(V.namesWords(['A', 'B']), 'A and B')
    eq(V.namesWords(['A', 'B', 'C']), 'A, B and C')
    eq(keep(V.namesWords(['A', 'B', 'C', 'D', 'E'])), 'A, B, C and 2 more')
    eq(V.namesWords([]), '')
  })
  check('the forms whose private columns it keeps (formsWithPrivateColumns)', () => {
    const sp = 'at:space/did:x/app.ethogram.personal/self'
    const form = (uri, name, fields, space = null) => ({ uri, substrate: 'dataset', space, value: { name, inputMethod: 'form', visibility: 'public', fields } })
    const ts = [
      form('z', 'Zen', [{ key: 'calm', label: 'Calm', type: 'number', visibility: 'private' }]),
      form('s', 'Space form', [{ key: 'hr', label: 'Heart rate', type: 'number', visibility: 'private' }], sp),
      form('p', 'Plain', [{ key: 'km', label: 'Distance', type: 'number' }]),
      form('u', 'Unlisted', [{ key: 'kcal', label: 'Calories', type: 'number', visibility: 'unlisted' }]),
      form('a', 'Arm', [{ key: 'w', label: 'Weight', type: 'number', visibility: 'private' }, { key: 'pw', label: '', type: 'number', visibility: 'private' }]),
    ]
    const got = V.formsWithPrivateColumns(ts, (t) => t.space || null)
    eq(got.map((f) => [f.uri, f.name, f.columns, f.subtitle]), [
      ['a', 'Arm', ['Weight', 'pw'], 'Weight and pw'],
      ['z', 'Zen', ['Calm'], 'Calm'],
    ])
    ok(got[0].tracker === ts[4], 'each row carries its tracker')
    const fx = buildFixture(PREVIEW_DID, new Date(ARTBOARD_NOW), { variant: 'private-fields' })
    const trackers = Object.entries(fx.records).filter(([c]) => c === TC.dataset).flatMap(([, rows]) => rows.map((r) => ({ uri: r.uri, substrate: 'dataset', value: r.value })))
    eq(V.formsWithPrivateColumns(trackers, () => null).map((f) => ({ name: f.name, columns: f.columns, subtitle: f.subtitle })), [{ name: 'Ride', columns: ['Heart rate'], subtitle: 'Heart rate' }], 'the fixture’s Ride')
    ok(got.every((f) => f.routes === false), 'a form keeping no routes says so')
  })
  check('a workout’s private routes: listed, even with no private column (D-28, P8.6)', () => {
    const { workoutColumns } = WKs
    const sp = 'at:space/did:x/app.ethogram.personal/self'
    const workout = (uri, name, routes, fields = workoutColumns('ride'), space = null) => ({ uri, substrate: 'dataset', space, value: { name, inputMethod: 'form', entryMode: 'workout', sport: 'ride', visibility: 'public', fields, ...(routes ? { routes: { visibility: routes } } : {}) } })
    const hrPrivate = workoutColumns('ride').map((f) => (f.key === 'hr' ? { ...f, visibility: 'private' } : f))
    const hr = hrPrivate.find((f) => f.key === 'hr').label
    const ts = [
      workout('c', 'Cycling', 'private'),
      workout('b', 'Both', 'private', hrPrivate),
      workout('p', 'Public routes', 'public'),
      workout('o', 'Routes off', null),
      workout('s', 'In a space', 'private', workoutColumns('ride'), sp),
      { uri: 'f', substrate: 'dataset', value: { name: 'Plain form', inputMethod: 'form', visibility: 'public', routes: { visibility: 'private' }, fields: [{ key: 'km', label: 'Distance', type: 'number' }] } },
    ]
    const got = V.formsWithPrivateColumns(ts, (t) => t.space || null)
    eq(got.map((f) => [f.uri, f.columns, f.routes, f.subtitle]), [
      ['b', [hr], true, keep(`${hr} and routes`)],
      ['c', [], true, keep('Routes')],
    ], 'routes only: "Routes"; with a column: both named; public, off, in a space or not a workout: not listed')
    const many = workout('m', 'Many', 'private', workoutColumns('ride').map((f) => ({ ...f, visibility: 'private' })))
    const m = V.formsWithPrivateColumns([many], () => null)[0]
    ok(m.routes && /routes$/.test(m.subtitle) && m.subtitle.includes('more'), `many columns: the routes still named (${m.subtitle})`)
  })
  check('Just you with routes is never “Nothing in it yet”', () => {
    eq(keep(V.personalWords({ exists: true, count: 0, columns: 0, routes: 1 })), 'Routes of 1 workout')
    eq(keep(V.personalWords({ exists: true, count: 1, columns: 0, routes: 1 })), '1 tracker and routes of 1 workout')
    eq(keep(V.personalWords({ exists: true, count: 0, columns: 2, routes: 1 })), '2 columns and routes of 1 workout')
    eq(keep(V.personalWords({ exists: true, count: 1, columns: 2, routes: 3 })), '1 tracker, 2 columns and routes of 3 workouts')
    eq(V.personalWords({ exists: true, count: 0, columns: 0, routes: 0 }), 'Nothing in it yet')
    eq(V.personalWords({ exists: false, routes: 1 }), 'Not made yet')
  })
})

// The store end to end, bundled (it reads import.meta.env) as check-shell
// does: the outbox in memory, toasts recorded, spaceStore stubbed from
// `globalThis.__checkSpaces`, against a fake PDS whose public repo holds Ride
// (Distance public, Heart rate private, Calories off your profile) and Lift
// (no private column), and whose personal space holds Resting (a tracker in
// the space) and Ride's parts: r1's, and r9's, an orphan.
const OUTBOX_STUB = `
const ops = (globalThis.__checkOps = new Map())
export const opKey = (did, collection, rkey, space = null) => (space ? did + '::' + space + '::' + collection + '::' + rkey : did + '::' + collection + '::' + rkey)
export async function addOp(op) { if (globalThis.__onAddOps) await globalThis.__onAddOps([op]); ops.set(op.key, op) }
export async function addOps(list) { if (globalThis.__onAddOps) await globalThis.__onAddOps(list); for (const op of list) ops.set(op.key, op) }
export const isStored = () => true
export const letGo = () => {}
export const store = async () => true
export async function deleteOpIf(key, op) { if (globalThis.__onDeleteOpIf) await globalThis.__onDeleteOpIf(key); if (ops.get(key)?.id === op.id) ops.delete(key) }
export async function getOps(did) { if (globalThis.__onGetOps) await globalThis.__onGetOps(did); return [...ops.values()].filter((o) => o.did === did).sort((a, b) => a.ts - b.ts) }
export async function getOp(key) { if (globalThis.__onGetOp) await globalThis.__onGetOp(key); return ops.get(key) }
export async function countOps(did) { return (await getOps(did)).length }
`
const TOAST_STUB = `
const T = (globalThis.__checkToasts = [])
let n = 0
export function pushToast(message, type = 'info') { const id = ++n; T.push({ id, message, type }); return id }
export function dismissToast(id) { const i = T.findIndex((t) => t.id === id); if (i >= 0) T.splice(i, 1) }
export function toastShowing(id) { return T.some((t) => t.id === id) }
export const useToasts = () => T
`
const SPACES_STUB = `
const st = () => globalThis.__checkSpaces || { status: 'idle', supported: false, reason: null, personal: null, groups: [] }
export function getSpaceState() { return st() }
export function allSpaceUris() { const s = st(); return [s.personal, ...(s.groups || []).map((g) => g.uri)].filter(Boolean) }
export function subscribeSpaces() { return () => {} }
export const personalKeeps = () => !!getSpaceState().keeps
export const ensurePersonalSpace = async () => (globalThis.__makeSpace ? globalThis.__makeSpace() : null)
`
let esbuild = null
try {
  esbuild = await import('esbuild')
} catch {
  esbuild = null
}
// The store itself, as it is, with two exports added for the checks: its
// enqueuePut, so the backstops can be asked directly (no writer of its own
// passes them a part bound anywhere but the personal space), and a way to
// set the rows as a stale copy might leave them (a part held only in the
// parts list, not joined into its row).
const STORE_PATH = path.join(ROOT, 'src/state/trackerStore.js')
// CHECK_SPACES_STORE names another copy of the store to bundle in its place
// (a mutation test: each new case must fail against a store with its fix taken out).
const STORE_WITH_ENQUEUE = `${fs.readFileSync(process.env.CHECK_SPACES_STORE || STORE_PATH, 'utf8')}\nexport { enqueuePut as __checkEnqueuePut }\nexport function __checkSetRows(entriesByTracker) { set({ entriesByTracker }) }\n`
async function bundleStore() {
  const custom = { 'src/state/outbox.js': OUTBOX_STUB, 'src/state/toastStore.js': TOAST_STUB, 'src/state/spaceStore.js': SPACES_STUB, 'src/state/trackerStore.js': STORE_WITH_ENQUEUE }
  const customAbs = Object.fromEntries(Object.entries(custom).map(([k, v]) => [path.join(ROOT, k), v]))
  const out = await esbuild.build({
    stdin: { contents: "export * from './trackerStore.js'", loader: 'js', resolveDir: path.join(ROOT, 'src/state'), sourcefile: 'check-spaces-store.js' },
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
          build.onLoad({ filter: /.*/, namespace: 'custom' }, (a) => ({ contents: customAbs[a.path], loader: 'js', resolveDir: path.dirname(a.path) }))
        },
      },
    ],
  })
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}

// ---- areas (D-27, P8.4): an area's private part ------------------------------
//
// A third world, whose fake PDS applies what it is sent: Run, Walk and Swim
// public; Body (Run, Walk) and Home (Swim) public folders; the personal space
// holds Resting and Pulse and Body's part (Run, Resting, Walk, Pulse), and,
// for the sweep, Old's part (its folder gone); a group space holds Crew km
// and its descriptor folder.
const { deriveLeveling } = await import('../src/utils/leveling.js')
const { exportDocument } = await import('../src/utils/exportData.js')
const AR = await import('../src/utils/areas.js')
const RO = await import('../src/utils/route.js')
const WK = await import('../src/utils/workout.js')
const FPv = await import('../src/utils/fieldPrivacy.js')

const P = {} // what the store cases saw, asserted below
const Q = {} // what the second world's cases saw (runPartCases), asserted below
const A = {} // what the areas world saw (runAreaCases), asserted below
const RT = {} // what the routes world saw (runRouteCases), asserted below
const SW = {} // what the sweep world saw (runSweepCases), asserted below
let storeSkipped = null
if (!esbuild) storeSkipped = 'esbuild is not installed'
else {
  let st = null
  try {
    st = await bundleStore()
  } catch (e) {
    storeSkipped = `the bundle threw: ${e?.message || e}`
  }
  if (st) await runStoreCases(st)
  if (st) await runPartCases(st)
  if (st) await runAreaCases(st)
  if (st) await runRouteCases(st)
  if (st) await runSweepCases(st)
}

// The parts whose entry is gone while their tracker stays (kept, never
// joined, never deleted: there is no sweep), a row deleted where its part
// isn't held, and the drain's order (trackerStore#drainOrder) and its
// refusals (partsRiding), against a fake PDS that applies what it is sent:
// Ride (Heart rate private) with r1 and r2 and their parts, and Cycling (a
// workout whose routes are private, no private column) with c1 and its
// route-only part. `hideEntries` leaves entries out of a listing while
// getRecord still finds them (another device's put landing between the two
// reads); `failGet` makes every entry read a 502; `fail` maps a public
// collection to the status its puts and deletes fail with.
async function runSweepCases(store) {
  const CYC = `at://${ME}/${TC.dataset}/cyc`
  const READY = { status: 'ready', supported: true, reason: null, personal: PERS, groups: [] }
  const track = Array.from({ length: 30 }, (_, i) => ({ lat: 51.5 + i * 0.001, lon: -0.12 + i * 0.0007, time: `2026-10-05T07:${String(i).padStart(2, '0')}:00.000Z` }))
  const route = RO.storedRoute(track, 'private')
  const rideRec = { $type: TC.dataset, name: 'Ride', inputMethod: 'form', visibility: 'public', fields: [{ key: 'km', label: 'Distance', type: 'number' }, { key: 'hr', label: 'Heart rate', type: 'number', visibility: 'private' }], createdAt: T0, updatedAt: T0 }
  const cycRec = { $type: TC.dataset, name: 'Cycling', inputMethod: 'form', entryMode: 'workout', sport: 'ride', visibility: 'public', routes: { visibility: 'private' }, fields: WK.workoutColumns('ride'), createdAt: T0, updatedAt: T0 }
  const ent = (tracker, fields, d) => ({ $type: TC.entry, tracker, trackerKind: 'dataset', date: d, fields, visibility: 'public', createdAt: `${d}T08:00:00.000Z` })
  let pub
  let spaces
  const fresh = () => {
    pub = {
      [TC.dataset]: [['ride', rideRec], ['cyc', cycRec]],
      [TC.entry]: [
        ['r1', ent(RIDE, [{ key: 'km', value: 10 }], '2026-10-01')],
        ['r2', ent(RIDE, [{ key: 'km', value: 12 }], '2026-10-02')],
        ['c1', ent(CYC, [{ key: 'distance', value: 10000000 }], '2026-10-05')],
      ],
    }
    spaces = {
      [PERS]: {
        [TC.entryPart]: [
          ['r1', partRec('r1', [{ key: 'hr', value: 150 }])],
          ['r2', partRec('r2', [{ key: 'hr', value: 160 }])],
          ['c1', { ...partRec('c1', [], CYC), route }],
        ],
      },
    }
  }
  const pds = { failParts: false, failFolderParts: false, failGet: false, failSpace: 0, onPut: null, afterPut: null, onSpacePut: null, hideEntries: [], asked: [], writes: [], tried: [], fail: {} }
  const notFound = async () => {
    throw Object.assign(new Error('RecordNotFound'), { status: 400, code: 'RecordNotFound' })
  }
  const upsert = (list, rkey, value) => {
    const i = list.findIndex(([k]) => k === rkey)
    if (i >= 0) list[i] = [rkey, value]
    else list.push([rkey, value])
  }
  // A public write the fake PDS turns down (`pds.fail[collection]`: 502 is
  // retried, 400 refused for good), noted in `tried`, never in `writes`.
  // `failSpace` fails every space write the same way (a 502: retried), and
  // `onPut` runs while a public put is in flight (before its answer),
  // `afterPut` once the host has applied it (it may throw: an answer lost),
  // `onSpacePut` while a space put is in flight. A failure the store retries
  // takes the connection with it: an edit's own flush comes 200 ms after it,
  // and on a slow machine it would send the op again before the case looks.
  const failRetried = (status = 502) => {
    net.onLine = false
    throw xrpcError(status, 'Bad gateway')
  }
  const refuse = (kind, a) => {
    const status = pds.fail[a.collection]
    if (!status) return
    pds.tried.push([kind, a.collection, a.rkey, status])
    if (status >= 500) failRetried(status)
    throw xrpcError(status, 'InvalidRecord')
  }
  const refuseSpace = (kind, a) => {
    if (!pds.failSpace) return
    pds.tried.push([`space.${kind}`, a.collection, a.rkey, pds.failSpace])
    failRetried(pds.failSpace)
  }
  const agent = {
    com: {
      atproto: {
        repo: {
          listRecords: async ({ collection }) => ({ data: { records: (pub[collection] || []).filter(([k]) => !(collection === TC.entry && pds.hideEntries.includes(k))).map(([rkey, value]) => ({ uri: `at://${ME}/${collection}/${rkey}`, cid: `c-${rkey}`, value })) } }),
          getRecord: async ({ collection, rkey }) => {
            if (collection === TC.entry) pds.asked.push(rkey)
            if (pds.failGet && collection === TC.entry) throw xrpcError(502, 'Bad gateway')
            const hit = (pub[collection] || []).find(([k]) => k === rkey)
            return hit ? { data: { uri: `at://${ME}/${collection}/${rkey}`, cid: `c-${rkey}`, value: hit[1] } } : notFound()
          },
          describeRepo: async () => ({ data: { collections: [] } }),
          putRecord: async (a) => {
            if (pds.onPut) await pds.onPut(a)
            refuse('put', a)
            pds.writes.push(['put', null, a.collection, a.rkey])
            upsert((pub[a.collection] ||= []), a.rkey, a.record)
            if (pds.afterPut) await pds.afterPut(a)
            return { data: {} }
          },
          createRecord: async (a) => (pds.writes.push(['put', null, a.collection, a.rkey]), { data: {} }),
          deleteRecord: async (a) => (refuse('delete', a), pds.writes.push(['delete', null, a.collection, a.rkey]), (pub[a.collection] = (pub[a.collection] || []).filter(([k]) => k !== a.rkey)), { data: {} }),
        },
        space: {
          listRecords: async ({ space, collection }) => {
            return listed(spaces[space], collection, (c) => {
              if (pds.failParts && c === TC.entryPart) throw xrpcError(502, 'Bad gateway')
              if (pds.failFolderParts && c === TC.folderPart) throw xrpcError(502, 'Bad gateway')
            })
          },
          putRecord: async (a) => {
            if (pds.onSpacePut) await pds.onSpacePut(a)
            refuseSpace('put', a)
            pds.writes.push(['put', a.space, a.collection, a.rkey])
            spaces[a.space] ||= {}
            upsert((spaces[a.space][a.collection] ||= []), a.rkey, a.record)
            return { data: {} }
          },
          deleteRecord: async (a) => {
            refuseSpace('delete', a)
            pds.writes.push(['delete', a.space, a.collection, a.rkey])
            if (spaces[a.space]?.[a.collection]) spaces[a.space][a.collection] = spaces[a.space][a.collection].filter(([k]) => k !== a.rkey)
            return { data: {} }
          },
          getRecord: notFound,
        },
      },
    },
  }
  const saved = {}
  for (const k of ['navigator', 'localStorage']) saved[k] = Object.getOwnPropertyDescriptor(globalThis, k)
  const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
  const net = { onLine: true }
  put('navigator', net)
  const mem = new Map()
  put('localStorage', { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) })
  const ops = globalThis.__checkOps
  const tick = () => new Promise((r) => setTimeout(r, 20))
  const settle = async () => {
    for (let i = 0; i < 4; i++) await tick()
  }
  const until = async (fn, ms = 3000) => {
    const t0 = Date.now()
    while (!fn()) {
      if (Date.now() - t0 > ms) return false
      await tick()
    }
    return true
  }
  const S = () => store.getTrackerState()
  const rowOf = (t, rkey) => (S().entriesByTracker[t] || []).find((e) => e.rkey === rkey) || null
  const trackerOf = (uri) => S().trackers.find((t) => t.uri === uri)
  const onHost = (rkey) => (spaces[PERS][TC.entryPart] || []).some(([k]) => k === rkey)
  const held = (rkey) => S().entryParts.some((p) => p.rkey === rkey)
  const partWrites = () => pds.writes.filter((w) => w[2] === TC.entryPart)
  const signIn = async (sp = READY) => {
    globalThis.__checkSpaces = sp
    net.onLine = true
    store.resetTrackers()
    store.initTrackers(agent, ME, 'me.test')
    const ok = await until(() => S().settledAt)
    await settle()
    return ok
  }
  const drain = async () => {
    net.onLine = true
    await store.flush()
    await settle()
  }
  // A whole load in this session (the parts read), then its sweep.
  const reload = async () => {
    net.onLine = true
    await store.load()
    await settle()
    await drain()
  }
  const begin = () => {
    fresh()
    mem.clear()
    ops.clear()
    pds.failParts = false
    pds.failFolderParts = false
    pds.failGet = false
    pds.hideEntries = []
    pds.asked = []
    pds.writes.length = 0
    pds.tried.length = 0
    pds.fail = {}
    pds.failSpace = 0
    pds.onPut = null
    pds.afterPut = null
    pds.onSpacePut = null
    globalThis.__onGetOp = null
    globalThis.__onGetOps = null
    globalThis.__onDeleteOpIf = null
    globalThis.__onAddOps = null
  }
  // What a call queued, offline: [type, collection, rkey, space].
  const queuedBy = async (call) => {
    net.onLine = false
    ops.clear()
    await call()
    return [...ops.values()].map((o) => [o.type, o.collection, o.rkey, o.space || null])
  }
  const hrOf = (row) => row?.value?.fields?.find((f) => f.key === 'hr')?.value ?? null
  const hostPart = (rkey) => (spaces[PERS][TC.entryPart] || []).find(([k]) => k === rkey)?.[1] || null
  const hostEntry = (rkey) => (pub[TC.entry] || []).find(([k]) => k === rkey)?.[1] || null
  // A write sent to the fake PDS for one rkey, in order: [kind, collection].
  const sentFor = (rkey) => pds.writes.filter((w) => w[3] === rkey).map((w) => [w[0], w[2]])
  // An op as the outbox holds it, for the drain's order (whatever queued it).
  let opN = 0
  const rawOp = (type, collection, rkey, ts, { space = null, record } = {}) => {
    const key = space ? `${ME}::${space}::${collection}::${rkey}` : `${ME}::${collection}::${rkey}`
    return { key, id: `raw-${++opN}`, did: ME, type, collection, rkey, ...(type === 'put' ? { record } : {}), space, ts }
  }
  const queueRaw = (...list) => {
    net.onLine = false
    for (const op of list) ops.set(op.key, op)
  }

  try {
    // ---- r2's entry left out of the listing (another device's put, not listed yet): the part stays, unasked
    begin()
    pds.hideEntries = ['r2']
    await signIn()
    await drain()
    SW.race = { asked: [...pds.asked], writes: partWrites(), onHost: onHost('r2'), held: held('r2'), joined: rowOf(RIDE, 'r2')?.part != null }

    // ---- entries gone on the host (deleted elsewhere), their parts left: kept, never joined, never deleted
    begin()
    pub[TC.entry] = pub[TC.entry].filter(([k]) => k !== 'r2' && k !== 'c1')
    await signIn()
    await drain()
    SW.gone = { asked: [...pds.asked].sort(), writes: partWrites(), onHost: [onHost('r2'), onHost('c1')], held: [held('r2'), held('c1')], rows: [rowOf(RIDE, 'r2'), rowOf(CYC, 'c1')].map(Boolean), partsAt: S().partsAt != null }
    await reload()
    await reload()
    SW.goneLater = { asked: [...pds.asked].sort(), writes: partWrites(), onHost: [onHost('r2'), onHost('c1')], held: [held('r2'), held('c1')], kept: [onHost('r1'), held('r1'), rowOf(RIDE, 'r1')?.part != null] }
    // A second sign-in on this device, and a cold one (no snapshot): the same.
    await signIn()
    await drain()
    mem.clear()
    await signIn()
    await drain()
    SW.goneSessions = { asked: [...pds.asked], writes: partWrites(), onHost: [onHost('r2'), onHost('c1')], held: [held('r2'), held('c1')] }
    // The entry back (another device's Undo landing late): the part joins it again, its value whole.
    pub[TC.entry].push(['r2', ent(RIDE, [{ key: 'km', value: 12 }], '2026-10-02')])
    await reload()
    SW.goneBack = { joined: rowOf(RIDE, 'r2')?.part != null, hr: hrOf(rowOf(RIDE, 'r2')) }

    // ---- a row deleted here with the parts unread: no part delete; Undo joins it again
    begin()
    pds.failParts = true
    await signIn()
    const r1 = rowOf(RIDE, 'r1')
    SW.hereUnread = { partsAt: S().partsAt, joined: r1?.part != null }
    await store.deleteRow(trackerOf(RIDE), r1)
    await drain()
    pds.failParts = false
    pds.asked = []
    pds.writes.length = 0
    await reload()
    SW.hereSame = { partsAt: S().partsAt != null, asked: [...pds.asked], writes: partWrites(), onHost: onHost('r1') }
    await store.restoreEntry(trackerOf(RIDE), r1)
    await drain()
    await reload()
    const back = rowOf(RIDE, 'r1')
    SW.hereUndo = { joined: back?.part != null, hr: hrOf(back), onHost: onHost('r1') }
    // The same delete with no Undo, on a device that never saw the part (no
    // snapshot): the part stays, this session and the next.
    pds.failParts = true
    mem.clear()
    await signIn()
    await store.deleteRow(trackerOf(RIDE), rowOf(RIDE, 'r1'))
    await drain()
    pds.failParts = false
    pds.asked = []
    pds.writes.length = 0
    await reload()
    SW.hereSame2 = { asked: [...pds.asked], onHost: onHost('r1') }
    pds.asked = []
    pds.writes.length = 0
    await signIn()
    await drain()
    SW.nextSession = { asked: [...pds.asked], writes: partWrites(), onHost: onHost('r1'), held: held('r1') }

    // ---- the parts read whole, then a row logged on another device whose part this one doesn't hold
    // (its part read failed on the load that brought the entry): deleteRow queues the entry's delete alone
    begin()
    await signIn()
    pub[TC.entry].push(['r7', ent(RIDE, [{ key: 'km', value: 30 }], '2026-10-07')])
    spaces[PERS][TC.entryPart].push(['r7', partRec('r7', [{ key: 'hr', value: 171 }])])
    pds.failParts = true
    await reload()
    const r7 = rowOf(RIDE, 'r7')
    SW.notHeld = { partsAt: S().partsAt != null, row: !!r7, joined: r7?.part != null, held: held('r7') }
    SW.notHeldDel = await queuedBy(() => store.deleteRow(trackerOf(RIDE), r7))
    await drain()
    SW.notHeldHost = { entry: !!hostEntry('r7'), part: hostPart('r7')?.fields || null }
    SW.notHeldUndo = await queuedBy(() => store.restoreEntry(trackerOf(RIDE), r7))
    await drain()
    pds.failParts = false
    await reload()
    SW.notHeldBack = { joined: rowOf(RIDE, 'r7')?.part != null, hr: hrOf(rowOf(RIDE, 'r7')) }
    // A part the store holds only in its list (not joined into the row it
    // was given): deleted with the row, and its Undo puts it back.
    // The store's own row as its public entry alone, its part still listed.
    const r2bare = FPv.publicRow(rowOf(RIDE, 'r2'))
    const stateRows = S().entriesByTracker
    store.__checkSetRows({ ...stateRows, [RIDE]: (stateRows[RIDE] || []).map((e) => (e.rkey === 'r2' ? r2bare : e)) })
    SW.listed = { joined: rowOf(RIDE, 'r2')?.part != null, held: held('r2'), fields: rowOf(RIDE, 'r2')?.value?.fields?.map((f) => f.key) }
    SW.listedDel = await queuedBy(() => store.deleteRow(trackerOf(RIDE), r2bare))
    SW.listedUndo = await queuedBy(() => store.restoreEntry(trackerOf(RIDE), r2bare))
    await drain()
    await reload()
    SW.listedBack = { joined: rowOf(RIDE, 'r2')?.part != null, hr: hrOf(rowOf(RIDE, 'r2')), host: hostPart('r2')?.fields || null }

    // ---- the drain: an entry before its part, even when the part's op is older
    begin()
    await signIn()
    net.onLine = false
    ops.clear()
    const added = await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 40 }, { key: 'hr', value: 177 }], date: '2026-10-08' })
    const partKey = `${ME}::${PERS}::${TC.entryPart}::${added.rkey}`
    const partBefore = ops.get(partKey)
    await new Promise((r) => setTimeout(r, 5))
    await store.editRow(trackerOf(RIDE), rowOf(RIDE, added.rkey), { note: 'Windy' })
    const entryOp = ops.get(`${ME}::${TC.entry}::${added.rkey}`)
    SW.olderPart = { same: ops.get(partKey)?.id === partBefore?.id, older: (ops.get(partKey)?.ts || 0) < (entryOp?.ts || 0) }
    // The entry's put keeps failing (retried): no part is sent, twice over.
    pds.fail = { [TC.entry]: 502 }
    pds.writes.length = 0
    await drain()
    await drain()
    SW.failing = { sent: sentFor(added.rkey), tried: pds.tried.filter((t) => t[2] === added.rkey).length >= 2, left: [...ops.values()].filter((o) => o.rkey === added.rkey).map((o) => o.collection).sort(), onHost: !!hostPart(added.rkey) }
    pds.fail = {}
    pds.writes.length = 0
    await drain()
    SW.landed = { sent: sentFor(added.rkey), hr: hostPart(added.rkey)?.fields || null, note: hostEntry(added.rkey)?.note || null, left: ops.size }
    // The same with ops as any writer might have queued them: a part older
    // than its entry's op and than its tracker's put, an area's part older
    // than its folder's put. Everything else keeps its place.
    const FOLDER = `at://${ME}/${TC.folder}/home`
    const fpRec = { $type: TC.folderPart, folder: FOLDER, members: [RIDE], createdAt: T0 }
    begin()
    await signIn()
    pds.writes.length = 0
    queueRaw(
      rawOp('put', TC.entryPart, 'q1', 1000, { space: PERS, record: partRec('q1', [{ key: 'hr', value: 131 }]) }),
      rawOp('put', TC.folderPart, 'home', 1001, { space: PERS, record: fpRec }),
      rawOp('put', TC.entry, 'q1', 1002, { record: ent(RIDE, [{ key: 'km', value: 5 }], '2026-10-09') }),
      rawOp('put', TC.dataset, 'ride', 1003, { record: rideRec }),
      rawOp('put', TC.folder, 'home', 1004, { record: { $type: TC.folder, name: 'Home', visibility: 'unlisted', members: [RIDE], createdAt: T0, updatedAt: T0 } }),
      rawOp('put', TC.entry, 'q2', 1005, { record: ent(RIDE, [{ key: 'km', value: 6 }], '2026-10-09') }),
    )
    await drain()
    SW.rawOrder = pds.writes.map((w) => [w[2], w[3]])
    // An area's part never goes while its folder's put keeps failing.
    begin()
    await signIn()
    pds.writes.length = 0
    pds.fail = { [TC.folder]: 502 }
    queueRaw(
      rawOp('put', TC.folderPart, 'home', 1000, { space: PERS, record: fpRec }),
      rawOp('put', TC.folder, 'home', 1001, { record: { $type: TC.folder, name: 'Home', visibility: 'unlisted', members: [RIDE], createdAt: T0, updatedAt: T0 } }),
    )
    await drain()
    await drain()
    SW.folderFailing = { sent: pds.writes.map((w) => [w[2], w[3]]), left: [...ops.values()].map((o) => o.collection).sort() }
    pds.fail = {}
    await drain()
    SW.folderLanded = { sent: pds.writes.map((w) => [w[2], w[3]]), left: ops.size }

    // ---- a refused write never lands half
    // A new row whose entry put is refused (a 400): its part op goes with it.
    begin()
    await signIn()
    net.onLine = false
    ops.clear()
    const lost = await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 41 }, { key: 'hr', value: 178 }], date: '2026-10-10' })
    pds.fail = { [TC.entry]: 400 }
    pds.writes.length = 0
    await drain()
    pds.fail = {}
    await settle()
    SW.refusedNew = { sent: sentFor(lost.rkey), left: ops.size, onHost: [!!hostEntry(lost.rkey), !!hostPart(lost.rkey)], row: !!rowOf(RIDE, lost.rkey), held: held(lost.rkey) }
    // An edit of r1 with a new private value, refused: the part keeps the stored value.
    net.onLine = false
    ops.clear()
    await store.editRow(trackerOf(RIDE), rowOf(RIDE, 'r1'), { fields: [{ key: 'km', value: 11 }, { key: 'hr', value: 199 }] })
    pds.fail = { [TC.entry]: 400 }
    pds.writes.length = 0
    await drain()
    pds.fail = {}
    await settle()
    SW.refusedEdit = { sent: sentFor('r1'), left: ops.size, host: hostPart('r1')?.fields || null, hr: hrOf(rowOf(RIDE, 'r1')) }
    // A delete of r1 refused: its part's delete goes with it, and the row comes back whole.
    net.onLine = false
    ops.clear()
    await store.deleteRow(trackerOf(RIDE), rowOf(RIDE, 'r1'))
    pds.fail = { [TC.entry]: 400 }
    pds.writes.length = 0
    await drain()
    pds.fail = {}
    await settle()
    SW.refusedDel = { sent: sentFor('r1'), left: ops.size, onHost: [!!hostEntry('r1'), !!hostPart('r1')], joined: rowOf(RIDE, 'r1')?.part != null, hr: hrOf(rowOf(RIDE, 'r1')) }
    // A part op queued BEFORE the refused entry put (it may follow an entry
    // that already landed) is not taken with it.
    pds.writes.length = 0
    queueRaw(
      rawOp('put', TC.entryPart, 'r2', 1000, { space: PERS, record: partRec('r2', [{ key: 'hr', value: 165 }]) }),
      rawOp('put', TC.entry, 'r2', 1001, { record: ent(RIDE, [{ key: 'km', value: 13 }], '2026-10-02') }),
    )
    pds.fail = { [TC.entry]: 400 }
    await drain()
    pds.fail = {}
    await settle()
    SW.refusedOlder = { sent: sentFor('r2'), host: hostPart('r2')?.fields || null }
    // A refused folder put takes its area's part op with it.
    pds.writes.length = 0
    queueRaw(
      rawOp('put', TC.folder, 'home', 2000, { record: { $type: TC.folder, name: 'Home', visibility: 'unlisted', members: [RIDE], createdAt: T0, updatedAt: T0 } }),
      rawOp('put', TC.folderPart, 'home', 2001, { space: PERS, record: fpRec }),
    )
    pds.fail = { [TC.folder]: 400 }
    await drain()
    pds.fail = {}
    await settle()
    SW.refusedFolder = { sent: pds.writes.filter((w) => w[3] === 'home').map((w) => [w[2], w[3]]), left: [...ops.values()].filter((o) => o.rkey === 'home').length, onHost: (spaces[PERS][TC.folderPart] || []).some(([k]) => k === 'home') }
    // A part DELETE queued before the refused entry put goes with it, however old (R1).
    pds.writes.length = 0
    queueRaw(rawOp('delete', TC.entryPart, 'r2', 3000, { space: PERS }), rawOp('put', TC.entry, 'r2', 3001, { record: ent(RIDE, [{ key: 'km', value: 14 }], '2026-10-02') }))
    pds.fail = { [TC.entry]: 400 }
    await drain()
    pds.fail = {}
    await settle()
    SW.refusedOlderDelete = { sent: sentFor('r2'), left: ops.size, host: hostPart('r2')?.fields || null }

    // ---- a refused write and its parts, write by write: never a private value lost
    const pause = () => new Promise((r) => setTimeout(r, 5))
    const entryKeyOf = (rkey) => `${ME}::${TC.entry}::${rkey}`
    const partKeyOf = (rkey) => `${ME}::${PERS}::${TC.entryPart}::${rkey}`
    const keysOf = (rkey) => [...ops.values()].filter((o) => o.rkey === rkey).map((o) => o.collection).sort()
    // Heart rate turned Public: an edit of a row then moves its value into the entry and deletes the part.
    const hrPublic = async () => {
      const t = trackerOf(RIDE)
      await store.updateTracker(t, { fields: t.value.fields.map((f) => (f.key === 'hr' ? { ...f, visibility: 'public' } : f)) })
      await drain()
    }
    const edit = (rkey, patch) => {
      const row = rowOf(RIDE, rkey)
      return store.editRow(trackerOf(RIDE), row, { fields: row.value.fields, ...patch })
    }
    // After the drain and a whole load: what was sent for the rkey, the host's part, the row.
    const outcome = (rkey) => ({ sent: sentFor(rkey), host: hostPart(rkey)?.fields || null, hr: hrOf(rowOf(RIDE, rkey)), joined: rowOf(RIDE, rkey)?.part != null, left: ops.size })
    const refusedDrain = async (rkey, { status = 400 } = {}) => {
      pds.fail = { [TC.entry]: status }
      pds.writes.length = 0
      await drain()
      pds.fail = {}
      await reload()
      return outcome(rkey)
    }

    // (1) Two edits offline, the part's delete queued with the first: the
    // entry's op coalesced (its ts now newer than the part's, its since the
    // first write's), then refused for good.
    begin()
    await signIn()
    await hrPublic()
    net.onLine = false
    await edit('r1', { note: 'one' })
    const first = ops.get(entryKeyOf('r1'))
    const partDel = ops.get(partKeyOf('r1'))
    await pause()
    await edit('r1', { note: 'two' })
    const second = ops.get(entryKeyOf('r1'))
    SW.coalescedOps = { part: partDel?.type ?? null, sameOp: ops.get(partKeyOf('r1'))?.id === partDel?.id, older: (partDel?.ts ?? 0) < (second?.ts ?? 0), since: second?.since === first?.ts }
    SW.coalescedDelete = await refusedDrain('r1')
    // The same through a retried failure: edit 1's put fails (502), edit 2 coalesces it, then 400.
    begin()
    await signIn()
    await hrPublic()
    pds.fail = { [TC.entry]: 502 }
    await edit('r1', { note: 'one' })
    await drain()
    await pause()
    await edit('r1', { note: 'two' })
    SW.retriedDelete = await refusedDrain('r1')
    // A part PUT riding with a write the refused op coalesced (hr stays private: 150 to 199, then a note).
    begin()
    await signIn()
    pds.fail = { [TC.entry]: 502 }
    await edit('r1', { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 199 }] })
    await drain()
    await pause()
    await edit('r1', { note: 'two' })
    SW.retriedPut = await refusedDrain('r1')

    // A part put that carries an older write whose entry LANDED: a new row's
    // entry lands, its part's put fails (retried), an edit coalesces into the
    // part, and that edit's entry put is refused. The part is still sent.
    begin()
    await signIn()
    net.onLine = false
    const landed1 = await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 42 }, { key: 'hr', value: 177 }], date: '2026-10-11' })
    pds.failSpace = 502
    await drain()
    pds.failSpace = 0
    SW.landedFirst = { entry: !!hostEntry(landed1.rkey), part: !!hostPart(landed1.rkey), left: keysOf(landed1.rkey) }
    await pause()
    net.onLine = false
    await edit(landed1.rkey, { fields: [{ key: 'km', value: 42 }, { key: 'hr', value: 188 }] })
    SW.landedThenRefused = await refusedDrain(landed1.rkey)
    // The same when the edit is made while that entry put is in flight (it
    // lands; the edit's entry op starts its own since, the part's carries the
    // landed write's).
    begin()
    await signIn()
    net.onLine = false
    const landed2 = await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 43 }, { key: 'hr', value: 177 }], date: '2026-10-12' })
    let puts2 = 0
    pds.onPut = async (a) => {
      if (a.collection !== TC.entry || a.rkey !== landed2.rkey || puts2++) return
      await edit(landed2.rkey, { fields: [{ key: 'km', value: 43 }, { key: 'hr', value: 188 }] })
      pds.failSpace = 502
    }
    await drain()
    pds.onPut = null
    pds.failSpace = 0
    SW.inFlightLanded = { entry: hostEntry(landed2.rkey)?.fields || null, part: hostPart(landed2.rkey)?.fields || null, left: keysOf(landed2.rkey) }
    SW.inFlightRefused = await refusedDrain(landed2.rkey)

    // (2) Superseded: edited again while the refused put is in flight. That
    // pass neither sends nor drops the part's delete; the next pass sends it
    // after the newer write, refused too (or landing).
    begin()
    await signIn()
    await hrPublic()
    net.onLine = false
    await edit('r1', { note: 'one' })
    let puts3 = 0
    pds.onPut = async (a) => {
      if (a.collection === TC.entry && a.rkey === 'r1' && puts3++ === 0) await edit('r1', { note: 'two' })
    }
    pds.fail = { [TC.entry]: 400 }
    pds.writes.length = 0
    net.onLine = true
    await store.flush()
    SW.supersededPass = { sent: sentFor('r1'), left: keysOf('r1'), host: hostPart('r1')?.fields || null }
    await settle()
    await drain()
    pds.onPut = null
    pds.fail = {}
    await reload()
    SW.supersededRefused = outcome('r1')
    begin()
    await signIn()
    await hrPublic()
    net.onLine = false
    await edit('r1', { note: 'one' })
    let puts4 = 0
    pds.onPut = async (a) => {
      if (a.collection !== TC.entry || a.rkey !== 'r1') return
      if (puts4++ === 0) await edit('r1', { note: 'two' })
      else pds.fail = {}
    }
    pds.fail = { [TC.entry]: 400 }
    pds.writes.length = 0
    await drain()
    await drain()
    pds.onPut = null
    pds.fail = {}
    await reload()
    SW.supersededLanded = { ...outcome('r1'), entry: hostEntry('r1')?.fields || null, note: hostEntry('r1')?.note || null }

    // (3) A sign-out inside the refusal, before the parts are decided:
    // nothing is deleted, so the refused op is sent again next session
    // (refused again here, or landing).
    for (const again of ['refused', 'landed']) {
      begin()
      await signIn()
      await hrPublic()
      net.onLine = false
      await edit('r1', { note: 'windy' })
      pds.fail = { [TC.entry]: 400 }
      let out = false
      globalThis.__onGetOp = async (key) => {
        if (out || key !== entryKeyOf('r1')) return
        out = true
        store.resetTrackers()
      }
      pds.writes.length = 0
      net.onLine = true
      await store.flush().catch(() => {})
      await settle()
      globalThis.__onGetOp = null
      const mid = { left: keysOf('r1'), host: hostPart('r1')?.fields || null, sent: sentFor('r1') }
      if (again === 'landed') pds.fail = {}
      await signIn()
      await drain()
      pds.fail = {}
      await reload()
      SW[`signOut_${again}`] = { mid, after: { ...outcome('r1'), entry: hostEntry('r1')?.fields || null } }
    }
    // …and a sign-out while the parts are being dropped: the refused op is
    // still deleted after them (nothing returns between), parts first.
    begin()
    await signIn()
    await hrPublic()
    net.onLine = false
    await edit('r1', { note: 'gusty' })
    pds.fail = { [TC.entry]: 400 }
    const order = []
    let out2 = false
    globalThis.__onDeleteOpIf = async (key) => {
      if (!key.endsWith('::r1')) return
      order.push(key.includes(TC.entryPart) ? 'part' : 'entry')
      if (out2) return
      out2 = true
      store.resetTrackers()
    }
    net.onLine = true
    await store.flush().catch(() => {})
    await settle()
    globalThis.__onDeleteOpIf = null
    SW.signOutDropping = { order, left: keysOf('r1'), host: hostPart('r1')?.fields || null }
    await signIn()
    await drain()
    pds.fail = {}
    await reload()
    SW.signOutDroppingAfter = outcome('r1')

    // ---- a part op's versions (V1 to V5): each write a part rode with, by name
    // (final8's probes: skeptic9 b1, b2, b3, b5, c; verify8 v8, v9). Each
    // ends with the host's entry or part holding the value and a whole load
    // joining it into the row.
    const RIDE_WT = [{ key: 'km', label: 'Distance', type: 'number' }, { key: 'hr', label: 'Heart rate', type: 'number', visibility: 'private' }, { key: 'wt', label: 'Weight', type: 'number', visibility: 'private' }]
    const withWeight = async () => {
      await store.updateTracker(trackerOf(RIDE), { fields: RIDE_WT })
      await drain()
    }
    // Heart rate turned Public without a drain (queued, or inside a write in flight).
    const hrPublicQueued = (uri = RIDE) => {
      const t = trackerOf(uri)
      return store.updateTracker(t, { fields: t.value.fields.map((f) => (f.key === 'hr' ? { ...f, visibility: 'public' } : f)) })
    }
    // `key`'s value for `rkey`: on the host (its entry or its part) and in the row a whole load reads.
    const keptOf = (rkey, key = 'hr', uri = RIDE) => {
      const host = [...(hostEntry(rkey)?.fields || []), ...(hostPart(rkey)?.fields || [])].find((f) => f.key === key)?.value ?? null
      const row = rowOf(uri, rkey)
      return { host, row: row?.value?.fields?.find((f) => f.key === key)?.value ?? null, joined: row?.part != null }
    }
    // A new row whose entry lands while its part's put keeps failing (503, retried); left offline.
    const landedRow = async (fields) => {
      net.onLine = false
      const { rkey } = await store.addRow(trackerOf(RIDE), { fields, date: '2026-10-13' })
      pds.failSpace = 503
      await drain()
      net.onLine = false
      return rkey
    }
    // The space back, the next entry (or folder) write refused for good, then a whole load.
    const refuseNext = async (collection = TC.entry) => {
      pds.failSpace = 0
      pds.fail = { [collection]: 400 }
      await drain()
      pds.fail = {}
      await reload()
    }
    const at = (rkey) => ({ landed: !!hostEntry(rkey), partOnHost: !!hostPart(rkey), left: keysOf(rkey) })

    // b1 vis: the entry landed, its part's put unsent; Heart rate turned
    // Public and the row edited (the part op a DELETE over that put); the
    // edit refused. The put's version rides with the landed write: sent.
    begin()
    await signIn()
    let rk = await landedRow([{ key: 'km', value: 10 }, { key: 'hr', value: 150 }])
    SW.vLanded = at(rk)
    await hrPublicQueued()
    await edit(rk, { note: 'windy' })
    SW.vDeleteOverPut = { type: ops.get(partKeyOf(rk))?.type, versions: (ops.get(partKeyOf(rk))?.versions || []).map((v) => [v.type, !!v.host]) }
    await refuseNext()
    SW.vB1vis = keptOf(rk)
    // b1 clear: Heart rate stays private, the edit clears it (a delete over the put).
    begin()
    await signIn()
    rk = await landedRow([{ key: 'km', value: 10 }, { key: 'hr', value: 150 }])
    await store.editRow(trackerOf(RIDE), rowOf(RIDE, rk), { fields: [{ key: 'km', value: 10 }], note: 'cleared' })
    await refuseNext()
    SW.vB1clear = keptOf(rk)
    // b1 wt: two private columns, Heart rate turned Public: a smaller put ({wt}) over the put.
    begin()
    await signIn()
    await withWeight()
    rk = await landedRow([{ key: 'km', value: 10 }, { key: 'hr', value: 150 }, { key: 'wt', value: 70 }])
    await hrPublicQueued()
    await edit(rk, { note: 'windy' })
    await refuseNext()
    SW.vB1wt = { hr: keptOf(rk), wt: keptOf(rk, 'wt') }
    // c del: the row deleted, its entry's delete refused.
    begin()
    await signIn()
    rk = await landedRow([{ key: 'km', value: 10 }, { key: 'hr', value: 150 }])
    await store.deleteRow(trackerOf(RIDE), rowOf(RIDE, rk))
    await refuseNext()
    SW.vCdel = { ...keptOf(rk), entry: !!hostEntry(rk) }
    // c chain3: edit 2 (hr 160) lands too while the part's put still fails;
    // Heart rate turned Public, edit 3 (the part a delete) refused.
    begin()
    await signIn()
    rk = await landedRow([{ key: 'km', value: 10 }, { key: 'hr', value: 150 }])
    await store.editRow(trackerOf(RIDE), rowOf(RIDE, rk), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 160 }], note: 'two' })
    await drain()
    net.onLine = false
    SW.vChainLanded = { note: hostEntry(rk)?.note || null, partOnHost: !!hostPart(rk) }
    await hrPublicQueued()
    await edit(rk, { note: 'three' })
    await refuseNext()
    SW.vCchain3 = keptOf(rk)
    // c relogin: signed out and in between (the outbox kept), then the edit refused.
    begin()
    await signIn()
    rk = await landedRow([{ key: 'km', value: 10 }, { key: 'hr', value: 150 }])
    await signIn()
    net.onLine = false
    await hrPublicQueued()
    await edit(rk, { note: 'windy' })
    await refuseNext()
    SW.vCrelogin = keptOf(rk)
    // c import: a workout imported (Heart rate private), its parts' puts
    // failing; Heart rate turned Public; the same file imported again, refused.
    begin()
    const CYC3 = `at://${ME}/${TC.dataset}/cyc3`
    pub[TC.dataset].push(['cyc3', { ...cycRec, name: 'Cycling 3', routes: undefined, fields: WK.workoutColumns('ride').map((f) => (f.key === 'hr' ? { ...f, visibility: 'private' } : f)) }])
    await signIn()
    const W3 = RO.importRkey('fit:c3', '2026-10-12T07:00:00.000Z')
    const file3 = [{ rkey: W3, startedAt: '2026-10-12T07:00:00.000Z', endedAt: '2026-10-12T08:10:00.000Z', fields: [{ key: 'distance', value: 24300000 }, { key: 'moving', value: 3720 }, { key: 'hr', value: 139 }] }]
    net.onLine = false
    await store.importWorkouts(trackerOf(CYC3), file3, { now: new Date('2026-10-20T09:00:00Z') })
    pds.failSpace = 503
    await drain()
    net.onLine = false
    SW.vImportLanded = at(W3)
    await hrPublicQueued(CYC3)
    await store.importWorkouts(trackerOf(CYC3), file3, { now: new Date('2026-10-21T09:00:00Z') })
    await refuseNext()
    SW.vCimport = keptOf(W3, 'hr', CYC3)
    // b2 two: the edit (Heart rate turned Public, a note) made while the
    // part's first put is in flight (it lands): the new part op's versions
    // are tagged with the edit's entry write, not the part op it replaced;
    // that edit refused.
    begin()
    await signIn()
    await withWeight()
    net.onLine = false
    rk = (await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }, { key: 'wt', value: 70 }], date: '2026-10-13' })).rkey
    let inFlight = false
    pds.onSpacePut = async (a) => {
      if (inFlight || a.collection !== TC.entryPart || a.rkey !== rk) return
      inFlight = true
      await hrPublicQueued()
      await edit(rk, { note: 'windy' })
      pds.fail = { [TC.entry]: 400 }
    }
    await drain()
    await drain()
    pds.onSpacePut = null
    pds.fail = {}
    await reload()
    SW.vB2two = { hr: keptOf(rk), wt: keptOf(rk, 'wt') }
    // b5 refuse2: superseded, then refused again: edit 1 (wt 71) refused
    // while edit 2 (Heart rate turned Public, a note) waits behind it, then
    // edit 2 refused: the part the host has stays exactly as it was.
    begin()
    await signIn()
    await withWeight()
    net.onLine = false
    rk = (await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }, { key: 'wt', value: 70 }], date: '2026-10-13' })).rkey
    await drain()
    net.onLine = false
    await store.editRow(trackerOf(RIDE), rowOf(RIDE, rk), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }, { key: 'wt', value: 71 }] })
    let edit2 = false
    pds.onPut = async (a) => {
      if (edit2 || a.collection !== TC.entry || a.rkey !== rk) return
      edit2 = true
      await hrPublicQueued()
      await edit(rk, { note: 'windy' })
    }
    pds.fail = { [TC.entry]: 400 }
    pds.writes.length = 0
    await drain()
    await drain()
    pds.onPut = null
    pds.fail = {}
    await reload()
    SW.vB5 = { hr: keptOf(rk), wt: keptOf(rk, 'wt'), partSent: sentFor(rk).some(([, c]) => c === TC.entryPart) }
    // b3 direct: a pass started while the edit is being queued (inside its
    // read of the outbox) sees the edit's entry op and part op together or not at all.
    begin()
    await signIn()
    await hrPublic()
    let started = false
    globalThis.__onGetOp = async (key) => {
      if (started || key !== partKeyOf('r1')) return
      started = true
      store.flush()
      await new Promise((r) => setTimeout(r, 30))
    }
    pds.fail = { [TC.entry]: 400 }
    await edit('r1', { note: 'windy' })
    await settle()
    await new Promise((r) => setTimeout(r, 250))
    globalThis.__onGetOp = null
    pds.fail = {}
    await reload()
    SW.vB3 = keptOf('r1')
    // v8: a pass whose snapshot is taken the moment the edit's entry op is
    // in the outbox (an IndexedDB transaction is atomic: a pass reads all of
    // one or none) holds its part op too.
    begin()
    await signIn()
    await hrPublic()
    let armed = true
    let passP = null
    const set0 = ops.set
    ops.set = function (k, v) {
      const r = set0.call(this, k, v)
      if (armed && v?.collection === TC.entry && v?.type === 'put' && v?.rkey === 'r1') {
        armed = false
        queueMicrotask(() => (passP = store.flush()))
      }
      return r
    }
    pds.fail = { [TC.entry]: 400 }
    try {
      await edit('r1', { note: 'one' })
      await passP
      await settle()
    } finally {
      ops.set = set0
    }
    SW.vV8pass = { left: keysOf('r1'), partOnHost: !!hostPart('r1') }
    pds.fail = {}
    await drain()
    await reload()
    SW.vV8 = keptOf('r1')
    // v9 note: a new row's entry put lands but its answer is lost (a 502
    // after the host wrote it), so the pass stops before the part; a note
    // edited, refused. The lost answer may have landed: the edit starts its
    // own since and the part's put is still sent.
    begin()
    await signIn()
    net.onLine = false
    rk = (await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }], date: '2026-10-13' })).rkey
    let lost9 = true
    pds.afterPut = async (a) => {
      if (!lost9 || a.collection !== TC.entry || a.rkey !== rk) return
      lost9 = false
      failRetried()
    }
    await drain()
    net.onLine = false
    pds.afterPut = null
    SW.vV9lost = at(rk)
    await edit(rk, { note: 'windy' })
    await refuseNext()
    SW.vV9 = keptOf(rk)

    // ---- a write that may have landed (final8's probes: skeptic10 k1, k1b,
    // k2, k2-import, k3; verifyV signout-inflight2 and snap-lock). An entry
    // or folder op this page didn't queue (after a relaunch or a sign-out)
    // counts as possibly sent, and one whose request got no answer (a
    // retried failure) as possibly landed: its refusal never takes the part
    // versions that rode with it (trackerStore#mayHaveLanded). Each ends
    // with the value on the host and the row (or the area) reading it after
    // a whole load.
    const CHECKING = { status: 'checking', supported: false, reason: null, personal: null, groups: [] }
    const NO_ANSWER = { status: 'unsupported', supported: false, reason: null, personal: null, groups: [] }
    // The app relaunched offline: fresh module state, the outbox and the snapshot kept.
    const relaunch = async (sp = READY) => {
      globalThis.__checkSpaces = sp
      net.onLine = false
      store.resetTrackers()
      store.initTrackers(agent, ME, 'me.test')
      await settle()
    }
    // The next public put of `collection` (with `rkey`) lands and its answer is lost (a 502).
    const loseAnswer = (collection, rkey) => {
      let once = true
      pds.afterPut = async (a) => {
        if (!once || a.collection !== collection || a.rkey !== rkey) return
        once = false
        failRetried()
      }
    }
    // A new row (Heart rate 150, private) whose entry put lands with its answer lost; left offline.
    const lostAnswerRow = async () => {
      net.onLine = false
      const { rkey } = await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }], date: '2026-10-14' })
      loseAnswer(TC.entry, rkey)
      await drain()
      pds.afterPut = null
      net.onLine = false
      return rkey
    }
    // That op sent again (no edit between) and refused for good, then a whole load.
    const retryRefused = async (collection = TC.entry) => {
      pds.fail = { [collection]: 400 }
      await drain()
      pds.fail = {}
      await reload()
    }

    // K1 note: a relaunch after that pass; a note edited offline (the part
    // op as queued), refused. The edit starts its own since (the op it
    // replaces wasn't queued by this page), so the put of 150 is sent.
    begin()
    await signIn()
    rk = await lostAnswerRow()
    SW.kLost = at(rk)
    const sinceLost = ops.get(entryKeyOf(rk))?.since ?? 0
    await relaunch()
    await edit(rk, { note: 'windy' })
    SW.kOwnSince = (ops.get(entryKeyOf(rk))?.since ?? 0) > sinceLost
    await refuseNext()
    SW.k1note = keptOf(rk)
    // K1 hr: the same, the edit changing Heart rate 150 to 160 (the part op coalesced).
    begin()
    await signIn()
    rk = await lostAnswerRow()
    await relaunch()
    await edit(rk, { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 160 }] })
    await refuseNext()
    SW.k1hr = keptOf(rk)
    // K1 (k1b): relaunched while the spaces are still being checked, or with no answer.
    for (const [name, sp] of [['checking', CHECKING], ['noAnswer', NO_ANSWER]]) {
      begin()
      await signIn()
      rk = await lostAnswerRow()
      await relaunch(sp)
      await edit(rk, { note: 'windy' })
      await refuseNext()
      SW[`k1b_${name}`] = keptOf(rk)
    }
    // K2 add: one op, two attempts: the new row's entry put lands with its
    // answer lost, and its retry (no edit between, one tab) is refused.
    begin()
    await signIn()
    rk = await lostAnswerRow()
    SW.k2addLost = at(rk)
    await retryRefused()
    SW.k2add = keptOf(rk)
    // K2 after a relaunch: the same retry, from a page that didn't queue it.
    begin()
    await signIn()
    rk = await lostAnswerRow()
    await relaunch()
    await retryRefused()
    SW.k2relaunch = keptOf(rk)
    // K2 flip: Heart rate Public (a row with 150 in its entry), turned
    // Private; a note edited moves it into the part; that entry put lands
    // with its answer lost (the entry now without it), its retry refused.
    begin()
    await signIn()
    await hrPublic()
    net.onLine = false
    rk = (await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }], date: '2026-10-14' })).rkey
    await drain()
    SW.k2flipPublic = { entry: hostEntry(rk)?.fields || null, partOnHost: !!hostPart(rk) }
    {
      const t = trackerOf(RIDE)
      await store.updateTracker(t, { fields: t.value.fields.map((f) => (f.key === 'hr' ? { ...f, visibility: 'private' } : f)) })
      await drain()
    }
    net.onLine = false
    await edit(rk, { note: 'moved' })
    loseAnswer(TC.entry, rk)
    await drain()
    pds.afterPut = null
    SW.k2flipLost = { entry: hostEntry(rk)?.fields || null, note: hostEntry(rk)?.note || null, partOnHost: !!hostPart(rk), left: keysOf(rk) }
    await retryRefused()
    SW.k2flip = keptOf(rk)
    // K2 import: three workouts imported in one batch (Heart rate private);
    // the second's entry put lands with its answer lost, its retry refused.
    begin()
    const CYC4 = `at://${ME}/${TC.dataset}/cyc4`
    pub[TC.dataset].push(['cyc4', { ...cycRec, name: 'Cycling 4', routes: undefined, fields: WK.workoutColumns('ride').map((f) => (f.key === 'hr' ? { ...f, visibility: 'private' } : f)) }])
    await signIn()
    const file4 = ['2026-10-15', '2026-10-16', '2026-10-17'].map((d, i) => ({
      rkey: RO.importRkey(`fit:k${i}`, `${d}T07:00:00.000Z`),
      startedAt: `${d}T07:00:00.000Z`,
      endedAt: `${d}T08:00:00.000Z`,
      fields: [{ key: 'distance', value: 20000000 + i }, { key: 'moving', value: 3600 }, { key: 'hr', value: 140 + i }],
    }))
    const B4 = file4[1].rkey
    net.onLine = false
    await store.importWorkouts(trackerOf(CYC4), file4, { now: new Date('2026-10-20T09:00:00Z') })
    loseAnswer(TC.entry, B4)
    await drain()
    pds.afterPut = null
    SW.k2importLost = file4.map(({ rkey }) => [!!hostEntry(rkey), !!hostPart(rkey)])
    pds.onPut = async (a) => {
      if (a.collection === TC.entry && a.rkey === B4) throw xrpcError(400, 'InvalidRecord')
    }
    for (let i = 0; i < 3; i++) await drain()
    pds.onPut = null
    await reload()
    SW.k2import = file4.map(({ rkey }) => ({ entry: !!hostEntry(rkey), ...keptOf(rkey, 'hr', CYC4) }))

    // An area (k3): Body holding Run (public) and Resting pulse (in the
    // personal space, so only the folder's part names it).
    const RUNN = `at://${ME}/${TC.number}/run`
    const numRec = (name, extra = {}) => ({ $type: TC.number, name, inputMethod: 'toggle', visibility: 'public', createdAt: T0, updatedAt: T0, ...extra })
    const areaWorld = async () => {
      begin()
      pub[TC.number] = [['run', numRec('Run')]]
      spaces[PERS][TC.number] = [['resting', numRec('Resting pulse', { inputMethod: 'value', visibility: 'unlisted' })]]
      await signIn()
      return S().trackers.find((t) => t.value?.name === 'Resting pulse')?.uri || null
    }
    const hostFolder = (rkey) => (pub[TC.folder] || []).find(([k]) => k === rkey)?.[1] || null
    const hostFolderPart = (rkey) => (spaces[PERS][TC.folderPart] || []).find(([k]) => k === rkey)?.[1] || null
    const areaOf = (uri) => S().folders.find((f) => f.uri === uri) || null
    const areaKept = (area) => ({ name: hostFolder(area.rkey)?.name || null, folder: hostFolder(area.rkey)?.members || null, part: hostFolderPart(area.rkey)?.members || null, order: store.areaMembersOf(areaOf(area.uri))?.order || null })
    // The area made offline, its folder put landing with its answer lost; left offline.
    const lostAnswerArea = async (resting) => {
      net.onLine = false
      const area = await store.createArea({ name: 'Body', members: [RUNN, resting] })
      loseAnswer(TC.folder, area.rkey)
      await drain()
      pds.afterPut = null
      net.onLine = false
      return area
    }
    // K2 area (k3 retry): the folder put's retry refused.
    let resting = await areaWorld()
    let area = await lostAnswerArea(resting)
    SW.k3resting = resting
    SW.k3lost = { folder: hostFolder(area.rkey)?.members || null, partOnHost: !!hostFolderPart(area.rkey), left: keysOf(area.rkey) }
    await retryRefused(TC.folder)
    SW.k3retry = areaKept(area)
    // K1 area (k3 relaunch): relaunched offline, the area renamed (the
    // folder op coalesced), the rename refused.
    resting = await areaWorld()
    area = await lostAnswerArea(resting)
    await relaunch()
    await store.updateFolder(areaOf(area.uri), { name: 'Body and heart' })
    await refuseNext(TC.folder)
    SW.k3relaunch = areaKept(area)

    // A sign-out mid-request (verifyV signout-inflight2): the new row's
    // entry put lands while the account signs out, its answer (a 502)
    // arriving after; signed in again in the same tab, offline, a note
    // edited, refused.
    begin()
    await signIn()
    net.onLine = false
    rk = (await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }], date: '2026-10-14' })).rkey
    let release = null
    const answer = new Promise((r) => (release = r))
    let holding = true
    pds.afterPut = async (a) => {
      if (!holding || a.collection !== TC.entry || a.rkey !== rk) return
      holding = false
      await answer
      failRetried()
    }
    net.onLine = true
    const outPass = store.flush()
    await until(() => !!hostEntry(rk))
    store.resetTrackers()
    release()
    await outPass.catch(() => {})
    await settle()
    pds.afterPut = null
    SW.kSignOutLost = at(rk)
    net.onLine = false
    store.initTrackers(agent, ME, 'me.test')
    await settle()
    await edit(rk, { note: 'windy' })
    await refuseNext()
    SW.kSignOut = keptOf(rk)

    // The drain's snapshot under the outbox lock (verifyV snap-lock): r1
    // edited offline (Heart rate 160); online, a second edit (a note) is
    // being written when a pass starts. The pass waits for that write, so
    // it reads the two edits as one op carrying the first's since, never
    // the first alone: the first is never sent, and the refusal of the one
    // op takes 160 with it, the host's entry and part (150) as they were.
    begin()
    await signIn()
    net.onLine = false
    await edit('r1', { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 160 }] })
    net.onLine = true
    pds.failSpace = 503
    let snapArmed = true
    let snapPass = null
    globalThis.__onAddOps = async (list) => {
      if (!snapArmed || !list.some((o) => o.collection === TC.entry && o.rkey === 'r1')) return
      snapArmed = false
      snapPass = store.flush()
      await new Promise((r) => setTimeout(r, 40))
      SW.snapInside = { sent: sentFor('r1') }
    }
    pds.onPut = async (a) => {
      if (a.collection === TC.entry && a.rkey === 'r1' && a.record?.note === 'x') throw xrpcError(400, 'InvalidRecord')
    }
    pds.writes.length = 0
    await edit('r1', { note: 'x' })
    await snapPass
    await settle()
    globalThis.__onAddOps = null
    pds.failSpace = 0
    await drain()
    pds.onPut = null
    await reload()
    SW.snapLock = { ...outcome('r1'), entry: hostEntry('r1')?.fields || null, note: hostEntry('r1')?.note || null }

    // ---- an import never deletes a part it doesn't hold (as deleteRow): the
    // parts unread, a workout's entry gone with its part left on the host,
    // imported again with nothing private to put
    begin()
    const CYC2 = `at://${ME}/${TC.dataset}/cyc2`
    const W1 = RO.importRkey('fit:w1', '2026-10-12T07:00:00.000Z')
    pub[TC.dataset].push(['cyc2', { ...cycRec, name: 'Cycling 2', fields: WK.workoutColumns('ride').map((f) => (f.key === 'hr' ? { ...f, visibility: 'private' } : f)) }])
    spaces[PERS][TC.entryPart].push([W1, partRec(W1, [{ key: 'hr', value: 152 }], CYC2)])
    pds.failParts = true
    await signIn()
    SW.importUnread = { partsAt: S().partsAt, held: held(W1), row: !!rowOf(CYC2, W1) }
    SW.importQueued = await queuedBy(() =>
      store.importWorkouts(trackerOf(CYC2), [{ rkey: W1, startedAt: '2026-10-12T07:00:00.000Z', endedAt: '2026-10-12T08:10:00.000Z', fields: [{ key: 'distance', value: 24300000 }, { key: 'moving', value: 3720 }] }], { now: new Date('2026-10-20T09:00:00Z') }),
    )
    await drain()
    pds.failParts = false
    await reload()
    const w1 = rowOf(CYC2, W1)
    SW.importKept = { host: hostPart(W1)?.fields || null, entry: !!hostEntry(W1), joined: w1?.part != null, hr: hrOf(w1) }

    // ---- after a refusal, until a whole read (final8's probes: fsk r1 to
    // r4, u1, u2). A refused entry or folder op clears partsAt (or
    // folderPartsAt), so nothing writes a part blind until the parts are
    // read again; a decision that sends a part holds it as the store's part
    // (holdSentPart); one that drops it marks the rkey, so an edit leaving
    // the part as it was still queues it (_partsDecidedAway); and a whole
    // load's area sweep keeps the part of a folder whose delete is only
    // queued, or that this session deleted (_areasDeletedHere). Each ends
    // with the value on the host and in the row (or the area) a whole load
    // reads.
    // R1: the row's part taken away (a delete, or an edit clearing every
    // private value), refused for good; the reload after it reads the entry
    // while its part read fails (a 502); Heart rate then typed, 160.
    for (const mode of ['delete', 'clear']) {
      begin()
      await signIn()
      await withWeight()
      net.onLine = false
      rk = (await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }, { key: 'wt', value: 70 }], date: '2026-10-03' })).rkey
      await drain()
      pds.fail = { [TC.entry]: 400 }
      pds.failParts = true
      if (mode === 'delete') await store.deleteRow(trackerOf(RIDE), rowOf(RIDE, rk))
      else await store.editRow(trackerOf(RIDE), rowOf(RIDE, rk), { fields: [{ key: 'km', value: 10 }] })
      await drain()
      await settle()
      pds.fail = {}
      pds.failParts = false
      const back = rowOf(RIDE, rk)
      SW[`r1_${mode}_after`] = { partsAt: S().partsAt != null, row: !!back, joined: back?.part != null }
      await store.editRow(trackerOf(RIDE), back, { fields: [...back.value.fields.filter((f) => f.key !== 'hr'), { key: 'hr', value: 160 }] })
      await drain()
      await reload()
      SW[`r1_${mode}`] = { hr: keptOf(rk), wt: keptOf(rk, 'wt') }
    }
    // An area world for R2, U1 and U2: Run and Walk public, Resting pulse
    // (and Sleep) in the personal space; Body is Run, Resting pulse, Walk.
    const WALKN = `at://${ME}/${TC.number}/walk`
    const bodyWorld = async () => {
      begin()
      pub[TC.number] = [['run', numRec('Run')], ['walk', numRec('Walk')]]
      spaces[PERS][TC.number] = [
        ['resting', numRec('Resting pulse', { inputMethod: 'value', visibility: 'unlisted' })],
        ['sleep', numRec('Sleep', { inputMethod: 'value', visibility: 'unlisted' })],
      ]
      await signIn()
      const uriOf = (name) => S().trackers.find((t) => t.value?.name === name)?.uri || null
      const restingU = uriOf('Resting pulse')
      const body = await store.createArea({ name: 'Body', members: [RUNN, restingU, WALKN] })
      await drain()
      return { resting: restingU, sleep: uriOf('Sleep'), body }
    }
    const bodyKept = (world) => ({ ...areaKept(world.body), partOnHost: !!hostFolderPart(world.body.rkey) })
    // R2: Body deleted where its part may be written (its delete queued with
    // the folder's), the folder delete refused for good, the reload after it
    // reading the folder while its part read fails; Sleep then added.
    let body = await bodyWorld()
    SW.r2world = { resting: body.resting, sleep: body.sleep }
    pds.fail = { [TC.folder]: 400 }
    pds.failFolderParts = true
    await store.deleteFolder(areaOf(body.body.uri))
    await drain()
    await settle()
    pds.fail = {}
    pds.failFolderParts = false
    SW.r2after = { back: !!areaOf(body.body.uri), gate: areaOf(body.body.uri) ? store.areaGateFor(areaOf(body.body.uri)) : null }
    await store.toggleFolderMember(areaOf(body.body.uri), body.sleep)
    await drain()
    await reload()
    SW.r2 = bodyKept(body)
    // R3: a new row (Heart rate and Weight private) and a second row queued
    // offline; the first's entry put refused for good, its part op dropped;
    // while the second's put is out (the reload not run yet) the first's
    // note is edited, its part as the store holds it.
    begin()
    await signIn()
    await withWeight()
    net.onLine = false
    const r3a = (await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }, { key: 'wt', value: 70 }], date: '2026-10-03' })).rkey
    await pause()
    const r3b = (await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 20 }], date: '2026-10-04' })).rkey
    let r3edited = false
    pds.onPut = async (a) => {
      if (r3edited || a.collection !== TC.entry) return
      if (a.rkey === r3a) throw xrpcError(400, 'InvalidRecord')
      if (a.rkey !== r3b) return
      r3edited = true
      SW.r3mid = { joined: rowOf(RIDE, r3a)?.part != null, left: keysOf(r3a) }
      await edit(r3a, { note: 'windy' })
    }
    await drain()
    pds.onPut = null
    await drain()
    await reload()
    SW.r3 = { note: hostEntry(r3a)?.note || null, hr: keptOf(r3a), wt: keptOf(r3a, 'wt') }
    // R4: on the host {Distance} and its part {Heart rate 150, Weight 70};
    // offline, Heart rate cleared (the part a put of {Weight 70}, held here);
    // relaunched online while the spaces are still checked (or got no
    // answer), the clear refused: it may have landed (this page didn't queue
    // it), so the part sent is the merge. The row deleted and the delete
    // undone before the parts are read.
    for (const [name, sp] of [['checking', CHECKING], ['noAnswer', NO_ANSWER]]) {
      begin()
      await signIn()
      await withWeight()
      net.onLine = false
      rk = (await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }, { key: 'wt', value: 70 }], date: '2026-10-03' })).rkey
      await drain()
      net.onLine = false
      await store.editRow(trackerOf(RIDE), rowOf(RIDE, rk), { fields: [{ key: 'km', value: 10 }, { key: 'wt', value: 70 }] })
      pds.fail = { [TC.entry]: 400 }
      await signIn(sp)
      await drain()
      pds.fail = {}
      const back = rowOf(RIDE, rk)
      SW[`r4_${name}_reads`] = hrOf(back)
      await store.deleteRow(trackerOf(RIDE), back)
      await store.restoreEntry(trackerOf(RIDE), back)
      await drain()
      globalThis.__checkSpaces = READY
      await reload()
      await reload()
      SW[`r4_${name}`] = { hr: keptOf(rk), wt: keptOf(rk, 'wt') }
    }
    // R5 (fz2 seed 4128): on the host {Distance} and its part {Heart rate
    // 150, Weight 70}. Heart rate edited to 160 (the part a put of {160,
    // 70}), Weight turned Public and the row edited (its entry now carries
    // Weight 70, its part a put of {Heart rate 160}); that entry put refused
    // for good, so the part op is dropped and the host keeps {150, 70}; the
    // reload's part read fails (a 502). Then the row edited: a note, or
    // Weight turned private again first. The refused write's part (no
    // Weight: that write had moved it into its entry) is never joined to the
    // host's entry, nor put over the host's part. `relaunch`: the tab closes
    // while the pass is still out (a second row's put unanswered), before
    // the reload; relaunched from the snapshot, the part read failing,
    // Heart rate typed (170).
    const wtVisibility = (v) => {
      const t = trackerOf(RIDE)
      return store.updateTracker(t, { fields: t.value.fields.map((f) => (f.key === 'wt' ? { ...f, visibility: v } : f)) })
    }
    for (const mode of ['note', 'flip', 'relaunch']) {
      begin()
      await signIn()
      await withWeight()
      rk = (await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }, { key: 'wt', value: 70 }], date: '2026-10-03' })).rkey
      await drain()
      net.onLine = false
      await store.editRow(trackerOf(RIDE), rowOf(RIDE, rk), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 160 }, { key: 'wt', value: 70 }] })
      await wtVisibility('public')
      await edit(rk, { note: 'flipped' })
      SW[`r5_${mode}_queued`] = { entry: ops.get(entryKeyOf(rk))?.record?.fields?.map((f) => f.key) || null, part: ops.get(partKeyOf(rk))?.record?.fields?.map((f) => f.key) || null }
      pds.fail = { [TC.entry]: 400 }
      pds.failParts = true
      if (mode === 'relaunch') {
        await pause()
        const second = (await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 20 }], date: '2026-10-04' })).rkey
        let out = false
        pds.onPut = async (a) => {
          if (a.rkey !== second || out) return
          out = true
          pds.fail = {}
          await new Promise(() => {}) // never answered: the tab closes
        }
        net.onLine = true
        store.flush()
        await until(() => out)
        await signIn(READY)
        pds.onPut = null
      } else {
        await drain()
        await settle()
      }
      pds.fail = {}
      const back = rowOf(RIDE, rk)
      SW[`r5_${mode}_after`] = { partsAt: S().partsAt != null, joined: back?.part != null, keys: (back?.value?.fields || []).map((f) => f.key).sort() }
      if (mode === 'flip') await wtVisibility('private')
      if (mode === 'relaunch') await store.editRow(trackerOf(RIDE), back, { fields: [...back.value.fields.filter((f) => f.key !== 'hr'), { key: 'hr', value: 170 }], note: 'windy' })
      else await edit(rk, { note: 'windy' })
      await drain()
      pds.failParts = false
      await reload()
      SW[`r5_${mode}`] = { note: hostEntry(rk)?.note || null, hr: keptOf(rk), wt: keptOf(rk, 'wt') }
    }
    // R6: R5's refusal while a load is in flight. The load's reads came back
    // before the decision (the part read failing, so it holds the parts as
    // the store had them: the refused write's {Heart rate 160}) and it lands
    // after it (its outbox read slow, as IndexedDB's can be). Then a note
    // edited.
    begin()
    await signIn()
    await withWeight()
    rk = (await store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }, { key: 'wt', value: 70 }], date: '2026-10-03' })).rkey
    await drain()
    net.onLine = false
    await store.editRow(trackerOf(RIDE), rowOf(RIDE, rk), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 160 }, { key: 'wt', value: 70 }] })
    await wtVisibility('public')
    await edit(rk, { note: 'flipped' })
    net.onLine = true
    pds.failParts = true
    let r6during = null
    globalThis.__onGetOps = async () => {
      globalThis.__onGetOps = null
      r6during = S().entryParts.find((p) => p.rkey === rk)?.value?.fields?.map((f) => f.key) || null
      pds.fail = { [TC.entry]: 400 }
      await store.flush()
      pds.fail = {}
    }
    await store.load()
    await settle()
    globalThis.__onGetOps = null
    const r6back = rowOf(RIDE, rk)
    SW.r6_after = { during: r6during, partsAt: S().partsAt != null, joined: r6back?.part != null, keys: (r6back?.value?.fields || []).map((f) => f.key).sort() }
    await edit(rk, { note: 'windy' })
    await drain()
    pds.failParts = false
    await reload()
    SW.r6 = { note: hostEntry(rk)?.note || null, hr: keptOf(rk), wt: keptOf(rk, 'wt') }
    // U1: signed out and in (no snapshot) while the spaces are still checked
    // (or got no answer), so Body's part isn't held; Body deleted (no part
    // delete queued), then a whole load reading the parts, then the Undo.
    for (const [name, sp] of [['checking', CHECKING], ['noAnswer', NO_ANSWER]]) {
      body = await bodyWorld()
      mem.clear()
      await signIn(sp)
      SW[`u1_${name}_gate`] = store.areaGateFor(areaOf(body.body.uri))
      const snap = await store.deleteFolder(areaOf(body.body.uri))
      await drain()
      globalThis.__checkSpaces = READY
      await reload()
      SW[`u1_${name}_swept`] = { folder: !!hostFolder(body.body.rkey), partOnHost: !!hostFolderPart(body.body.rkey) }
      await store.restoreArea(snap)
      await drain()
      await reload()
      SW[`u1_${name}`] = bodyKept(body)
    }
    // U2: relaunched (the snapshot kept, the part held from it) or signed
    // out and in, the spaces still checked; Body deleted (no part delete
    // queued), its delete failing (a 503); the spaces answer and a whole
    // load reads the parts; then the folder delete is refused for good.
    // `later`: the relaunch comes after the delete is queued, so this
    // session never deleted the area: only its queued delete keeps the part.
    for (const mode of ['relaunch', 'signin', 'later']) {
      body = await bodyWorld()
      if (mode === 'signin') mem.clear()
      await signIn(CHECKING)
      pds.fail = { [TC.folder]: 503 }
      await store.deleteFolder(areaOf(body.body.uri))
      await drain()
      if (mode === 'later') await signIn(READY)
      else {
        globalThis.__checkSpaces = READY
        await store.load()
        await settle()
      }
      SW[`u2_${mode}_queued`] = [...ops.values()].filter((o) => o.rkey === body.body.rkey).map((o) => `${o.type} ${o.collection}`).sort()
      pds.fail = { [TC.folder]: 400 }
      await drain()
      await settle()
      await drain()
      pds.fail = {}
      await reload()
      SW[`u2_${mode}`] = bodyKept(body)
    }
  } catch (e) {
    SW.threw = e?.stack || String(e)
  } finally {
    globalThis.__onGetOp = null
    globalThis.__onDeleteOpIf = null
    globalThis.__onAddOps = null
    store.resetTrackers()
    globalThis.__checkSpaces = undefined
    for (const [k, d] of Object.entries(saved)) {
      if (d) Object.defineProperty(globalThis, k, d)
      else delete globalThis[k]
    }
  }
}

// A second world, whose fake PDS applies what it is sent (so a reload reads
// it back): Ride (Distance public, Heart rate private, a goal on Heart rate),
// a project linked to it, a space tracker (Resting), and parts for r1 and r2,
// r9 (its entry gone, its tracker here) and g1 (its tracker gone). r3 was
// logged while Heart rate was public; r4 and r5 hold no Heart rate at all.
async function runPartCases(store) {
  const PROJ = `at://${ME}/${TC.project}/p1`
  const GONE = `at://${ME}/${TC.dataset}/gone`
  const SECRET = `${PERS}/${ME}/${TC.dataset}/secret`
  const READY = { status: 'ready', supported: true, reason: null, personal: PERS, groups: [] }
  const OFF = { status: 'unsupported', supported: false, reason: 'pds', personal: null, groups: [] }
  const LEAK = 'A change that would have made private space data public wasn’t saved.'
  const rideRec = {
    $type: TC.dataset,
    name: 'Ride',
    inputMethod: 'form',
    visibility: 'public',
    fields: [
      { key: 'km', label: 'Distance', type: 'number' },
      { key: 'hr', label: 'Heart rate', type: 'number', visibility: 'private' },
    ],
    goal: { type: 'reach', basis: 'field', key: 'hr', aggregation: 'mean', direction: 'decrease', targetValue: 140 },
    createdAt: T0,
    updatedAt: T0,
  }
  const secretRec = { $type: TC.dataset, name: 'Resting', inputMethod: 'form', visibility: 'unlisted', fields: [{ key: 'bpm', label: 'Resting', type: 'number' }], createdAt: T0, updatedAt: T0 }
  const projRec = { $type: TC.project, name: 'Base', milestones: [{ id: 'm1', title: 'Easy', trackerUri: RIDE }], createdAt: T0 }
  const entry = (fields, d) => ({ $type: TC.entry, tracker: RIDE, trackerKind: 'dataset', date: d, fields, visibility: 'public', createdAt: `${d}T08:00:00.000Z` })
  const pub = {
    [TC.dataset]: [['ride', rideRec]],
    [TC.project]: [['p1', projRec]],
    [TC.entry]: [
      ['r1', entry([{ key: 'km', value: 10 }], '2026-10-01')],
      ['r2', entry([{ key: 'km', value: 12 }], '2026-10-02')],
      ['r3', entry([{ key: 'km', value: 8 }, { key: 'hr', value: 120 }], '2026-10-03')],
      ['r4', entry([{ key: 'km', value: 70 }], '2026-10-04')],
      ['r5', entry([{ key: 'km', value: 50 }], '2026-10-05')],
    ],
  }
  const spaces = {
    [PERS]: {
      [TC.dataset]: [['secret', secretRec]],
      [TC.entryPart]: [
        ['r1', partRec('r1', [{ key: 'hr', value: 150 }])],
        ['r2', partRec('r2', [{ key: 'hr', value: 160 }])],
        ['r9', partRec('r9', [{ key: 'hr', value: 98 }])],
        ['g1', partRec('g1', [{ key: 'hr', value: 99 }], GONE)],
      ],
    },
  }
  const pds = { failParts: false, failOnce: new Set(), failPublic: null, writes: [] }
  const notFound = async () => {
    throw Object.assign(new Error('RecordNotFound'), { status: 400, code: 'RecordNotFound' })
  }
  const upsert = (list, rkey, value) => {
    const i = list.findIndex(([k]) => k === rkey)
    if (i >= 0) list[i] = [rkey, value]
    else list.push([rkey, value])
  }
  const agent = {
    com: {
      atproto: {
        repo: {
          listRecords: async ({ collection }) => {
            if (pds.failPublic === collection) throw xrpcError(502, 'Bad gateway')
            return { data: { records: (pub[collection] || []).map(([rkey, value]) => ({ uri: `at://${ME}/${collection}/${rkey}`, cid: `c-${rkey}`, value })) } }
          },
          getRecord: async ({ collection, rkey }) => {
            const hit = (pub[collection] || []).find(([k]) => k === rkey)
            return hit ? { data: { uri: `at://${ME}/${collection}/${rkey}`, cid: `c-${rkey}`, value: hit[1] } } : notFound()
          },
          describeRepo: async () => ({ data: { collections: [] } }),
          putRecord: async (a) => (pds.writes.push({ kind: 'put', space: null, ...a }), upsert((pub[a.collection] ||= []), a.rkey, a.record), { data: {} }),
          createRecord: async (a) => (pds.writes.push({ kind: 'put', space: null, ...a }), { data: {} }),
          deleteRecord: async (a) => (pds.writes.push({ kind: 'delete', space: null, ...a }), (pub[a.collection] = (pub[a.collection] || []).filter(([k]) => k !== a.rkey)), { data: {} }),
        },
        space: {
          listRecords: async ({ space, collection }) => {
            return listed(spaces[space], collection, (c, whole) => {
              if (pds.failParts && c === TC.entryPart) throw xrpcError(502, 'Bad gateway')
              const once = `${space}::${c}`
              if (whole ? pds.failOnce.has(once) : pds.failOnce.delete(once)) throw xrpcError(502, 'Bad gateway')
            })
          },
          putRecord: async (a) => {
            pds.writes.push({ kind: 'put', ...a })
            spaces[a.space] ||= {}
            upsert((spaces[a.space][a.collection] ||= []), a.rkey, a.record)
            return { data: {} }
          },
          deleteRecord: async (a) => {
            pds.writes.push({ kind: 'delete', ...a })
            if (spaces[a.space]?.[a.collection]) spaces[a.space][a.collection] = spaces[a.space][a.collection].filter(([k]) => k !== a.rkey)
            return { data: {} }
          },
          getRecord: notFound,
        },
      },
    },
  }

  const saved = {}
  for (const k of ['navigator', 'localStorage']) saved[k] = Object.getOwnPropertyDescriptor(globalThis, k)
  const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
  const net = { onLine: true }
  put('navigator', net)
  const mem = new Map()
  put('localStorage', { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) })
  const ops = globalThis.__checkOps
  const toasts = globalThis.__checkToasts
  const tick = () => new Promise((r) => setTimeout(r, 20))
  const until = async (fn, ms = 3000) => {
    const t0 = Date.now()
    while (!fn()) {
      if (Date.now() - t0 > ms) return false
      await tick()
    }
    return true
  }
  const S = () => store.getTrackerState()
  const rowOf = (rkey) => (S().entriesByTracker[RIDE] || []).find((e) => e.rkey === rkey) || null
  const ride = () => S().trackers.find((t) => t.uri === RIDE)
  const snapRow = (rkey) => JSON.parse(mem.get(`tracker-cache-v2-${ME}`) || 'null')?.entriesByTracker?.[RIDE]?.find((e) => e.rkey === rkey) || null
  const partOps = () => [...ops.values()].filter((o) => o.collection === TC.entryPart).map((o) => [o.type, o.rkey, o.space])
  const signIn = async (sp = READY) => {
    globalThis.__checkSpaces = sp
    net.onLine = true
    store.resetTrackers()
    store.initTrackers(agent, ME, 'me.test')
    return until(() => S().settledAt)
  }
  const run = async (call) => {
    net.onLine = false
    toasts.length = 0
    ops.clear()
    const got = await call()
    const queued = [...ops.values()].map((o) => ({ type: o.type, collection: o.collection, rkey: o.rkey, space: o.space, ts: o.ts, record: o.record }))
    const said = toasts.map((t) => t.message)
    pds.writes.length = 0
    net.onLine = true
    await store.flush()
    const sent = [...pds.writes]
    net.onLine = false
    said.forEach(keep)
    return { got, queued, sent, said }
  }
  const fieldsOf = (o) => o?.record?.fields || null

  try {
    // ---- the sweep: a part whose tracker is gone (finding 3)
    pds.failPublic = TC.dataset
    ops.clear()
    await signIn()
    await tick()
    Q.sweepPartial = partOps()
    pds.failPublic = null
    pds.failParts = true
    ops.clear()
    await signIn()
    await tick()
    Q.sweepUnread = partOps()
    pds.failParts = false
    ops.clear()
    pds.writes.length = 0
    await signIn()
    // g1's delete is queued with the load, and may be sent already (its flush
    // comes 200 ms later); r9 (its entry gone) is kept.
    const partDeletes = () => [...partOps(), ...pds.writes.filter((w) => w.collection === TC.entryPart).map((w) => [w.kind, w.rkey, w.space])]
    await until(() => partDeletes().length >= 1, 400)
    Q.sweepFirst = { deletes: partDeletes(), held: S().entryParts.map((p) => p.rkey).sort() }
    await store.load()
    await until(() => partDeletes().length >= 1, 1000)
    await tick()
    Q.sweepWhole = partDeletes()
    Q.sweepHeld = S().entryParts.map((p) => p.rkey).sort()
    net.onLine = true
    await store.flush()
    Q.sweepLeft = (spaces[PERS][TC.entryPart] || []).map(([k]) => k).sort()

    // ---- a row's part is queued after its entry
    await signIn()
    Q.order = await run(() => store.addRow(ride(), { fields: [{ key: 'km', value: 1 }, { key: 'hr', value: 141 }], date: '2026-10-06' }))
    // …and is still sent after it when an edit or a visibility flip
    // re-queues the entry and leaves the private values as they were:
    // logged offline, then edited and flipped before anything drains. The
    // part's op is left as it was (older than the entry's now): the drain
    // puts it after the entry (drainOrder).
    {
      net.onLine = false
      ops.clear()
      await store.addRow(ride(), { fields: [{ key: 'km', value: 2 }, { key: 'hr', value: 142 }], date: '2026-10-07' })
      const fresh = (S().entriesByTracker[RIDE] || []).find((e) => (e.value?.fields || []).some((f) => f.key === 'hr' && f.value === 142))
      const partOf = () => [...ops.values()].find((o) => o.collection === TC.entryPart && o.rkey === fresh?.rkey)
      const entryOf = () => [...ops.values()].find((o) => o.collection === TC.entry && o.rkey === fresh?.rkey)
      const partId = partOf()?.id
      const kept = () => ({ same: partOf()?.id === partId, older: (partOf()?.ts || 0) < (entryOf()?.ts || 0) })
      await new Promise((r) => setTimeout(r, 5))
      await store.editRow(ride(), fresh, { fields: [{ key: 'km', value: 3 }, { key: 'hr', value: 142 }], note: 'windy' })
      Q.orderAfterEdit = kept()
      await new Promise((r) => setTimeout(r, 5))
      await store.setEntryVisibility(ride(), rowOf(fresh?.rkey), 'public')
      Q.orderAfterFlip = kept()
      pds.writes.length = 0
      net.onLine = true
      await store.flush()
      Q.orderSent = pds.writes.filter((w) => w.rkey === fresh?.rkey).map((w) => w.collection)
      Q.orderPartKept = (spaces[PERS][TC.entryPart] || []).some(([k, v]) => k === fresh?.rkey && (v?.fields || []).some((f) => f.key === 'hr' && f.value === 142))
      // Leave the shared world as it was for the cases after this one.
      await store.deleteRow(ride(), rowOf(fresh?.rkey))
      await store.flush()
      net.onLine = false
    }

    // ---- an edit that can't keep a typed private value says so (a new
    // device: no snapshot, so no joined row stands in for the parts)
    pds.failParts = true
    mem.clear()
    await signIn()
    Q.typedUnread = await run(() => store.editRow(ride(), rowOf('r3'), { fields: [{ key: 'km', value: 9 }, { key: 'hr', value: 999 }] }))
    Q.heldBack = await run(() => store.editRow(ride(), rowOf('r3'), { fields: [{ key: 'km', value: 10 }, { key: 'hr', value: 120 }] }))
    Q.leftOut = await run(() => store.editRow(ride(), rowOf('r3'), { fields: [{ key: 'km', value: 11 }] }))
    // ---- a linked step whose goal reads a private column waits
    Q.stepUnread = store.projectMilestoneStatus(S().trackers.find((t) => t.uri === PROJ))[0]
    Q.partsUnread = store.getPartsState()
    pds.failParts = false
    await signIn(OFF)
    Q.typedOff = await run(() => store.editRow(ride(), rowOf('r2'), { fields: [{ key: 'km', value: 13 }, { key: 'hr', value: 170 }] }))
    Q.stepOff = store.projectMilestoneStatus(S().trackers.find((t) => t.uri === PROJ))[0]
    Q.partsOff = store.getPartsState()
    await signIn()
    Q.typedRead = await run(() => store.editRow(ride(), rowOf('r2'), { fields: [{ key: 'km', value: 13 }, { key: 'hr', value: 171 }] }))
    Q.stepRead = store.projectMilestoneStatus(S().trackers.find((t) => t.uri === PROJ))[0]
    Q.partsStable = store.getPartsState() === store.getPartsState()

    // ---- a part read that keeps failing never accepts a one-off tracker failure (finding 4)
    pds.failParts = true
    await signIn()
    for (let i = 0; i < 4; i++) await store.refresh()
    Q.streakBefore = { secret: S().trackers.some((t) => t.uri === SECRET), loadedAt: S().loadedAt }
    await new Promise((r) => setTimeout(r, 5))
    pds.failOnce.add(`${PERS}::${TC.dataset}`)
    await store.refresh()
    Q.streakAfter = { secret: S().trackers.some((t) => t.uri === SECRET), loadedAt: S().loadedAt }
    pds.failParts = false

    // ---- spaces off: a write from a stale copy is refused before anything changes
    await signIn(OFF)
    const legacy = { ...pub[TC.entry].find(([k]) => k === 'r4')[1] }
    const withHr = [{ key: 'km', value: 70 }, { key: 'hr', value: 120 }]
    const stale = { rkey: 'r4', value: { ...legacy, fields: withHr }, part: { rkey: 'r4', space: null, value: { fields: [] }, entryFields: withHr } }
    const storeBefore = JSON.stringify(rowOf('r4'))
    const snapBefore = JSON.stringify(snapRow('r4'))
    Q.staleEdit = await run(() => store.editRow(ride(), stale, { fields: [{ key: 'km', value: 71 }, { key: 'hr', value: 120 }] }))
    Q.staleEditKept = [JSON.stringify(rowOf('r4')) === storeBefore, JSON.stringify(snapRow('r4')) === snapBefore]
    Q.staleVis = await run(() => store.setEntryVisibility(ride(), stale, 'unlisted'))
    Q.staleVisKept = JSON.stringify(rowOf('r4')) === storeBefore
    // A bare copy carrying Heart rate the store's row doesn't hold: no refusal, and no Heart rate.
    const bare = { rkey: 'r4', value: { ...legacy, fields: withHr } }
    Q.bareEdit = await run(() => store.editRow(ride(), bare, { fields: [{ key: 'km', value: 72 }, { key: 'hr', value: 120 }] }))

    // ---- a check-in's revert: delete the edited row, put back the one before
    await signIn()
    const before5 = rowOf('r5')
    await run(() => store.editRow(ride(), before5, { fields: [{ key: 'km', value: 55 }, { key: 'hr', value: 160 }] }))
    Q.revertAdded = { edited: !!rowOf('r5')?.part }
    Q.revert = await run(async () => {
      await store.deleteRow(ride(), rowOf('r5'))
      return store.restoreEntry(ride(), before5)
    })
    Q.revertRow = rowOf('r5')
    Q.revertBefore = before5
    // A revert to a version whose Heart rate was public, after an edit moved it to the part.
    const before3 = rowOf('r3')
    Q.legacyBefore = { fields: before3?.value?.fields, part: !!before3?.part }
    await run(() => store.editRow(ride(), before3, { fields: [{ key: 'km', value: 75 }, { key: 'hr', value: 120 }] }))
    Q.legacyRevert = await run(async () => {
      await store.deleteRow(ride(), rowOf('r3'))
      return store.restoreEntry(ride(), before3)
    })
    Q.legacyRow = rowOf('r3')
    Q.LEAK = LEAK
  } catch (e) {
    Q.threw = e?.stack || String(e)
  } finally {
    store.resetTrackers()
    globalThis.__checkSpaces = undefined
    for (const [k, d] of Object.entries(saved)) {
      if (d) Object.defineProperty(globalThis, k, d)
      else delete globalThis[k]
    }
  }
}

async function runStoreCases(store) {
  const LIFT = `at://${ME}/${TC.dataset}/lift`
  const SECRET = `${PERS}/${ME}/${TC.dataset}/secret`
  const READY = { status: 'ready', supported: true, reason: null, personal: PERS, groups: [] }
  const OFF = { status: 'unsupported', supported: false, reason: 'pds', personal: null, groups: [] }
  const rideRec = {
    $type: TC.dataset,
    name: 'Ride',
    inputMethod: 'form',
    visibility: 'public',
    fields: [
      { key: 'km', label: 'Distance', type: 'number' },
      { key: 'hr', label: 'Heart rate', type: 'number', visibility: 'private' },
      { key: 'kcal', label: 'Calories', type: 'number', visibility: 'unlisted' },
    ],
    createdAt: T0,
    updatedAt: T0,
  }
  const liftRec = { $type: TC.dataset, name: 'Lift', inputMethod: 'form', visibility: 'public', fields: [{ key: 'reps', label: 'Reps', type: 'number' }], createdAt: T0, updatedAt: T0 }
  // A legacy record in the space: a column there is private already, and never splits.
  const secretRec = { $type: TC.dataset, name: 'Resting', inputMethod: 'form', visibility: 'unlisted', fields: [{ key: 'hr', label: 'Heart rate', type: 'number', visibility: 'private' }], createdAt: T0, updatedAt: T0 }
  const row = (tracker, fields, createdAt) => ({ $type: TC.entry, tracker, trackerKind: 'dataset', date: createdAt.slice(0, 10), fields, visibility: 'public', createdAt })
  const pub = {
    [TC.dataset]: [
      ['ride', rideRec],
      ['lift', liftRec],
    ],
    [TC.entry]: [
      ['r1', row(RIDE, [{ key: 'km', value: 100 }, { key: 'kcal', value: 300 }], '2026-10-01T08:00:00.000Z')],
      ['r2', row(RIDE, [{ key: 'km', value: 50 }], '2026-10-02T08:00:00.000Z')],
      // Written before Heart rate turned private: its value is in the public entry.
      ['r3', row(RIDE, [{ key: 'km', value: 70 }, { key: 'hr', value: 120 }], '2026-10-02T10:00:00.000Z')],
      ['l1', row(LIFT, [{ key: 'reps', value: 5 }], '2026-10-02T09:00:00.000Z')],
    ],
  }
  const spaceRecs = {
    [PERS]: {
      [TC.dataset]: [['secret', secretRec]],
      [TC.entryPart]: [
        ['r1', partRec('r1', [{ key: 'hr', value: 150 }])],
        ['r9', partRec('r9', [{ key: 'hr', value: 99 }])],
      ],
    },
  }
  // `failGet`: an entry read fails (a 502), so the sweep can't confirm an
  // orphan's entry gone and keeps its part.
  const pds = { failParts: false, failGet: false, writes: [] }
  const notFound = async () => {
    throw Object.assign(new Error('RecordNotFound'), { status: 400, code: 'RecordNotFound' })
  }
  const wrote = (kind, space) => async (a) => (pds.writes.push({ kind, space, ...a }), { data: {} })
  const agent = {
    com: {
      atproto: {
        repo: {
          listRecords: async ({ collection }) => ({ data: { records: (pub[collection] || []).map(([rkey, value]) => ({ uri: `at://${ME}/${collection}/${rkey}`, cid: `c-${rkey}`, value })) } }),
          getRecord: async ({ collection }) => {
            if (pds.failGet && collection === TC.entry) throw xrpcError(502, 'Bad gateway')
            return notFound()
          },
          describeRepo: async () => ({ data: { collections: [] } }),
          putRecord: wrote('put', null),
          createRecord: wrote('put', null),
          deleteRecord: wrote('delete', null),
        },
        space: {
          listRecords: async ({ space, collection }) => {
            return listed(spaceRecs[space], collection, (c) => {
              if (pds.failParts && c === TC.entryPart) throw xrpcError(502, 'Bad gateway')
            })
          },
          putRecord: async (a) => (pds.writes.push({ kind: 'put', ...a }), { data: {} }),
          deleteRecord: async (a) => (pds.writes.push({ kind: 'delete', ...a }), { data: {} }),
        },
      },
    },
  }

  const saved = {}
  for (const k of ['navigator', 'localStorage']) saved[k] = Object.getOwnPropertyDescriptor(globalThis, k)
  const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
  const net = { onLine: true }
  put('navigator', net)
  const mem = new Map()
  put('localStorage', { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) })
  const ops = globalThis.__checkOps
  const toasts = globalThis.__checkToasts
  const tick = () => new Promise((r) => setTimeout(r, 20))
  const until = async (fn, ms = 3000) => {
    const t0 = Date.now()
    while (!fn()) {
      if (Date.now() - t0 > ms) return false
      await tick()
    }
    return true
  }
  const S = () => store.getTrackerState()
  const rowsOf = (uri) => S().entriesByTracker[uri] || []
  const rowOf = (uri, rkey) => rowsOf(uri).find((e) => e.rkey === rkey) || null
  const trackerOf = (uri) => S().trackers.find((t) => t.uri === uri)
  const partKey = (rkey) => `${ME}::${PERS}::${TC.entryPart}::${rkey}`
  const signIn = async (spaces = READY) => {
    globalThis.__checkSpaces = spaces
    net.onLine = true
    store.resetTrackers()
    store.initTrackers(agent, ME, 'me.test')
    return until(() => S().settledAt)
  }
  // One call offline (its ops stay queued, to read), then drained online to
  // the fake PDS (what was sent): { got, queued, sent, said }.
  const run = async (call) => {
    net.onLine = false
    toasts.length = 0
    ops.clear()
    const got = await call()
    const queued = [...ops.values()].map((o) => ({ key: o.key, type: o.type, collection: o.collection, rkey: o.rkey, space: o.space, record: o.record }))
    const said = toasts.map((t) => t.message)
    pds.writes.length = 0
    net.onLine = true
    await store.flush()
    const sent = [...pds.writes]
    net.onLine = false
    said.forEach(keep)
    return { got, queued, sent, said }
  }
  const fieldsOf = (op) => (op?.record?.fields || []).map((f) => f.key)

  try {
    // ---- a load: joined by rkey; the orphan r9 (its entry gone, its
    // tracker here) kept and joined to nothing, never deleted
    P.signedOut = store.privatePartSpace()
    ops.clear()
    pds.writes.length = 0
    P.loaded = await signIn()
    await new Promise((r) => setTimeout(r, 300))
    P.swept = [
      ...[...ops.values()].filter((o) => o.collection === TC.entryPart).map((o) => [o.type, o.rkey, o.space]),
      ...pds.writes.filter((w) => w.collection === TC.entryPart).map((w) => [w.kind, w.rkey, w.space]),
    ]
    P.dest = store.privatePartSpace()
    P.r1 = rowOf(RIDE, 'r1')
    P.r2 = rowOf(RIDE, 'r2')
    P.l1 = rowOf(LIFT, 'l1')
    P.rows = rowsOf(RIDE).map((e) => e.rkey)
    P.parts = S().entryParts.map((p) => [p.rkey, p.space])
    P.partsAt = S().partsAt
    P.cache = JSON.parse(mem.get(`tracker-cache-v2-${ME}`) || 'null')

    // A failed part read holds the parts, and the load still lands whole.
    const loadedAt = S().loadedAt
    await new Promise((r) => setTimeout(r, 5))
    pds.failParts = true
    await store.refresh()
    P.held = { parts: S().entryParts.map((p) => p.rkey), joined: !!rowOf(RIDE, 'r1')?.part, partsAt: S().partsAt, moved: S().loadedAt > loadedAt }
    pds.failParts = false
    await store.refresh()

    // A cold start paints the snapshot's joined rows; `partsAt` waits.
    net.onLine = false
    store.resetTrackers()
    store.initTrackers(agent, ME, 'me.test')
    P.cold = { joined: rowOf(RIDE, 'r1')?.value?.fields?.map((f) => f.key), parts: S().entryParts.length, partsAt: S().partsAt }
    P.loaded2 = await signIn()

    const ride = trackerOf(RIDE)
    const lift = trackerOf(LIFT)
    const secret = trackerOf(SECRET)
    P.found = [!!ride, !!lift, !!secret]

    // ---- writes
    P.add = await run(() => store.addRow(ride, { fields: [{ key: 'km', value: 120 }, { key: 'hr', value: 160 }, { key: 'kcal', value: 410 }], date: '2026-10-03' }))
    P.addRow = rowOf(RIDE, P.add.got?.rkey)
    P.addListed = S().entryParts.some((p) => p.rkey === P.add.got?.rkey && p.space === PERS)

    const liftFields = [{ key: 'reps', value: 8 }]
    P.lift = await run(() => store.addRow(lift, { fields: liftFields, date: '2026-10-03' }))
    P.liftFields = liftFields
    P.liftRow = rowOf(LIFT, P.lift.got?.rkey)

    P.note = await run(() => store.editRow(ride, rowOf(RIDE, 'r1'), { note: 'Windy' }))
    P.noteRow = rowOf(RIDE, 'r1')
    P.change = await run(() => store.editRow(ride, rowOf(RIDE, 'r1'), { fields: [{ key: 'km', value: 100 }, { key: 'hr', value: 155 }, { key: 'kcal', value: 300 }] }))
    P.same = await run(() => store.editRow(ride, rowOf(RIDE, 'r1'), { fields: [{ key: 'km', value: 101 }, { key: 'hr', value: 155 }, { key: 'kcal', value: 300 }] }))
    // A copy of the joined row with its part key dropped (a careless caller):
    // the store's own row decides.
    const { part: _p, ...bare } = rowOf(RIDE, 'r1')
    P.bare = await run(() => store.editRow(ride, bare, { note: 'Still windy' }))
    P.none = await run(() => store.editRow(ride, rowOf(RIDE, 'r1'), { fields: [{ key: 'km', value: 100 }, { key: 'kcal', value: 300 }] }))
    P.noneRow = rowOf(RIDE, 'r1')
    P.noneListed = S().entryParts.some((p) => p.rkey === 'r1')
    P.fresh = await run(() => store.editRow(ride, rowOf(RIDE, 'r2'), { fields: [{ key: 'km', value: 50 }, { key: 'hr', value: 140 }] }))
    P.freshRow = rowOf(RIDE, 'r2')
    P.legacy = await run(() => store.editRow(ride, rowOf(RIDE, 'r3'), { fields: [{ key: 'km', value: 71 }, { key: 'hr', value: 121 }] }))

    const added = rowOf(RIDE, P.add.got?.rkey)
    P.vis = await run(() => store.setEntryVisibility(ride, added, 'unlisted'))
    P.visRow = rowOf(RIDE, added.rkey)
    const shown = rowOf(RIDE, added.rkey)
    P.del = await run(() => store.deleteRow(ride, shown))
    P.restore = await run(() => store.restoreEntry(ride, shown))
    P.restoreRow = rowOf(RIDE, added.rkey)
    P.restoreListed = S().entryParts.some((p) => p.rkey === added.rkey)

    // A part restored anywhere but the personal space is refused at enqueue.
    const another = await store.addRow(ride, { fields: [{ key: 'km', value: 7 }, { key: 'hr', value: 140 }] })
    await run(() => Promise.resolve())
    const anotherRow = rowOf(RIDE, another.rkey)
    await run(() => store.deleteRow(ride, anotherRow))
    P.stray = await run(() => store.restoreEntry(ride, { ...anotherRow, part: { ...anotherRow.part, uri: undefined, space: null } }))

    P.space = await run(() => store.addRow(secret, { fields: [{ key: 'hr', value: 61 }], date: '2026-10-03' }))

    // An op queued without a space by a writer that forgot: the drain drops it.
    net.onLine = false
    toasts.length = 0
    ops.clear()
    ops.set(`${ME}::${TC.entryPart}::zz`, { key: `${ME}::${TC.entryPart}::zz`, id: 'stray-1', did: ME, type: 'put', collection: TC.entryPart, rkey: 'zz', record: partRec('zz', [{ key: 'hr', value: 1 }]), space: null, ts: Date.now() })
    pds.writes.length = 0
    net.onLine = true
    await store.flush()
    await until(() => S().settledAt)
    P.drained = { sent: pds.writes.filter((w) => w.collection === TC.entryPart).length, said: toasts.map((t) => t.message), left: ops.size }

    // ---- deleting a tracker: its parts, the orphan included (a part whose
    // entry is gone is kept, so deleting its tracker is what removes it)
    pds.failGet = true
    await signIn()
    P.orphanKept = S().entryParts.some((p) => p.rkey === 'r9')
    P.delTracker = await run(() => store.deleteTracker(trackerOf(RIDE)))
    P.delTrackerParts = S().entryParts.filter((p) => p.value?.tracker === RIDE).length
    pds.failGet = false

    // ---- the parts not read this session: nothing private moves. The host
    // holds r2's part (P.fresh put it there), which this device can't see.
    spaceRecs[PERS][TC.entryPart].push(['r2', partRec('r2', [{ key: 'hr', value: 140 }])])
    pds.failParts = true
    mem.clear()
    P.unknownLoaded = await signIn()
    P.unknown = { partsAt: S().partsAt, joined: !!rowOf(RIDE, 'r1')?.part }
    P.unknownEdit = await run(() => store.editRow(trackerOf(RIDE), rowOf(RIDE, 'r2'), { fields: [{ key: 'km', value: 51 }, { key: 'hr', value: 170 }] }))
    const keptR2 = rowOf(RIDE, 'r2')
    P.unknownDel = await run(() => store.deleteRow(trackerOf(RIDE), keptR2))
    P.unknownLegacy = await run(() => store.editRow(trackerOf(RIDE), rowOf(RIDE, 'r3'), { fields: [{ key: 'km', value: 72 }, { key: 'hr', value: 999 }] }))
    pds.failParts = false
    // Undo, then a whole load: r2's part, never deleted, is joined again.
    P.unknownRestore = await run(() => store.restoreEntry(trackerOf(RIDE), keptR2))
    net.onLine = true
    await store.refresh()
    await until(() => !!rowOf(RIDE, 'r2')?.part, 1000)
    P.unknownBack = { partsAt: S().partsAt != null, part: !!rowOf(RIDE, 'r2')?.part, hr: rowOf(RIDE, 'r2')?.value?.fields?.find((f) => f.key === 'hr')?.value ?? null }

    // ---- spaces off on this device: no part, and a private value nowhere public
    mem.clear()
    P.offLoaded = await signIn(OFF)
    P.offDest = store.privatePartSpace()
    P.off = await run(() => store.addRow(trackerOf(RIDE), { fields: [{ key: 'km', value: 30 }, { key: 'hr', value: 165 }, { key: 'kcal', value: 200 }] }))
    P.offOnly = await run(() => store.addRow(trackerOf(RIDE), { fields: [{ key: 'hr', value: 166 }] }))
    P.otherPersonal = (() => {
      globalThis.__checkSpaces = { ...READY, personal: `at:space/did:plc:other/${SPACE_TYPES.personal}/self` }
      return store.privatePartSpace()
    })()
  } catch (e) {
    P.threw = e?.stack || String(e)
  } finally {
    store.resetTrackers()
    globalThis.__checkSpaces = undefined
    for (const [k, d] of Object.entries(saved)) {
      if (d) Object.defineProperty(globalThis, k, d)
      else delete globalThis[k]
    }
  }
  P.fieldsOf = fieldsOf
  P.partKey = partKey
}

async function runAreaCases(store) {
  const N = TC.number
  const RUN = `at://${ME}/${N}/run`
  const WALK = `at://${ME}/${N}/walk`
  const SWIM = `at://${ME}/${N}/swim`
  const BODY = `at://${ME}/${TC.folder}/body`
  const HOME = `at://${ME}/${TC.folder}/home`
  const RESTING = `${PERS}/${ME}/${N}/resting`
  const PULSE = `${PERS}/${ME}/${N}/pulse`
  const CREW = `${GRP}/${ME}/${N}/crew`
  const DESCRIPTOR = `${GRP}/${ME}/${TC.folder}/d1`
  const LEGACY = `at://${ME}/${TC.folder}/legacy`
  const MINE = `at://${ME}/${TC.challenge}/mine`
  const THEIRS = `at://did:plc:someoneelse/${TC.challenge}/theirs`
  const GONE = `at://${ME}/${N}/gone`
  const DASH = `at://${ME}/${TC.dashboard}/d1`
  const READY = { status: 'ready', supported: true, reason: null, personal: PERS, groups: [{ uri: GRP, authority: ME, skey: 'g1', mine: true }] }
  const OFF = { status: 'unsupported', supported: false, reason: 'pds', personal: null, groups: [] }
  const NOPERS = { status: 'ready', supported: true, reason: null, personal: null, groups: [] }
  const num = (name, visibility = 'public') => ({ $type: N, name, inputMethod: 'value', visibility, createdAt: T0, updatedAt: T0 })
  const folderRec = (name, members) => ({ $type: TC.folder, visibility: 'unlisted', members, name, createdAt: T0, updatedAt: T0 })
  let pub = {}
  let spaces = {}
  // `legacy`: a folder written before the leak rule, naming a personal-space
  // tracker itself. `challenges`: a challenge of yours (in Body, its part and
  // Home) and one of someone else's you joined (in Home). `odd`: Home holds a
  // tracker that is gone and a board, as a folder always could.
  const world = ({ orphan = false, legacy = false, challenges = false, odd = false } = {}) => {
    const bodyMembers = challenges ? [RUN, WALK, MINE] : [RUN, WALK]
    const homeMembers = challenges ? [SWIM, MINE, THEIRS] : odd ? [SWIM, GONE, DASH] : [SWIM]
    pub = {
      [N]: [
        ['run', num('Run')],
        ['walk', num('Walk')],
        ['swim', num('Swim')],
      ],
      [TC.folder]: [
        ['body', folderRec('Body', bodyMembers)],
        ['home', folderRec('Home', homeMembers)],
        ...(legacy ? [['legacy', folderRec('Old', [RUN, RESTING])]] : []),
      ],
      ...(challenges
        ? {
            [TC.challenge]: [['mine', { $type: TC.challenge, name: 'Mine', visibility: 'public', createdAt: T0, updatedAt: T0 }]],
            [TC.challengeParticipant]: [
              ['p1', { $type: TC.challengeParticipant, challenge: MINE, tracker: RUN, joinedAt: T0, createdAt: T0 }],
              ['p2', { $type: TC.challengeParticipant, challenge: THEIRS, tracker: SWIM, joinedAt: T0, createdAt: T0 }],
            ],
          }
        : {}),
    }
    spaces = {
      [PERS]: {
        [N]: [
          ['resting', num('Resting', 'unlisted')],
          ['pulse', num('Pulse', 'unlisted')],
        ],
        [TC.folderPart]: [['body', folderPartRec('body', challenges ? [RUN, RESTING, WALK, PULSE, MINE] : [RUN, RESTING, WALK, PULSE])], ...(orphan ? [['old', folderPartRec('old', [RESTING])]] : [])],
      },
      [GRP]: {
        [N]: [['crew', num('Crew km', 'unlisted')]],
        [TC.folder]: [['d1', { $type: TC.folder, name: 'Crew', members: [], visibility: 'unlisted', createdAt: T0, updatedAt: T0 }]],
      },
    }
  }
  const pds = { failFolderParts: false, failPublic: null, failOnce: new Set(), writes: [] }
  const notFound = async () => {
    throw Object.assign(new Error('RecordNotFound'), { status: 400, code: 'RecordNotFound' })
  }
  const upsert = (list, rkey, value) => {
    const i = list.findIndex(([k]) => k === rkey)
    if (i >= 0) list[i] = [rkey, value]
    else list.push([rkey, value])
  }
  const agent = {
    com: {
      atproto: {
        repo: {
          listRecords: async ({ collection }) => {
            if (pds.failPublic === collection) throw xrpcError(502, 'Bad gateway')
            return { data: { records: (pub[collection] || []).map(([rkey, value]) => ({ uri: `at://${ME}/${collection}/${rkey}`, cid: `c-${rkey}`, value })) } }
          },
          getRecord: notFound,
          describeRepo: async () => ({ data: { collections: [] } }),
          putRecord: async (a) => (pds.writes.push({ kind: 'put', space: null, ...a }), upsert((pub[a.collection] ||= []), a.rkey, a.record), { data: {} }),
          createRecord: async (a) => (pds.writes.push({ kind: 'put', space: null, ...a }), { data: {} }),
          deleteRecord: async (a) => (pds.writes.push({ kind: 'delete', space: null, ...a }), (pub[a.collection] = (pub[a.collection] || []).filter(([k]) => k !== a.rkey)), { data: {} }),
        },
        space: {
          listRecords: async ({ space, collection }) => {
            return listed(spaces[space], collection, (c, whole) => {
              if (pds.failFolderParts && c === TC.folderPart) throw xrpcError(502, 'Bad gateway')
              const once = `${space}::${c}`
              if (whole ? pds.failOnce.has(once) : pds.failOnce.delete(once)) throw xrpcError(502, 'Bad gateway')
            })
          },
          putRecord: async (a) => {
            pds.writes.push({ kind: 'put', ...a })
            spaces[a.space] ||= {}
            upsert((spaces[a.space][a.collection] ||= []), a.rkey, a.record)
            return { data: {} }
          },
          deleteRecord: async (a) => {
            pds.writes.push({ kind: 'delete', ...a })
            if (spaces[a.space]?.[a.collection]) spaces[a.space][a.collection] = spaces[a.space][a.collection].filter(([k]) => k !== a.rkey)
            return { data: {} }
          },
          getRecord: notFound,
        },
      },
    },
  }

  const saved = {}
  for (const k of ['navigator', 'localStorage']) saved[k] = Object.getOwnPropertyDescriptor(globalThis, k)
  const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
  const net = { onLine: true }
  put('navigator', net)
  const mem = new Map()
  put('localStorage', { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) })
  const ops = globalThis.__checkOps
  const toasts = globalThis.__checkToasts
  const tick = () => new Promise((r) => setTimeout(r, 20))
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms))
  const until = async (fn, ms = 3000) => {
    const t0 = Date.now()
    while (!fn()) {
      if (Date.now() - t0 > ms) return false
      await tick()
    }
    return true
  }
  const S = () => store.getTrackerState()
  const folderOf = (uri) => S().folders.find((f) => f.uri === uri) || null
  const trackerOf = (uri) => S().trackers.find((t) => t.uri === uri) || null
  const fpOps = () => [...ops.values()].filter((o) => o.collection === TC.folderPart).map((o) => [o.type, o.rkey, o.space])
  const signIn = async (sp = READY) => {
    globalThis.__checkSpaces = sp
    net.onLine = true
    store.resetTrackers()
    store.initTrackers(agent, ME, 'me.test')
    return until(() => S().settledAt)
  }
  // One call offline (its ops stay queued, to read), then drained online.
  const run = async (call) => {
    net.onLine = false
    toasts.length = 0
    ops.clear()
    const got = await call()
    const queued = [...ops.values()].sort((a, b) => a.ts - b.ts).map((o) => ({ key: o.key, type: o.type, collection: o.collection, rkey: o.rkey, space: o.space, ts: o.ts, record: o.record }))
    const said = toasts.map((t) => t.message)
    pds.writes.length = 0
    net.onLine = true
    await store.flush()
    const sent = [...pds.writes]
    net.onLine = false
    said.forEach(keep)
    return { got, queued, sent, said }
  }

  try {
    // ---- the sweep: a part whose folder is gone, only after a whole load
    world({ orphan: true })
    mem.clear()
    pds.failPublic = TC.folder
    ops.clear()
    await signIn()
    await tick()
    A.sweepPartial = fpOps()
    pds.failPublic = null
    pds.failFolderParts = true
    ops.clear()
    await signIn()
    await tick()
    A.sweepUnread = fpOps()
    pds.failFolderParts = false
    ops.clear()
    await signIn()
    await until(() => ops.size > 0, 400)
    A.sweepFirst = { deletes: fpOps(), held: S().folderParts.map((p) => p.rkey).sort() }
    await store.load()
    await until(() => ops.size > 0, 1000)
    A.sweepWhole = fpOps()
    A.sweepHeld = S().folderParts.map((p) => p.rkey).sort()
    net.onLine = true
    await store.flush()
    A.sweepLeft = (spaces[PERS][TC.folderPart] || []).map(([k]) => k).sort()

    // ---- a whole load: the join, the snapshot, the selectors
    world()
    mem.clear()
    A.loaded = await signIn()
    const body = () => folderOf(BODY)
    const home = () => folderOf(HOME)
    const bodyModel = store.areaMembersOf(body())
    A.load = {
      parts: S().folderParts.map((p) => [p.uri, p.rkey, p.space]),
      partsAt: S().folderPartsAt,
      folders: S().folders.map((f) => f.uri).sort(),
      noPartFolder: S().folders.every((f) => !String(f.uri).includes(TC.folderPart)),
      bodyMembers: body()?.value?.members,
      order: bodyModel.order,
      priv: bodyModel.members.filter((m) => m.private).map((m) => m.uri),
      unavailable: bodyModel.unavailable,
      partOf: store.folderPartOf(body())?.uri,
      homePart: store.folderPartOf(home()),
      gates: [store.areaGateFor(body()), store.areaGateFor(home())],
      containing: [RESTING, RUN, SWIM, CREW].map((u) => store.areasContaining(u).map((f) => f.uri)),
      foldersContaining: store.foldersContaining(RESTING).map((f) => f.uri),
      partsState: { ...store.getAreaPartsState() },
      stable: store.getAreaPartsState() === store.getAreaPartsState(),
      frozen: Object.isFrozen(store.getAreaPartsState()),
      used: !!store.useAreaPartsState && !!store.useTrackers,
    }
    A.cache = JSON.parse(mem.get(`tracker-cache-v2-${ME}`) || 'null')
    A.level = [JSON.stringify(deriveLeveling(S())), JSON.stringify(deriveLeveling({ ...S(), folderParts: [] }))]
    A.export = exportDocument(S(), new Date(T0))
    A.exportParts = S().folderParts

    // A cold start paints the snapshot's parts; folderPartsAt waits.
    net.onLine = false
    store.resetTrackers()
    store.initTrackers(agent, ME, 'me.test')
    A.cold = { parts: S().folderParts.map((p) => p.rkey), partsAt: S().folderPartsAt }
    await signIn()

    // ---- writes
    A.create = await run(() => store.createFolder({ name: 'Mix', members: [RUN, RESTING] }))
    A.createPublic = await run(() => store.createFolder({ name: 'Legs', members: [RUN, WALK] }))
    A.createGroup = await run(() => store.createFolder({ name: 'Crew too', members: [RUN, CREW] }))
    A.reorder = await run(() => store.setAreaMembers(body(), [WALK, RESTING, RUN, PULSE]))
    A.partOnly = await run(() => store.setAreaMembers(body(), [WALK, RUN, RESTING, PULSE]))
    A.same = await run(() => store.setAreaMembers(body(), store.areaMembersOf(body()).order))
    A.toggle = await run(() => store.toggleFolderMember(body(), SWIM))
    A.rename = await run(() => store.updateFolder(body(), { name: '  Body and mind  ' }))
    A.withGroup = await run(() => store.setAreaMembers(body(), [...store.areaMembersOf(body()).order, CREW]))
    A.both = await run(() => store.updateFolder(body(), { name: 'Body', members: [WALK, RUN, RESTING, PULSE, SWIM] }))
    A.lastPrivate = await run(() => store.setAreaMembers(body(), [WALK, RUN, SWIM]))
    A.lastPrivateHeld = store.folderPartOf(body())
    A.descriptor = await run(() => store.setAreaMembers(folderOf(DESCRIPTOR), []))

    // ---- deleting an area, and its Undo
    world()
    mem.clear()
    await signIn()
    A.del = await run(() => store.deleteFolder(body()))
    A.delAfter = { folder: !!body(), part: S().folderParts.some((p) => p.rkey === 'body') }
    world()
    mem.clear()
    await signIn()
    const bodyBefore = body()
    A.undo = await run(async () => store.restoreArea(await store.deleteFolder(body())))
    A.undoAfter = { members: body()?.value?.members, createdAt: body()?.value?.createdAt, part: store.folderPartOf(body())?.value }
    A.undoBefore = bodyBefore
    A.blind = await run(() => store.deleteFolder(home()))

    // ---- deleting a tracker: through the area's part
    world()
    mem.clear()
    await signIn()
    A.delResting = await run(() => store.deleteTracker(trackerOf(RESTING)))
    A.delWalk = await run(() => store.deleteTracker(trackerOf(WALK)))
    A.delWalkPart = store.folderPartOf(body())?.value?.members

    // ---- making an area, and one from a template
    world()
    mem.clear()
    await signIn()
    A.area = await run(() => store.createArea({ name: '  Mind  ', description: '  ', members: [RUN, RESTING, CREW, RUN] }))
    A.areaQuiet = await run(() => store.createArea({ name: 'Quiet', members: [RUN, CREW] }, { quiet: true }))
    A.areaDescribed = await run(() => store.createArea({ name: 'Pool', description: ' Lengths ', members: [SWIM] }))
    await run(() => store.createTracker('number', { name: 'coffee ', inputMethod: 'counter' }))
    const coffee = S().trackers.find((t) => t.value?.name === 'coffee ')
    const draft = AR.templateDraft('taster', { trackers: S().trackers })
    A.seedDraft = draft.map((r) => [r.presetId, r.existing?.uri || null])
    A.seedCoffee = coffee?.uri
    A.seed = await run(() => store.seedArea({ name: 'Tasting', draft, system: 'metric' }))

    // ---- the parts not read this session: the 'loading' gate
    world()
    mem.clear()
    pds.failFolderParts = true
    A.loadingLoaded = await signIn()
    A.loading = { gate: store.areaGateFor(home()), partsAt: S().folderPartsAt, loadedAt: S().loadedAt != null, partsState: { ...store.getAreaPartsState() } }
    A.loadingAdd = await run(() => store.setAreaMembers(home(), [SWIM, RESTING]))
    A.loadingCreate = await run(() => store.createFolder({ name: 'New', members: [SWIM, RESTING] }))
    pds.failFolderParts = false

    // ---- a failed part read holds the parts, never counted in the streak
    world()
    mem.clear()
    await signIn()
    const partsAt0 = S().folderPartsAt
    const loadedAt0 = S().loadedAt
    await sleep(5)
    pds.failFolderParts = true
    await store.refresh()
    A.held = { parts: S().folderParts.map((p) => p.rkey), partsAt: S().folderPartsAt === partsAt0, moved: S().loadedAt > loadedAt0, gate: store.areaGateFor(body()) }
    for (let i = 0; i < 4; i++) await store.refresh()
    A.streakBefore = { resting: !!trackerOf(RESTING), loadedAt: S().loadedAt }
    await sleep(5)
    pds.failOnce.add(`${PERS}::${N}`)
    await store.refresh()
    A.streakAfter = { resting: !!trackerOf(RESTING), loadedAt: S().loadedAt }
    pds.failFolderParts = false
    await store.refresh()

    // ---- spaces off on this device: the held parts, the part never touched
    A.offLoaded = await signIn(OFF)
    const offModel = store.areaMembersOf(body())
    A.off = { parts: S().folderParts.map((p) => p.rkey), partsAt: S().folderPartsAt, unavailable: offModel.unavailable, order: offModel.order, gate: store.areaGateFor(body()), partsState: { ...store.getAreaPartsState() } }
    A.offSet = await run(() => store.setAreaMembers(body(), store.areaMembersOf(body()).order.filter((u) => u !== WALK)))
    A.offAdd = await run(() => store.setAreaMembers(home(), [SWIM, RESTING]))
    A.offCreate = await run(() => store.createFolder({ name: 'Off', members: [RUN, RESTING] }))

    // ---- spaces work, no personal space: no part can exist
    A.noPersLoaded = await signIn(NOPERS)
    A.noPers = { read: S().folderPartsAt != null, parts: S().folderParts.length, gate: store.areaGateFor(home()), privateRead: store.getAreaPartsState().privateRead }

    // ---- deleting an area before its parts are read: the part on the host kept
    world()
    mem.clear()
    pds.failFolderParts = true
    await signIn()
    A.loadDelGate = store.areaGateFor(folderOf(BODY))
    A.loadDel = await run(() => store.deleteFolder(folderOf(BODY)))
    A.loadUndo = await run(() => store.restoreArea(A.loadDel.got))
    A.loadPartLeft = (spaces[PERS][TC.folderPart] || []).map(([k, v]) => [k, v.members])
    pds.failFolderParts = false

    // ---- the last private tracker taken out before the parts are read, and its Undo
    const snapshotOnly = async () => {
      world()
      mem.clear()
      pds.failFolderParts = false
      await signIn()
      await run(() => store.setAreaMembers(body(), [RUN, RESTING]))
      pds.failFolderParts = true
      await signIn()
    }
    await snapshotOnly()
    A.takeOut = { read: S().folderPartsAt != null, order: store.areaMembersOf(body()).order, prior: store.folderPartOf(body())?.value }
    A.takeOutRun = await run(() => store.setAreaMembers(body(), [RUN]))
    A.takeOutGate = [store.areaGateFor(body()), store.areaGateFor(home())]
    A.takeOutUndo = await run(() => store.setAreaMembers(body(), A.takeOut.order))
    A.takeOutAfter = { members: store.areaMembersOf(body()).order, part: store.folderPartOf(body())?.value, host: (spaces[PERS][TC.folderPart] || []).find(([k]) => k === 'body')?.[1] }
    await snapshotOnly()
    A.takeOutBoth = await run(async () => {
      await store.setAreaMembers(body(), [RUN])
      return store.setAreaMembers(body(), A.takeOut.order)
    })
    await snapshotOnly()
    await run(() => store.setAreaMembers(body(), [RUN]))
    A.takeOutDel = await run(() => store.deleteFolder(body()))
    // Another session never knows it: it waits for the parts again.
    await snapshotOnly()
    await run(() => store.setAreaMembers(body(), [RUN]))
    await signIn()
    A.takeOutLater = store.areaGateFor(body())
    pds.failFolderParts = false

    // ---- spaces off with a part held: the copy here follows a move; delete and Undo never queue it
    world()
    mem.clear()
    await signIn()
    await signIn(OFF)
    A.offMoveGate = store.areaGateFor(folderOf(BODY))
    A.offMove = await run(() => store.setAreaMembers(folderOf(BODY), [WALK, RESTING, RUN, PULSE]))
    A.offMoveCopy = store.folderPartOf(folderOf(BODY))?.value || null
    A.offDel = await run(() => store.deleteFolder(folderOf(BODY)))
    A.offDelHeld = S().folderParts.some((p) => p.rkey === 'body')
    A.offUndo = await run(() => store.restoreArea(A.offDel.got))
    A.offUndoCopy = store.folderPartOf(folderOf(BODY))?.value?.members || null
    A.offPartLeft = (spaces[PERS][TC.folderPart] || []).map(([k, v]) => [k, v.members])

    // ---- a folder from before the leak rule naming a personal-space tracker
    world({ legacy: true })
    mem.clear()
    await signIn()
    A.legacyGate = store.areaGateFor(folderOf(LEGACY))
    A.legacyRename = await run(() => store.updateFolder(folderOf(LEGACY), { name: 'Older' }))
    world({ legacy: true })
    mem.clear()
    pds.failFolderParts = true
    await signIn()
    A.legacyLoadingGate = store.areaGateFor(folderOf(LEGACY))
    A.legacyLoading = await run(() => store.toggleFolderMember(folderOf(LEGACY), SWIM))
    pds.failFolderParts = false
    world({ legacy: true })
    mem.clear()
    await signIn(OFF)
    A.legacyOffGate = store.areaGateFor(folderOf(LEGACY))
    A.legacyOff = await run(() => store.toggleFolderMember(folderOf(LEGACY), SWIM))

    // ---- a challenge deleted or left goes from your areas
    world({ challenges: true })
    mem.clear()
    await signIn()
    A.chLoaded = { mine: S().challenges.some((c) => c.uri === MINE), parts: S().participations.map((p) => p.value?.challenge).sort() }
    A.chDel = await run(() => store.deleteChallenge(S().challenges.find((c) => c.uri === MINE)))
    world({ challenges: true })
    mem.clear()
    await signIn()
    A.chLeaveMine = await run(() => store.leaveChallenge(MINE))
    A.chLeaveTheirs = await run(() => store.leaveChallenge(THEIRS))

    // ---- a plain area keeps what a folder always kept (a gone tracker, a board)
    world({ odd: true })
    mem.clear()
    await signIn()
    A.oddBefore = folderOf(HOME)?.value || null
    A.oddToggle = await run(() => store.toggleFolderMember(folderOf(HOME), RUN))
    A.oddDel = await run(() => store.deleteTracker(trackerOf(SWIM)))

    // ---- a queued part survives a load
    world()
    mem.clear()
    await signIn()
    net.onLine = false
    toasts.length = 0
    ops.clear()
    await store.setAreaMembers(home(), [SWIM, RESTING])
    await sleep(250)
    net.onLine = true
    await store.load()
    A.survives = { part: store.folderPartOf(home())?.value?.members, queued: fpOps() }
    await store.flush()

    // ---- the drain drops a stray part op with no space
    net.onLine = false
    toasts.length = 0
    ops.clear()
    ops.set(`${ME}::${TC.folderPart}::zz`, { key: `${ME}::${TC.folderPart}::zz`, id: 'stray-fp', did: ME, type: 'put', collection: TC.folderPart, rkey: 'zz', record: folderPartRec('zz', [RESTING]), space: null, ts: Date.now() })
    pds.writes.length = 0
    net.onLine = true
    await store.flush()
    A.drained = { sent: pds.writes.filter((w) => w.collection === TC.folderPart).length, said: toasts.map((t) => t.message), left: ops.size }
    await until(() => S().status === 'ready')

    // ---- the enqueue backstops
    const enq = store.__checkEnqueuePut
    const bodyPart = folderPartRec('body', [RUN, RESTING])
    A.refuse = {
      nullSpace: await run(() => enq(TC.folderPart, 'body', bodyPart, null)),
      group: await run(() => enq(TC.folderPart, 'body', bodyPart, GRP)),
      wrongRkey: await run(() => enq(TC.folderPart, 'home', bodyPart, PERS)),
      noMembers: await run(() => enq(TC.folderPart, 'body', { ...bodyPart, members: undefined }, PERS)),
      otherSpace: await run(() => enq(TC.folderPart, 'body', folderPartRec('body', [RUN, CREW]), PERS)),
      fine: await run(() => enq(TC.folderPart, 'body', bodyPart, PERS)),
      publicFolder: await run(() => enq(TC.folder, 'body', folderRec('Body', [RUN, RESTING]), null)),
      descriptor: await run(() => enq(TC.folder, 'd1', folderRec('Crew', [CREW]), GRP)),
    }
    A.leakCreate = await run(() => store.createFolder({ name: 'Leak', description: RESTING, members: [RUN] }))
    A.leakCreateKept = S().folders.some((f) => f.value?.name === 'Leak')

    // ---- no account: every new action refuses, nothing queued or said
    store.resetTrackers()
    ops.clear()
    toasts.length = 0
    const f0 = { uri: BODY, rkey: 'body', cid: null, value: folderRec('Body', [RUN]) }
    A.noAccount = {
      set: await store.setAreaMembers(f0, [RUN, WALK]),
      create: await store.createArea({ name: 'X', members: [RUN] }),
      seed: await store.seedArea({ name: 'Reading', draft: AR.templateDraft('reader') }),
      restore: await store.restoreArea({ folder: f0, part: null }),
      toggle: await store.toggleFolderMember(f0, WALK),
      del: await store.deleteFolder(f0),
      partOf: store.folderPartOf(f0),
      containing: store.areasContaining(RUN),
      members: store.areaMembersOf(f0).members.length,
      partSpace: store.getAreaPartsState().partSpace,
      gate: store.areaGateFor(f0),
      ops: ops.size,
      said: toasts.length,
    }
  } catch (e) {
    A.threw = e?.stack || String(e)
  } finally {
    store.resetTrackers()
    globalThis.__checkSpaces = undefined
    for (const [k, d] of Object.entries(saved)) {
      if (d) Object.defineProperty(globalThis, k, d)
      else delete globalThis[k]
    }
  }
  Object.assign(A, { RUN, WALK, SWIM, BODY, HOME, RESTING, PULSE, CREW, DESCRIPTOR, LEGACY, MINE, THEIRS, GONE, DASH })
}

// ---- routes (D-28, P8.6): an imported workout's route ---------------------------
//
// A fourth world, whose fake PDS applies what it is sent: Running (routes
// Public), Cycling (routes in A private space, Heart rate a private column)
// and Lift (a plain form); a Running row imported before with a public route
// (rOld), a Cycling row imported before with a hand-added note, backfill and
// a part in the personal space holding its Heart rate and route (c1), and a
// Running row whose rkey a Cycling import would compute (rElse).
// A loop of `km` round a start, every point carrying a time, a height and a
// heart rate (the FULL track, as a file holds it: none of it may be stored).
function routeTrack(km, { lat0 = 51.5, lon0 = -0.12, n = 600, t0 = '2026-10-10T07:00:00Z' } = {}) {
  const r = (km * 1000) / (2 * Math.PI)
  const start = Date.parse(t0)
  return Array.from({ length: n + 1 }, (_, i) => {
    const a = (2 * Math.PI * i) / n
    return {
      lat: lat0 + (r * Math.sin(a)) / 111320,
      lon: lon0 + (r * (1 - Math.cos(a))) / (111320 * Math.cos((lat0 * Math.PI) / 180)),
      time: new Date(start + i * 6000).toISOString(),
      ele: 20 + 5 * Math.sin(a * 3),
      hr: 140 + (i % 9),
    }
  })
}
async function runRouteCases(store) {
  const RUNNING = `at://${ME}/${TC.dataset}/running`
  const CYCLING = `at://${ME}/${TC.dataset}/cycling`
  const LIFT = `at://${ME}/${TC.dataset}/lift`
  const READY = { status: 'ready', supported: true, reason: null, personal: PERS, groups: [] }
  const OFF = { status: 'unsupported', supported: false, reason: 'pds', personal: null, groups: [] }
  const CHECKING = { status: 'checking', supported: false, reason: null, personal: null, groups: [] }
  const tracks = {
    a: routeTrack(10.2, { t0: '2026-10-10T07:00:00Z' }),
    b: routeTrack(8.4, { lat0: 51.52, t0: '2026-10-11T07:00:00Z' }),
    c: routeTrack(24.3, { lat0: 51.6, t0: '2026-10-12T07:00:00Z' }),
    d: routeTrack(31.1, { lat0: 51.4, t0: '2026-10-13T07:00:00Z' }),
    old: routeTrack(6.1, { lat0: 51.45, t0: '2026-09-20T07:00:00Z' }),
  }
  const PUB = (k) => RO.storedRoute(tracks[k], 'public')
  const PRIV = (k) => RO.storedRoute(tracks[k], 'private')
  const at = (iso) => new Date(iso)
  const rk = (src, iso) => RO.importRkey(src, iso)
  const RK = {
    rOld: rk('gpx:old', '2026-09-20T07:00:00.000Z'),
    rElse: rk('fit:else', '2026-10-09T07:00:00.000Z'),
    c1: rk('fit:c1', '2026-10-05T07:00:00.000Z'),
    r2: rk('gpx:a', '2026-10-10T07:00:00.000Z'),
    r3: rk('gpx:b', '2026-10-11T07:00:00.000Z'),
    c2: rk('fit:c', '2026-10-12T07:00:00.000Z'),
    c3: rk('fit:d', '2026-10-13T07:00:00.000Z'),
  }
  const runningRec = { $type: TC.dataset, name: 'Running', inputMethod: 'form', entryMode: 'workout', sport: 'run', visibility: 'public', routes: { visibility: 'public' }, fields: WK.workoutColumns('run'), share: { enabled: true, every: 1 }, createdAt: T0, updatedAt: T0 }
  const rideCols = WK.workoutColumns('ride').map((f) => (f.key === 'hr' ? { ...f, visibility: 'private' } : f))
  const cyclingRec = { $type: TC.dataset, name: 'Cycling', inputMethod: 'form', entryMode: 'workout', sport: 'ride', visibility: 'public', routes: { visibility: 'private' }, fields: rideCols, share: { enabled: true, every: 1 }, createdAt: T0, updatedAt: T0 }
  const liftRec = { $type: TC.dataset, name: 'Lift', inputMethod: 'form', visibility: 'public', fields: [{ key: 'reps', label: 'Reps', type: 'number' }], createdAt: T0, updatedAt: T0 }
  const OLD_ROUTE = PUB('old')
  const C1_ROUTE = PRIV('c')
  const imported = (tracker, date, startedAt, fields, extra = {}) => ({ $type: TC.entry, tracker, trackerKind: 'dataset', date, startedAt, fields, ...extra, visibility: 'public', auto: true, createdAt: startedAt })
  const pub = {
    [TC.dataset]: [['running', runningRec], ['cycling', cyclingRec], ['lift', liftRec]],
    [TC.entry]: [
      [RK.rOld, imported(RUNNING, '2026-09-20', '2026-09-20T07:00:00.000Z', [{ key: 'distance', value: 6100000 }, { key: 'moving', value: 1900 }], { route: OLD_ROUTE })],
      [RK.rElse, imported(RUNNING, '2026-10-09', '2026-10-09T07:00:00.000Z', [{ key: 'distance', value: 5000000 }])],
      [RK.c1, { ...imported(CYCLING, '2026-10-05', '2026-10-05T07:00:00.000Z', [{ key: 'distance', value: 24300000 }, { key: 'moving', value: 3720 }]), backfill: true, note: 'Felt strong' }],
    ],
  }
  const c1Part = { $type: TC.entryPart, entry: `at://${ME}/${TC.entry}/${RK.c1}`, tracker: CYCLING, fields: [{ key: 'hr', value: 151 }], route: C1_ROUTE, createdAt: '2026-10-05T07:00:00.000Z' }
  const spaces = { [PERS]: { [TC.entryPart]: [[RK.c1, c1Part]] } }
  const pds = { failParts: false, writes: [] }
  const notFound = async () => {
    throw Object.assign(new Error('RecordNotFound'), { status: 400, code: 'RecordNotFound' })
  }
  const upsert = (list, rkey, value) => {
    const i = list.findIndex(([k]) => k === rkey)
    if (i >= 0) list[i] = [rkey, value]
    else list.push([rkey, value])
  }
  const agent = {
    com: {
      atproto: {
        repo: {
          listRecords: async ({ collection }) => ({ data: { records: (pub[collection] || []).map(([rkey, value]) => ({ uri: `at://${ME}/${collection}/${rkey}`, cid: `c-${rkey}`, value })) } }),
          getRecord: async ({ collection, rkey }) => {
            const hit = (pub[collection] || []).find(([k]) => k === rkey)
            return hit ? { data: { uri: `at://${ME}/${collection}/${rkey}`, cid: `c-${rkey}`, value: hit[1] } } : notFound()
          },
          describeRepo: async () => ({ data: { collections: [] } }),
          putRecord: async (a) => (pds.writes.push({ kind: 'put', space: null, ...a }), upsert((pub[a.collection] ||= []), a.rkey, a.record), { data: {} }),
          createRecord: async (a) => (pds.writes.push({ kind: 'put', space: null, ...a }), { data: {} }),
          deleteRecord: async (a) => (pds.writes.push({ kind: 'delete', space: null, ...a }), (pub[a.collection] = (pub[a.collection] || []).filter(([k]) => k !== a.rkey)), { data: {} }),
        },
        space: {
          listRecords: async ({ space, collection }) => {
            return listed(spaces[space], collection, (c) => {
              if (pds.failParts && c === TC.entryPart) throw xrpcError(502, 'Bad gateway')
            })
          },
          putRecord: async (a) => {
            pds.writes.push({ kind: 'put', ...a })
            spaces[a.space] ||= {}
            upsert((spaces[a.space][a.collection] ||= []), a.rkey, a.record)
            return { data: {} }
          },
          deleteRecord: async (a) => {
            pds.writes.push({ kind: 'delete', ...a })
            if (spaces[a.space]?.[a.collection]) spaces[a.space][a.collection] = spaces[a.space][a.collection].filter(([k]) => k !== a.rkey)
            return { data: {} }
          },
          getRecord: notFound,
        },
      },
    },
  }
  const saved = {}
  for (const k of ['navigator', 'localStorage']) saved[k] = Object.getOwnPropertyDescriptor(globalThis, k)
  const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
  const vibrations = []
  const net = { onLine: true, vibrate: (...a) => (vibrations.push(a), true) }
  put('navigator', net)
  const mem = new Map()
  put('localStorage', { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) })
  const ops = globalThis.__checkOps
  const toasts = globalThis.__checkToasts
  const tick = () => new Promise((r) => setTimeout(r, 20))
  const until = async (fn, ms = 3000) => {
    const t0 = Date.now()
    while (!fn()) {
      if (Date.now() - t0 > ms) return false
      await tick()
    }
    return true
  }
  const S = () => store.getTrackerState()
  const trackerOf = (uri) => S().trackers.find((t) => t.uri === uri)
  const rowOf = (uri, rkey) => (S().entriesByTracker[uri] || []).find((e) => e.rkey === rkey) || null
  const signIn = async (sp = READY) => {
    globalThis.__checkSpaces = sp
    net.onLine = true
    store.resetTrackers()
    store.initTrackers(agent, ME, 'me.test')
    const ok = await until(() => S().settledAt)
    await tick()
    return ok
  }
  const allOps = []
  const run = async (call) => {
    net.onLine = false
    toasts.length = 0
    ops.clear()
    const got = await call()
    const queued = [...ops.values()].map((o) => ({ key: o.key, type: o.type, collection: o.collection, rkey: o.rkey, space: o.space, ts: o.ts, record: o.record }))
    allOps.push(...queued)
    const said = toasts.map((t) => t.message)
    pds.writes.length = 0
    net.onLine = true
    await store.flush()
    const sent = pds.writes.map((w) => ({ kind: w.kind, space: w.space || null, collection: w.collection, rkey: w.rkey, record: w.record }))
    net.onLine = false
    said.forEach(keep)
    return { got, queued, sent, said }
  }
  const fieldsC = (extra = []) => [{ key: 'distance', value: 24300000 }, { key: 'moving', value: 3720 }, ...extra]
  const wo = (rkey, startedAt, fields, route, endedAt) => ({ rkey, startedAt, ...(endedAt ? { endedAt } : {}), fields, ...(route !== undefined ? { route } : {}) })
  const shareKey = `tracker-share-${ME}`

  try {
    await signIn()
    RT.loaded = { running: !!trackerOf(RUNNING), cycling: !!trackerOf(CYCLING), partsAt: S().partsAt != null, c1Part: !!rowOf(CYCLING, RK.c1)?.part }
    RT.states = { running: store.routeWriteState(trackerOf(RUNNING)), cycling: store.routeWriteState(trackerOf(CYCLING)), lift: store.routeWriteState(trackerOf(LIFT)), byUri: store.routeWriteState({ uri: CYCLING }), none: store.routeWriteState(null) }
    const h1 = store.heldEntryRkeys()
    RT.held = { same: h1 === store.heldEntryRkeys(), else: h1.get(RK.rElse), c1: h1.get(RK.c1), size: h1.size }

    // ---- a public import: the trimmed route in the entry, no part
    RT.pub = await run(() => store.importWorkouts(trackerOf(RUNNING), [wo(RK.r2, '2026-10-10T07:00:00.000Z', [{ key: 'distance', value: 10200000 }, { key: 'moving', value: 3130 }, { key: 'hr', value: 148 }, { key: 'cadence', value: 170 }], PUB('a'), '2026-10-10T08:00:00.000Z')], { now: at('2026-10-10T09:00:00Z') }))
    RT.pubRoute = PUB('a')
    RT.pubRow = rowOf(RUNNING, RK.r2)
    RT.heldAfter = { changed: store.heldEntryRkeys() !== h1, r2: store.heldEntryRkeys().get(RK.r2) }
    RT.shareAfterImport = mem.get(shareKey) ?? null
    // ---- a private import: the entry without the route, the part with it
    RT.priv = await run(() => store.importWorkouts(trackerOf(CYCLING), [wo(RK.c2, '2026-10-12T07:00:00.000Z', fieldsC([{ key: 'hr', value: 139 }]), PRIV('c'), '2026-10-12T08:10:00.000Z'), wo(RK.c3, '2026-10-13T07:00:00.000Z', fieldsC(), PRIV('d'))], { now: at('2026-10-20T09:00:00Z') }))
    RT.privRoutes = { c: PRIV('c'), d: PRIV('d') }
    RT.privRow = rowOf(CYCLING, RK.c2)
    RT.privRow3 = rowOf(CYCLING, RK.c3)
    RT.snapshot = mem.get(`tracker-cache-v2-${ME}`) || ''
    RT.vibrations = vibrations.length
    RT.shareAfterPrivate = mem.get(shareKey) ?? null
    // The detector works: a hand log on Running is a fresh datapoint, eligible for auto-share.
    RT.handLog = await run(() => store.addRow(trackerOf(RUNNING), { fields: [{ key: 'distance', value: 3000000 }], date: '2026-10-14' }))
    await tick()
    RT.shareAfterHandLog = mem.get(shareKey) ?? null
    // ---- skipped: an rkey another tracker holds, and invalid ones
    RT.skip = await run(() => store.importWorkouts(trackerOf(CYCLING), [
      wo(RK.rElse, '2026-10-09T07:00:00.000Z', fieldsC(), PRIV('c')),
      wo('not-a-tid', '2026-10-09T07:00:00.000Z', fieldsC()),
      wo(rk('fit:x', '2026-10-15T07:00:00.000Z'), 'yesterday', fieldsC()),
      wo(rk('fit:y', '2026-10-16T07:00:00.000Z'), '2026-10-16T07:00:00.000Z', [{ key: 'reps', value: 3 }, { key: 'value', value: 1 }, { key: 'distance', value: 1.5 }, { key: 'moving', text: '52:10' }]),
    ], { now: at('2026-10-20T09:00:00Z') }))
    // ---- a route of the wrong shape (a full track's keys riding along): no route anywhere
    RT.fullTrack = await run(() => store.importWorkouts(trackerOf(CYCLING), [{ ...wo(rk('fit:z', '2026-10-17T07:00:00.000Z'), '2026-10-17T07:00:00.000Z', fieldsC(), { ...PRIV('c'), points: tracks.c, times: tracks.c.map((p) => p.time) }), points: tracks.c }], { now: at('2026-10-20T09:00:00Z') }))
    // ---- a re-import: the same rkey, upserted; the part replaced (createdAt kept)
    RT.reimport = await run(() => store.importWorkouts(trackerOf(CYCLING), [wo(RK.c2, '2026-10-12T07:00:00.000Z', fieldsC([{ key: 'hr', value: 139 }]), PRIV('c'), '2026-10-12T08:10:00.000Z')], { now: at('2026-10-21T09:00:00Z') }))
    RT.reimportRows = (S().entriesByTracker[CYCLING] || []).filter((e) => e.rkey === RK.c2).length
    // ---- a re-import of c1 (a hand note, backfill, a part holding Heart rate and its route) after routes
    // went Public and Heart rate public: the entry keeps the note and its backfill flag, takes Heart rate
    // and no route; the part keeps the route where it is (routes already written stay, D-28).
    RT.c1Before = { note: rowOf(CYCLING, RK.c1)?.value?.note, part: !!rowOf(CYCLING, RK.c1)?.part }
    await store.updateTracker(trackerOf(CYCLING), { routes: { visibility: 'public' }, fields: rideCols.map((f) => (f.key === 'hr' ? { ...f, visibility: undefined } : f)) })
    RT.stale = await run(() => store.importWorkouts(trackerOf(CYCLING), [wo(RK.c1, '2026-10-05T07:00:00.000Z', fieldsC([{ key: 'hr', value: 151 }]), PUB('c'))], { now: at('2026-10-05T08:00:00Z') }))
    RT.staleRoute = PUB('c')
    RT.staleRow = rowOf(CYCLING, RK.c1)
    RT.staleParts = (S().entryParts || []).filter((p) => p.rkey === RK.c1).length
    await store.updateTracker(trackerOf(CYCLING), { routes: { visibility: 'private' }, fields: rideCols })

    // ---- a note-only edit of a row with a route-only or a value part keeps the part
    RT.noteEdit = await run(() => store.editRow(trackerOf(CYCLING), rowOf(CYCLING, RK.c3), { note: 'Windy' }))
    RT.noteRow = rowOf(CYCLING, RK.c3)
    // ---- deleteRow deletes the part; Undo restores both
    const c3Row = rowOf(CYCLING, RK.c3)
    RT.del = await run(() => store.deleteRow(trackerOf(CYCLING), c3Row))
    RT.undo = await run(() => store.restoreEntry(trackerOf(CYCLING), c3Row))
    RT.undoRow = rowOf(CYCLING, RK.c3)
    RT.undoRoute = RT.privRoutes.d

    // ---- routes Off, then a re-import of c2 (Heart rate and its route in its part) and c3 (a route-only
    // part), as the sheet sends them with routes off (no route): each part put again with its route, never deleted
    await store.updateTracker(trackerOf(CYCLING), { routes: undefined })
    RT.offReimport = await run(() => store.importWorkouts(trackerOf(CYCLING), [wo(RK.c2, '2026-10-12T07:00:00.000Z', fieldsC([{ key: 'hr', value: 139 }]), null, '2026-10-12T08:10:00.000Z'), wo(RK.c3, '2026-10-13T07:00:00.000Z', fieldsC(), null)], { now: at('2026-10-22T09:00:00Z') }))
    RT.offRows = { c2: FPv.routeOf(rowOf(CYCLING, RK.c2)), c3: FPv.routeOf(rowOf(CYCLING, RK.c3)) }
    await store.updateTracker(trackerOf(CYCLING), { routes: { visibility: 'private' } })

    // ---- the backstop, asked directly (no writer of the store's sends these)
    const enq = store.__checkEnqueuePut
    const rec = (tracker, route, extra = {}) => ({ $type: TC.entry, tracker, trackerKind: 'dataset', date: '2026-10-18', fields: [{ key: 'distance', value: 1000000 }], ...(route !== undefined ? { route } : {}), visibility: 'public', createdAt: '2026-10-18T07:00:00.000Z', ...extra })
    const UNTRIMMED = { polyline: PUB('a').polyline }
    const SHORT = { polyline: PUB('a').polyline, trimmed: 400 }
    // Each at its own start, a day no import uses (an rkey is repo-wide).
    let bsN = 0
    const bs = (record, opts) => run(() => enq(TC.entry, rk(`bs:${++bsN}`, `2026-11-${String(++bsN).padStart(2, '0')}T07:00:00.000Z`), record, null, opts))
    RT.bs = {
      privateRoutes: await bs(rec(CYCLING, PUB('a'))),
      offRoutes: await bs(rec(LIFT, PUB('a'))),
      unknown: await bs(rec(`at://${ME}/${TC.dataset}/nope`, PUB('a'))),
      untrimmed: await bs(rec(RUNNING, UNTRIMMED)),
      short: await bs(rec(RUNNING, SHORT)),
      privateRoute: await bs(rec(RUNNING, PRIV('a'))),
      publicOk: await bs(rec(RUNNING, PUB('a'))),
      priorHeld: await bs(rec(CYCLING, OLD_ROUTE), { priorRoute: OLD_ROUTE }),
      priorOther: await bs(rec(CYCLING, PUB('a')), { priorRoute: OLD_ROUTE }),
      noRoute: await bs(rec(CYCLING, undefined)),
      noRouteLift: await bs(rec(LIFT, undefined)),
    }

    // ---- an old public route after routes went private: an edit, a flip and an Undo keep it
    await store.updateTracker(trackerOf(RUNNING), { routes: { visibility: 'private' } })
    RT.oldNote = await run(() => store.editRow(trackerOf(RUNNING), rowOf(RUNNING, RK.rOld), { note: 'Hilly' }))
    RT.oldVis = await run(() => store.setEntryVisibility(trackerOf(RUNNING), rowOf(RUNNING, RK.rOld), 'unlisted'))
    const oldRow = rowOf(RUNNING, RK.rOld)
    RT.oldDel = await run(() => store.deleteRow(trackerOf(RUNNING), oldRow))
    RT.oldUndo = await run(() => store.restoreEntry(trackerOf(RUNNING), oldRow))
    RT.oldRow = rowOf(RUNNING, RK.rOld)
    RT.oldRoute = OLD_ROUTE
    // A screen's copy carrying a route the stored entry never had: refused, nothing changes.
    const before = JSON.stringify(rowOf(RUNNING, RK.rOld))
    RT.forged = await run(() => store.editRow(trackerOf(RUNNING), { ...rowOf(RUNNING, RK.rOld), value: { ...rowOf(RUNNING, RK.rOld).value, route: PUB('b') } }, { note: 'Forged' }))
    RT.forgedKept = JSON.stringify(rowOf(RUNNING, RK.rOld)) === before
    // A re-import of r2 (its trimmed route public) with routes private now, the file's whole route as the
    // sheet sends it: the entry keeps its public route as stored, and no part is made for it.
    RT.pubToPriv = await run(() => store.importWorkouts(trackerOf(RUNNING), [wo(RK.r2, '2026-10-10T07:00:00.000Z', [{ key: 'distance', value: 10200000 }, { key: 'moving', value: 3130 }, { key: 'hr', value: 148 }], PRIV('a'), '2026-10-10T08:00:00.000Z')], { now: at('2026-10-21T09:00:00Z') }))
    RT.pubToPrivRow = rowOf(RUNNING, RK.r2)
    RT.privA = PRIV('a')
    await store.updateTracker(trackerOf(RUNNING), { routes: { visibility: 'public' } })

    // ---- where spaces don't work: no route anywhere, Heart rate not saved, said once
    await signIn(OFF)
    RT.offStates = { cycling: store.routeWriteState(trackerOf(CYCLING)), running: store.routeWriteState(trackerOf(RUNNING)) }
    RT.off = await run(() => store.importWorkouts(trackerOf(CYCLING), [wo(rk('fit:o1', '2026-10-18T07:00:00.000Z'), '2026-10-18T07:00:00.000Z', fieldsC([{ key: 'hr', value: 141 }]), PRIV('c')), wo(rk('fit:o2', '2026-10-19T07:00:00.000Z'), '2026-10-19T07:00:00.000Z', fieldsC([{ key: 'hr', value: 142 }]), PRIV('d'))], { now: at('2026-10-20T09:00:00Z') }))
    // ---- a space check not settled: nothing written
    await signIn()
    globalThis.__checkSpaces = CHECKING
    RT.checkingState = store.routeWriteState(trackerOf(CYCLING))
    RT.checking = await run(() => store.importWorkouts(trackerOf(CYCLING), [wo(rk('fit:k', '2026-10-18T07:00:00.000Z'), '2026-10-18T07:00:00.000Z', fieldsC(), PRIV('c'))], { now: at('2026-10-20T09:00:00Z') }))
    RT.checkingPublic = await run(() => store.importWorkouts(trackerOf(RUNNING), [wo(rk('gpx:k', '2026-10-18T07:00:00.000Z'), '2026-10-18T07:00:00.000Z', [{ key: 'distance', value: 4000000 }], PUB('b'))], { now: at('2026-10-20T09:00:00Z') }))
    globalThis.__checkSpaces = READY

    // ---- the parts not read this session: deleteRow and an import leave a part they don't hold; deleteTracker deletes blind (never for Public routes)
    pds.failParts = true
    mem.clear()
    await signIn()
    RT.unread = { partsAt: S().partsAt, c2part: !!rowOf(CYCLING, RK.c2)?.part }
    const hostHas = (rkey) => (spaces[PERS][TC.entryPart] || []).some(([k]) => k === rkey)
    RT.c2Before = hostHas(RK.c2)
    RT.blindRow = await run(() => store.deleteRow(trackerOf(CYCLING), rowOf(CYCLING, RK.c2)))
    RT.c2After = hostHas(RK.c2)
    RT.publicRow = await run(() => store.deleteRow(trackerOf(RUNNING), rowOf(RUNNING, RK.r2)))
    RT.blindImport = await run(() => store.importWorkouts(trackerOf(CYCLING), [wo(rk('fit:u', '2026-10-19T07:00:00.000Z'), '2026-10-19T07:00:00.000Z', fieldsC(), null)], { now: at('2026-10-20T09:00:00Z') }))
    // A held row (c3) whose part may be there unread: no route placed, its part neither put nor deleted,
    // its private value not saved and said so.
    RT.unknownImport = await run(() => store.importWorkouts(trackerOf(CYCLING), [wo(RK.c3, '2026-10-13T07:00:00.000Z', fieldsC([{ key: 'hr', value: 150 }]), PRIV('d'))], { now: at('2026-10-21T09:00:00Z') }))
    RT.cyclingRkeys = (S().entriesByTracker[CYCLING] || []).map((e) => e.rkey)
    RT.runningRkeys = (S().entriesByTracker[RUNNING] || []).map((e) => e.rkey)
    RT.delPublicTracker = await run(() => store.deleteTracker(trackerOf(RUNNING)))
    RT.delTracker = await run(() => store.deleteTracker(trackerOf(CYCLING)))
    pds.failParts = false

    // ---- signed out and archived: refused, nothing queued
    store.resetTrackers()
    RT.signedOut = await run(() => store.importWorkouts({ uri: CYCLING, value: cyclingRec }, [wo(RK.c2, '2026-10-12T07:00:00.000Z', fieldsC(), PRIV('c'))]))
    RT.allOps = allOps
    RT.tracks = tracks
  } catch (e) {
    RT.threw = e?.stack || String(e)
  } finally {
    store.resetTrackers()
    globalThis.__checkSpaces = undefined
    for (const [k, d] of Object.entries(saved)) {
      if (d) Object.defineProperty(globalThis, k, d)
      else delete globalThis[k]
    }
  }
  Object.assign(RT, { RUNNING, CYCLING, LIFT, RK, C1_ROUTE, OLD_ROUTE, c1Part })
}

if (storeSkipped) console.log(`- the store’s private parts  (skipped: ${storeSkipped})`)
else {
  const fieldsOf = P.fieldsOf
  const isEntry = (o) => o.collection === TC.entry
  const isPart = (o) => o.collection === TC.entryPart
  const noHr = (list) => !JSON.stringify(list.filter((o) => !isPart(o) && !o.space)).includes('"hr"')
  const noSpaceUri = (list) => list.filter((o) => !o.space && !isPart(o)).every((o) => !JSON.stringify(o.record || {}).includes('space/did:'))

  group('the store: a load joins each part to its entry by rkey', () => {
    check('it ran', () => eq(P.threw, undefined))
    check('signed out, no part has anywhere to go', () => eq(P.signedOut, null))
    check('the personal space is where parts go', () => eq([P.loaded, P.dest], [true, PERS]))
    check('r1 joined: merged fields in the schema’s order, its part beside them', () => {
      eq(P.r1.value.fields, [{ key: 'km', value: 100 }, { key: 'hr', value: 150 }, { key: 'kcal', value: 300 }])
      eq(P.r1.part.entryFields, [{ key: 'km', value: 100 }, { key: 'kcal', value: 300 }])
      eq([P.r1.part.space, P.r1.part.rkey], [PERS, 'r1'])
    })
    check('a row with no part has no part key', () => eq(['part' in P.r2, 'part' in P.l1], [false, false]))
    check('the orphan part joins nothing and is kept: its entry gone, it is never deleted', () => {
      eq(P.rows.includes('r9'), false)
      eq(P.parts.map(([k]) => k).sort(), ['r1', 'r9'])
      eq(P.swept, [])
    })
    check('read whole this session: partsAt is set', () => ok(Number.isFinite(P.partsAt), String(P.partsAt)))
    check('the snapshot keeps the parts and the joined rows, never partsAt', () => {
      eq(P.cache.entryParts.map((p) => p.rkey).sort(), ['r1', 'r9'])
      eq(P.cache.entriesByTracker[RIDE].find((e) => e.rkey === 'r1').value.fields.map((f) => f.key), ['km', 'hr', 'kcal'])
      eq('partsAt' in P.cache, false)
    })
    check('a failed part read holds the parts and the join, and the load still lands', () => {
      eq(P.held.parts.sort(), ['r1', 'r9'])
      eq([P.held.joined, P.held.partsAt === P.partsAt, P.held.moved], [true, true, true])
    })
    check('a cold start paints the joined rows; partsAt waits for this session', () => {
      eq(P.cold, { joined: ['km', 'hr', 'kcal'], parts: 2, partsAt: null })
      eq(P.loaded2, true)
    })
    check('every tracker read', () => eq(P.found, [true, true, true]))
  })

  group('the store: writing a row splits it', () => {
    check('addRow: the entry without Heart rate, then the part in the personal space, same rkey', () => {
      const [e, p] = P.add.queued
      ok(isEntry(e) && !e.space, 'the entry first, public')
      eq(fieldsOf(e), ['km', 'kcal'])
      ok(isPart(p) && p.space === PERS && p.rkey === e.rkey, JSON.stringify(p && { space: p.space, rkey: p.rkey }))
      eq(p.key, P.partKey(e.rkey))
      eq(p.record, { $type: TC.entryPart, entry: `at://${ME}/${TC.entry}/${e.rkey}`, tracker: RIDE, fields: [{ key: 'hr', value: 160 }], createdAt: e.record.createdAt })
      eq(P.add.queued.length, 2)
    })
    check('what reached the server: the same, and nothing public names the part', () => {
      eq(P.add.sent.map((w) => [w.kind, w.collection, w.space || null]), [
        ['put', TC.entry, null],
        ['put', TC.entryPart, PERS],
      ])
      ok(noHr(P.add.sent.map((w) => ({ ...w, record: w.record }))) && noSpaceUri(P.add.queued), 'no private value or space URI in public')
    })
    check('it returns { ok, rkey }, never the part', () => eq(Object.keys(P.add.got), ['ok', 'rkey']))
    check('the row the store keeps is the two joined', () => {
      eq(P.addRow.value.fields.map((f) => f.key), ['km', 'hr', 'kcal'])
      eq(P.addListed, true)
    })
    check('a form with no private column: exactly today’s record and op, no part', () => {
      eq(P.lift.queued.length, 1)
      const [e] = P.lift.queued
      eq(Object.keys(e.record), ['$type', 'tracker', 'trackerKind', 'date', 'fields', 'visibility', 'createdAt'])
      eq(e.record.fields, P.liftFields)
      eq([e.space, e.type], [null, 'put'])
      eq(Object.keys(P.liftRow), ['rkey', 'value'])
    })
    check('a note-only edit of a joined row: the stored public fields, no Heart rate, the part kept', () => {
      eq(P.note.queued.length, 1)
      eq(fieldsOf(P.note.queued[0]), ['km', 'kcal'])
      eq(P.note.queued[0].record.note, 'Windy')
      eq(P.noteRow.value.fields.map((f) => f.key), ['km', 'hr', 'kcal'])
    })
    check('a changed private value: the entry, and the part again (its createdAt kept)', () => {
      const [e, p] = P.change.queued
      eq(fieldsOf(e), ['km', 'kcal'])
      eq([p.collection, p.space, p.record.fields], [TC.entryPart, PERS, [{ key: 'hr', value: 155 }]])
      eq(p.record.createdAt, T0)
      ok(typeof p.record.updatedAt === 'string', 'updatedAt stamped')
    })
    check('an edit that leaves the private values as they were writes no part', () => {
      eq(P.same.queued.map((o) => o.collection), [TC.entry])
      eq(fieldsOf(P.same.queued[0]), ['km', 'kcal'])
    })
    check('a copy of the row without its part key still never leaks', () => {
      eq(P.bare.queued.map((o) => o.collection), [TC.entry])
      eq(fieldsOf(P.bare.queued[0]), ['km', 'kcal'])
    })
    check('an edit that leaves no private value deletes the part', () => {
      eq(P.none.queued.map((o) => [o.type, o.collection, o.space]), [
        ['put', TC.entry, null],
        ['delete', TC.entryPart, PERS],
      ])
      eq('part' in P.noneRow, false)
      eq(P.noneListed, false)
    })
    check('a row with no part that gains a private value gets one', () => {
      const [e, p] = P.fresh.queued
      eq(fieldsOf(e), ['km'])
      eq([p.collection, p.space, p.record.fields, 'updatedAt' in p.record], [TC.entryPart, PERS, [{ key: 'hr', value: 140 }], false])
      eq(P.freshRow.value.fields.map((f) => f.key), ['km', 'hr'])
    })
    check('a row written before its column turned private: an edit moves the value to the part', () => {
      const [e, p] = P.legacy.queued
      eq(fieldsOf(e), ['km'])
      eq([p?.collection, p?.record?.fields], [TC.entryPart, [{ key: 'hr', value: 121 }]])
    })
    check('setEntryVisibility: the stored public record, the part untouched, the row still whole', () => {
      eq(P.vis.queued.length, 1)
      eq([fieldsOf(P.vis.queued[0]), P.vis.queued[0].record.visibility], [['km', 'kcal'], 'unlisted'])
      eq(P.visRow.value.fields.map((f) => f.key), ['km', 'hr', 'kcal'])
      eq(P.visRow.value.visibility, 'unlisted')
    })
    check('deleteRow deletes the entry and its part', () =>
      eq(P.del.queued.map((o) => [o.type, o.collection, o.space]), [
        ['delete', TC.entry, null],
        ['delete', TC.entryPart, PERS],
      ]))
    check('restoreEntry puts back exactly what was stored: the entry, then the part', () => {
      const [e, p] = P.restore.queued
      eq([e.type, e.collection, fieldsOf(e), e.record.visibility], ['put', TC.entry, ['km', 'kcal'], 'unlisted'])
      eq([p.type, p.collection, p.space, p.record.fields], ['put', TC.entryPart, PERS, [{ key: 'hr', value: 160 }]])
      eq(P.restoreRow.value.fields.map((f) => f.key), ['km', 'hr', 'kcal'])
      eq(P.restoreListed, true)
    })
    check('a part put anywhere but the personal space is refused, with the leak words', () => {
      eq(P.stray.queued.map((o) => o.collection), [TC.entry])
      eq(P.stray.said, ['A change that would have made private space data public wasn’t saved.'])
    })
    check('a tracker in a space never splits: one entry in the space, Heart rate in it', () => {
      eq(P.space.queued.length, 1)
      const [e] = P.space.queued
      eq([e.collection, e.space, fieldsOf(e)], [TC.entry, PERS, ['hr']])
    })
    check('the drain drops a part op with no space, never sends it', () => {
      eq(P.drained.sent, 0)
      eq(P.drained.left, 0)
      ok(P.drained.said.includes('A change that would have made private space data public wasn’t saved.'), JSON.stringify(P.drained.said))
    })
  })

  group('the store: deleting a tracker deletes its parts', () => {
    check('the parts, the orphan included (kept while its tracker stood), in the personal space', () => {
      eq(P.orphanKept, true)
      const parts = P.delTracker.queued.filter(isPart)
      eq(parts.map((o) => [o.type, o.rkey, o.space]).sort(), [
        ['delete', 'r1', PERS],
        ['delete', 'r9', PERS],
      ])
      eq(P.delTrackerParts, 0)
    })
    check('and its entries, as before', () => eq(P.delTracker.queued.filter(isEntry).map((o) => o.rkey).sort(), ['r1', 'r2', 'r3']))
  })

  group('the store: where the part can’t be written', () => {
    check('parts not read this session: partsAt null, nothing joined', () => eq([P.unknownLoaded, P.unknown], [true, { partsAt: null, joined: false }]))
    check('an edit then moves nothing private: no part put, no part delete, no Heart rate', () => {
      eq(P.unknownEdit.queued.map((o) => o.collection), [TC.entry])
      eq(fieldsOf(P.unknownEdit.queued[0]), ['km'])
    })
    check('a delete then leaves the part it can’t see (an Undo finds it): the entry alone', () => {
      eq(P.unknownDel.queued.map((o) => [o.type, o.collection, o.space]), [['delete', TC.entry, null]])
      eq(P.unknownDel.sent.filter((w) => w.collection === TC.entryPart), [], 'no part delete sent')
    })
    check('…so Undo, then a whole load, joins the part the host still holds', () => {
      eq(P.unknownRestore.queued.map((o) => [o.type, o.collection, o.space]), [['put', TC.entry, null]])
      eq(P.unknownBack, { partsAt: true, part: true, hr: 140 })
    })
    check('…and a value already public stays exactly as it was stored (the backstop lets it pass)', () => {
      eq(P.unknownLegacy.queued.map((o) => o.collection), [TC.entry])
      eq(P.unknownLegacy.queued[0].record.fields, [{ key: 'km', value: 72 }, { key: 'hr', value: 120 }])
      // The typed 999 can't be kept: the store says so, once (the value sent is the stored 120).
      eq(P.unknownLegacy.said, ['Heart rate wasn’t saved: it’s kept in your private space, which hasn’t loaded yet.'])
    })
    check('spaces off: no destination', () => eq([P.offLoaded, P.offDest], [true, null]))
    check('spaces off: the entry without Heart rate, no part, and the toast names it', () => {
      eq(P.off.queued.map((o) => o.collection), [TC.entry])
      eq(fieldsOf(P.off.queued[0]), ['km', 'kcal'])
      eq(P.off.said, ['Heart rate wasn’t saved: it’s kept in your private space, which isn’t available here.'])
      ok(noHr([...P.off.queued, ...P.off.sent.map((w) => ({ ...w }))]), 'Heart rate in no public write')
    })
    check('spaces off and only a private value: nothing saved', () => {
      eq(P.offOnly.got, { ok: false })
      eq(P.offOnly.queued, [])
    })
    check('someone else’s personal space is never a destination', () => eq(P.otherPersonal, null))
  })
}

if (!storeSkipped) {
  const pf = (r) => (r?.queued || []).map((o) => [o.type, o.collection, o.rkey, o.space || null])
  const fieldsAt = (r, collection) => (r?.queued || []).find((o) => o.collection === collection)?.record?.fields
  group('the store: a second whole load deletes the parts of trackers that are gone', () => {
    check('it ran', () => eq(Q.threw, undefined))
    check('a partial load (a tracker read failed) deletes none', () => eq(Q.sweepPartial, []))
    check('a load whose part read failed deletes none', () => eq(Q.sweepUnread, []))
    check('one whole load leaves g1 out (its tracker gone), and deletes none: both may have just been made elsewhere', () => eq(Q.sweepFirst, { deletes: [], held: ['r1', 'r2', 'r9'] }))
    check('the next one deletes g1, never r9 (its tracker here, its entry gone)', () => eq(Q.sweepWhole, [['delete', 'g1', PERS]]))
    check('…leaves g1 out of the store and the personal space, r9 kept in both', () => {
      eq(Q.sweepHeld, ['r1', 'r2', 'r9'])
      eq(Q.sweepLeft, ['r1', 'r2', 'r9'])
    })
  })
  group('the store: a row’s part is queued after its entry', () => {
    check('the part’s op is later than its entry’s', () => {
      const e = Q.order.queued.find((o) => o.collection === TC.entry)
      const p = Q.order.queued.find((o) => o.collection === TC.entryPart)
      ok(e && p && p.ts > e.ts, `part ${p?.ts}, entry ${e?.ts}`)
    })
    check('and the entry reaches the server first', () => eq(Q.order.sent.map((w) => w.collection), [TC.entry, TC.entryPart]))
    check('an edit keeping the private values leaves the held part’s op as it was (older than the entry’s now)', () => eq(Q.orderAfterEdit, { same: true, older: true }))
    check('so does a visibility flip', () => eq(Q.orderAfterFlip, { same: true, older: true }))
    check('the entry is sent first, and the part keeps its private value', () => {
      eq(Q.orderSent, [TC.entry, TC.entryPart])
      ok(Q.orderPartKept, 'the part on the host still holds hr 142')
    })
  })
  group('the store: an edit that can’t keep a typed private value says so', () => {
    check('parts not read: the loading words, the stored value kept where it was', () => {
      eq(Q.typedUnread.said, ['Heart rate wasn’t saved: it’s kept in your private space, which hasn’t loaded yet.'])
      eq(fieldsAt(Q.typedUnread, TC.entry), [{ key: 'km', value: 9 }, { key: 'hr', value: 120 }])
    })
    check('a held value sent back as it was says nothing', () => eq(Q.heldBack.said, []))
    check('a locked input left out says nothing (its value is kept)', () => {
      eq(Q.leftOut.said, [])
      eq(fieldsAt(Q.leftOut, TC.entry), [{ key: 'km', value: 11 }, { key: 'hr', value: 120 }])
    })
    check('spaces off: the unavailable words, and Heart rate in no public write', () => {
      eq(Q.typedOff.said, ['Heart rate wasn’t saved: it’s kept in your private space, which isn’t available here.'])
      eq(pf(Q.typedOff), [['put', TC.entry, 'r2', null]])
      eq(fieldsAt(Q.typedOff, TC.entry), [{ key: 'km', value: 13 }])
    })
    check('parts read: the part takes it, nothing said', () => {
      eq(Q.typedRead.said, [])
      eq(fieldsAt(Q.typedRead, TC.entryPart), [{ key: 'hr', value: 171 }])
    })
  })
  group('the store: a linked step whose goal reads a private column waits (projectMilestoneStatus)', () => {
    check('parts not read: indeterminate, held loading, never done', () => {
      eq([Q.stepUnread?.done, Q.stepUnread?.indeterminate, Q.stepUnread?.held], [false, true, 'loading'])
      eq(Q.partsUnread, { read: false, reachable: true })
    })
    check('spaces off: held unavailable', () => {
      eq([Q.stepOff?.done, Q.stepOff?.indeterminate, Q.stepOff?.held], [false, true, 'unavailable'])
      eq(Q.partsOff, { read: false, reachable: false })
    })
    check('parts read: the whole rows decide, no hold', () => eq([Q.stepRead?.indeterminate, 'held' in (Q.stepRead || {}), Q.stepRead?.goalStatus?.current], [false, false, 145.5]))
    check('getPartsState is one object until it changes', () => eq(Q.partsStable, true))
  })
  group('the store: a part read that keeps failing never accepts a tracker failure', () => {
    check('after four loads whose parts failed, one failed space tracker read holds the tracker', () => eq([Q.streakBefore.secret, Q.streakAfter.secret], [true, true]))
    check('…and loadedAt doesn’t move', () => eq(Q.streakAfter.loadedAt, Q.streakBefore.loadedAt))
  })
  group('the store: a refused write changes nothing on the device', () => {
    check('spaces off, an edit from a stale joined copy whose public fields held Heart rate: the leak words, { ok: false }, nothing queued', () => {
      eq(Q.staleEdit.said, [Q.LEAK])
      eq([Q.staleEdit.got, Q.staleEdit.queued], [{ ok: false }, []])
    })
    check('…the store’s row and the snapshot as they were', () => eq(Q.staleEditKept, [true, true]))
    check('setEntryVisibility from that copy: { ok: false }, the row as it was', () => {
      eq([Q.staleVis.got, Q.staleVis.queued, Q.staleVisKept], [{ ok: false }, [], true])
    })
    check('a stale bare copy carrying Heart rate the stored row doesn’t hold: no refusal, the entry without it', () => {
      ok(!Q.bareEdit.said.includes(Q.LEAK), JSON.stringify(Q.bareEdit.said))
      eq(Q.bareEdit.got, { ok: true })
      eq(fieldsAt(Q.bareEdit, TC.entry), [{ key: 'km', value: 72 }])
    })
  })
  group('the store: a check-in’s revert (deleteRow, then restoreEntry)', () => {
    check('puts back the fields before the edit, and the part the edit added stays deleted', () => {
      eq(Q.revertAdded.edited, true)
      eq(Q.revertRow?.value?.fields, Q.revertBefore?.value?.fields)
      eq('part' in (Q.revertRow || {}), false)
      eq(pf(Q.revert), [
        ['put', TC.entry, 'r5', null],
        ['delete', TC.entryPart, 'r5', PERS],
      ])
    })
    check('to a version whose Heart rate was public, after an edit moved it: the leak words, and the edited row comes back', () => {
      eq(Q.legacyBefore, { fields: [{ key: 'km', value: 11 }, { key: 'hr', value: 120 }], part: false })
      eq(Q.legacyRevert.said, [Q.LEAK])
      eq(fieldsAt(Q.legacyRevert, TC.entry), [{ key: 'km', value: 75 }])
      eq(fieldsAt(Q.legacyRevert, TC.entryPart), [{ key: 'hr', value: 120 }])
      eq([Q.legacyRow?.part?.value?.fields, Q.legacyRow?.part?.entryFields], [[{ key: 'hr', value: 120 }], [{ key: 'km', value: 75 }]])
      ok(!JSON.stringify(Q.legacyRevert.queued.filter((o) => !o.space)).includes('"hr"'), 'Heart rate in no public write')
    })
  })
}
if (!storeSkipped) {
  const { RUN, WALK, SWIM, BODY, HOME, RESTING, PULSE, CREW, DESCRIPTOR, LEGACY, MINE, THEIRS, GONE, DASH } = A
  const LEAK = 'A change that would have made private space data public wasn’t saved.'
  const GROUP_WORDS = 'A tracker in a group or circle can’t be in an area.'
  const ops = (r) => (r?.queued || []).map((o) => [o.type, o.collection, o.rkey, o.space || null])
  const at = (r, collection) => (r?.queued || []).find((o) => o.collection === collection) || null
  const noSpaceInPublic = (r) => [...(r?.queued || []), ...(r?.sent || [])].filter((o) => !o.space).every((o) => !JSON.stringify(o.record || {}).includes('space/did:'))
  const partKey = (rkey) => `${ME}::${PERS}::${TC.folderPart}::${rkey}`
  const FP = TC.folderPart
  const F = TC.folder

  group('the store: an area’s part is read with the space data, held, and swept (D-27)', () => {
    check('it ran', () => eq(A.threw, undefined))
    check('a whole load: the part in folderParts, read whole this session, never in folders', () => {
      eq(A.loaded, true)
      eq(A.load.parts, [[`${PERS}/${ME}/${FP}/body`, 'body', PERS]])
      ok(Number.isFinite(A.load.partsAt), String(A.load.partsAt))
      eq(A.load.folders, [DESCRIPTOR, BODY, HOME].sort())
      eq(A.load.noPartFolder, true)
      eq(A.load.bodyMembers, [RUN, WALK], 'the folder stays the public record')
    })
    check('areaMembersOf joins the two: the part’s order, the private ones marked', () => {
      eq(A.load.order, [RUN, RESTING, WALK, PULSE])
      eq(A.load.priv, [RESTING, PULSE])
      eq(A.load.unavailable, [])
    })
    check('folderPartOf and areaGateFor', () => {
      eq([A.load.partOf, A.load.homePart], [`${PERS}/${ME}/${FP}/body`, null])
      eq(A.load.gates, ['ready', 'ready'], 'Home has no part, but the parts were read whole')
    })
    check('areasContaining finds a private tracker through the part; a group’s tracker in none; foldersContaining as before', () => {
      eq(A.load.containing, [[BODY], [BODY], [HOME], []])
      eq(A.load.foldersContaining, [])
    })
    check('a group’s descriptor is never an area', () => ok(!A.load.containing.flat().includes(DESCRIPTOR)))
    check('getAreaPartsState: where parts go, read, reachable, the private trackers read; one frozen object', () => {
      eq(A.load.partsState, { partSpace: PERS, read: true, reachable: true, privateRead: true })
      eq([A.load.stable, A.load.frozen, A.load.used], [true, true, true])
    })
    check('the snapshot keeps folderParts, never folderPartsAt', () => {
      eq((A.cache.folderParts || []).map((p) => p.rkey), ['body'])
      eq('folderPartsAt' in A.cache, false)
    })
    check('a cold start paints the snapshot’s parts; folderPartsAt waits for this session', () => eq(A.cold, { parts: ['body'], partsAt: null }))
    check('deriveLeveling is unchanged by parts (folders only)', () => eq(A.level[0], A.level[1]))
    check('the export carries folderParts, after entryParts', () => {
      eq(A.export.folderParts, A.exportParts)
      const keys = Object.keys(A.export)
      eq(keys.indexOf('folderParts'), keys.indexOf('entryParts') + 1)
      eq(A.export.folders.map((f) => f.uri).sort(), A.load.folders, 'folders are the public records (and the descriptor)')
    })
    check('a partial load (the folders didn’t read) sweeps no part', () => eq(A.sweepPartial, []))
    check('a load whose part read failed sweeps no part', () => eq(A.sweepUnread, []))
    check('one whole load leaves the orphan out (its folder gone), and deletes none', () => eq(A.sweepFirst, { deletes: [], held: ['body'] }))
    check('the next one deletes it, never Body’s', () => {
      eq(A.sweepWhole, [['delete', 'old', PERS]])
      eq(A.sweepHeld, ['body'])
      eq(A.sweepLeft, ['body'])
    })
    check('a failed part read holds the parts, keeps folderPartsAt, and the load still lands', () => eq(A.held, { parts: ['body'], partsAt: true, moved: true, gate: 'ready' }))
    check('after four loads whose part read failed, one failed space tracker read holds the tracker and loadedAt (never in the streak)', () => {
      eq([A.streakBefore.resting, A.streakAfter.resting], [true, true])
      eq(A.streakAfter.loadedAt, A.streakBefore.loadedAt)
    })
    check('a queued part survives a load (LIST_SLICE)', () => {
      eq(A.survives.part, [SWIM, RESTING])
      eq(A.survives.queued, [['put', 'home', PERS]])
    })
  })

  group('the store: an area’s members split between the folder and its part', () => {
    check('createFolder with Resting: the folder lists Run, the part the whole order, after it', () => {
      const f = at(A.create, F)
      const p = at(A.create, FP)
      eq(ops(A.create), [
        ['put', F, f.rkey, null],
        ['put', FP, f.rkey, PERS],
      ])
      eq(f.record.members, [RUN])
      eq(p.key, partKey(f.rkey))
      ok(p.ts > f.ts, `part ${p.ts}, folder ${f.ts}`)
      eq(p.record, { $type: FP, folder: `at://${ME}/${F}/${f.rkey}`, members: [RUN, RESTING], createdAt: f.record.createdAt, updatedAt: f.record.createdAt })
      eq(A.create.sent.map((w) => [w.kind, w.collection, w.space || null]), [
        ['put', F, null],
        ['put', FP, PERS],
      ])
      ok(noSpaceInPublic(A.create), 'no space URI in a public write')
    })
    check('an all-public createFolder writes exactly today’s bytes, and no part', () => {
      eq(ops(A.createPublic).length, 1)
      const r = at(A.createPublic, F).record
      eq(Object.keys(r), ['$type', 'visibility', 'members', 'name', 'createdAt', 'updatedAt'])
      eq([r.$type, r.visibility, r.members, r.name, r.createdAt === r.updatedAt], [F, 'unlisted', [RUN, WALK], 'Legs', true])
    })
    check('a group’s tracker is left out of the folder, said once', () => {
      eq(at(A.createGroup, F).record.members, [RUN])
      eq(ops(A.createGroup).length, 1)
      eq(A.createGroup.said, [GROUP_WORDS])
    })
    check('setAreaMembers: the public subsequence to the folder, the whole order to the part', () => {
      eq(A.reorder.got, { ok: true, refused: [] })
      eq(ops(A.reorder), [
        ['put', F, 'body', null],
        ['put', FP, 'body', PERS],
      ])
      eq(at(A.reorder, F).record.members, [WALK, RUN])
      eq(at(A.reorder, FP).key, partKey('body'))
      eq(at(A.reorder, FP).record.members, [WALK, RESTING, RUN, PULSE])
      eq(at(A.reorder, FP).record.createdAt, T0, 'the part’s createdAt kept')
      ok(at(A.reorder, FP).record.updatedAt > T0, 'updatedAt stamped')
      ok(noSpaceInPublic(A.reorder))
    })
    check('only the private trackers moved: the part alone, no folder churn', () => {
      eq(ops(A.partOnly), [['put', FP, 'body', PERS]])
      eq(at(A.partOnly, FP).record.members, [WALK, RUN, RESTING, PULSE])
    })
    check('the same order again writes nothing', () => eq([A.same.got, ops(A.same)], [{ ok: true, refused: [] }, []]))
    check('toggleFolderMember on an area: in the joined order, at the end, the private trackers kept', () => {
      eq(at(A.toggle, F).record.members, [WALK, RUN, SWIM])
      eq(at(A.toggle, FP).record.members, [WALK, RUN, RESTING, PULSE, SWIM])
    })
    check('updateFolder without members: the folder only (the name trimmed), the part untouched', () => {
      eq(ops(A.rename), [['put', F, 'body', null]])
      eq(at(A.rename, F).record.name, 'Body and mind')
      eq(at(A.rename, F).record.members, [WALK, RUN, SWIM])
    })
    check('updateFolder with a name and members (New area’s shape): one folder write, the part as it was', () => {
      eq(ops(A.both), [['put', F, 'body', null]])
      eq(at(A.both, F).record.name, 'Body')
    })
    check('a group’s tracker added to an area: left out, said, nothing else changes', () => eq([A.withGroup.got, ops(A.withGroup), A.withGroup.said], [{ ok: true, refused: [] }, [], [GROUP_WORDS]]))
    check('removing the last private tracker deletes the part it held', () => {
      eq(ops(A.lastPrivate), [['delete', FP, 'body', PERS]])
      eq(A.lastPrivateHeld, null)
    })
    check('a group’s descriptor keeps the raw path, in its space', () => eq(ops(A.descriptor), [['put', F, 'd1', GRP]]))
  })

  group('the store: deleting an area, its Undo, and deleting its trackers', () => {
    check('deleteFolder deletes the folder and the part it held, and returns both for Undo', () => {
      eq(ops(A.del), [
        ['delete', F, 'body', null],
        ['delete', FP, 'body', PERS],
      ])
      eq([A.del.got?.folder?.uri, A.del.got?.part?.rkey], [BODY, 'body'])
      eq(A.delAfter, { folder: false, part: false })
    })
    check('with no part held, a blind delete in the personal space', () => {
      eq(ops(A.blind), [
        ['delete', F, 'home', null],
        ['delete', FP, 'home', PERS],
      ])
      eq(A.blind.got?.part, null)
    })
    check('restoreArea puts both back over the queued deletes (same keys): createdAt kept, updatedAt now', () => {
      eq(ops(A.undo), [
        ['put', F, 'body', null],
        ['put', FP, 'body', PERS],
      ])
      const f = at(A.undo, F).record
      eq([f.members, f.createdAt, f.name], [[RUN, WALK], T0, 'Body'])
      ok(f.updatedAt > T0)
      eq(at(A.undo, FP).key, partKey('body'))
      eq([at(A.undo, FP).record.members, at(A.undo, FP).record.createdAt], [[RUN, RESTING, WALK, PULSE], T0])
      eq([A.undoAfter.members, A.undoAfter.createdAt, A.undoAfter.part?.members], [[RUN, WALK], T0, [RUN, RESTING, WALK, PULSE]])
    })
    check('deleteTracker(Resting): dropped from the part, the folder untouched', () => {
      eq(ops(A.delResting).filter((o) => o[1] === F || o[1] === FP), [['put', FP, 'body', PERS]])
      eq(at(A.delResting, FP).record.members, [RUN, WALK, PULSE])
    })
    check('deleteTracker(Walk), a public member: the folder without it, and the part kept', () => {
      eq(ops(A.delWalk).filter((o) => o[1] === F || o[1] === FP), [
        ['put', F, 'body', null],
        ['put', FP, 'body', PERS],
      ])
      eq(at(A.delWalk, F).record.members, [RUN])
      eq(A.delWalkPart, [RUN, PULSE])
    })
  })

  group('the store: making an area, and one from a template', () => {
    check('createArea: trimmed, no description or icon, each member once, the group’s left out and said', () => {
      const f = at(A.area, F)
      eq(Object.keys(f.record), ['$type', 'visibility', 'members', 'name', 'createdAt', 'updatedAt'])
      eq([f.record.name, f.record.members], ['Mind', [RUN]])
      eq(at(A.area, FP).record.members, [RUN, RESTING])
      eq(A.area.said, [GROUP_WORDS])
    })
    check('quiet: left out without a word', () => eq([at(A.areaQuiet, F).record.members, A.areaQuiet.said], [[RUN], []]))
    check('a description, trimmed', () => eq([at(A.areaDescribed, F).record.description, ops(A.areaDescribed).length], ['Lengths', 1]))
    check('seedArea: the new trackers, then the area in the template’s order, the one you had joining', () => {
      // Tasting lists six; its first three start ticked (D-60), and the
      // Coffee you have joins in its place.
      eq(A.seedDraft, [
        ['coffee-cups', A.seedCoffee],
        ['coffee-log', null],
        ['wine-journal', null],
        ['taste-restaurants', null],
        ['taste-new', null],
        ['coffee-brews', null],
      ])
      const made = A.seed.got.created.map((t) => t.uri)
      eq(A.seed.got.created.map((t) => t.value.name), ['Coffee log', 'Wine journal'])
      eq(ops(A.seed).map((o) => o[1]), [TC.dataset, TC.dataset, F])
      eq(at(A.seed, F).record.members, [A.seedCoffee, made[0], made[1]])
      eq(A.seed.got.folder.value.name, 'Tasting')
    })
  })

  group('the store: where an area’s part can’t be written', () => {
    check('parts not read this session: the gate is loading', () => {
      eq(A.loadingLoaded, true)
      eq([A.loading.gate, A.loading.partsAt, A.loading.loadedAt], ['loading', null, true], 'a failed part read never marks the load partial')
      eq([A.loading.partsState.read, A.loading.partsState.partSpace], [false, PERS])
    })
    check('…a private tracker added is refused, with the words, and nothing written', () => {
      eq(A.loadingAdd.got, { ok: true, refused: [RESTING] })
      eq(ops(A.loadingAdd), [])
      eq(A.loadingAdd.said, ['Resting wasn’t saved in the area: it’s kept in your private space, which hasn’t loaded yet.'])
    })
    check('…but a new area never waits (a new rkey has no part anywhere)', () => eq(ops(A.loadingCreate).map((o) => o[1]), [F, FP]))
    check('spaces off: the held part, its trackers unavailable in their slots, the gate unavailable', () => {
      eq(A.offLoaded, true)
      eq([A.off.parts, A.off.partsAt, A.off.gate], [['body'], null, 'unavailable'])
      eq(A.off.unavailable, [RESTING, PULSE])
      eq(A.off.order, [RUN, RESTING, WALK, PULSE])
      eq(A.off.partsState, { partSpace: null, read: false, reachable: false, privateRead: false })
    })
    check('…an edit writes only the folder; the part is never put or deleted', () => {
      eq(ops(A.offSet), [['put', F, 'body', null]])
      eq(at(A.offSet, F).record.members, [RUN])
      eq(ops(A.offAdd), [])
      eq(A.offAdd.got.refused, [RESTING])
      eq(A.offAdd.said, ['A private tracker wasn’t saved in the area: it’s kept in your private space, which isn’t available here.'])
      eq(ops(A.offCreate), [['put', F, ops(A.offCreate)[0]?.[2], null]])
      eq(at(A.offCreate, F).record.members, [RUN])
    })
    check('spaces work and there is no personal space: no part can exist, read whole', () => {
      eq(A.noPersLoaded, true)
      eq(A.noPers, { read: true, parts: 0, gate: 'unavailable', privateRead: true })
    })
  })

  group('the store: the last private tracker taken out before the parts are read', () => {
    check('the part held goes, as before', () => {
      eq([A.takeOut.read, A.takeOut.order], [false, [RUN, RESTING]])
      eq(ops(A.takeOutRun), [['delete', FP, 'body', PERS]])
    })
    check('its Undo is not refused: the part comes back whole, with when it was made', () => {
      eq(A.takeOutGate, ['ready', 'loading'], 'this area’s part is known gone; another’s still waits to be read')
      eq([A.takeOutUndo.got, A.takeOutUndo.said], [{ ok: true, refused: [] }, []])
      eq(ops(A.takeOutUndo), [['put', FP, 'body', PERS]])
      eq(A.takeOutAfter.members, [RUN, RESTING])
      eq([A.takeOutAfter.part?.members, A.takeOutAfter.part?.createdAt], [[RUN, RESTING], A.takeOut.prior.createdAt])
      eq(A.takeOutAfter.host?.members, [RUN, RESTING], 'and on the host')
    })
    check('the same with the delete not sent yet', () => {
      eq([A.takeOutBoth.got, A.takeOutBoth.said], [{ ok: true, refused: [] }, []])
      eq(ops(A.takeOutBoth), [['put', FP, 'body', PERS]])
    })
    check('the area deleted then: only the folder, no part delete sent blind', () => eq(ops(A.takeOutDel), [['delete', F, 'body', null]]))
    check('the next session waits for the parts again', () => eq(A.takeOutLater, 'loading'))
  })

  group('the store: deleting an area where its part can’t be written (docs/SPACES.md “Areas”)', () => {
    check('before the parts are read (no part held): only the folder’s delete, and Undo only the folder’s put', () => {
      eq(A.loadDelGate, 'loading')
      eq(ops(A.loadDel), [['delete', F, 'body', null]])
      eq(A.loadDel.got?.part, null)
      eq(ops(A.loadUndo), [['put', F, 'body', null]])
      eq(A.loadPartLeft, [['body', [RUN, RESTING, WALK, PULSE]]], 'the part on the host is intact')
    })
    check('spaces off, a part held: a move queues only the folder, and the copy here takes the order (its stamps kept)', () => {
      eq(A.offMoveGate, 'unavailable')
      eq(A.offMove.got, { ok: true, refused: [] })
      eq(ops(A.offMove), [['put', F, 'body', null]])
      eq(at(A.offMove, F).record.members, [WALK, RUN])
      eq(A.offMoveCopy?.members, [WALK, RESTING, RUN, PULSE])
      eq([A.offMoveCopy?.createdAt, A.offMoveCopy?.updatedAt], [T0, T0])
    })
    check('…its delete queues no part delete, and Undo puts the copy back without queuing it', () => {
      eq(ops(A.offDel), [['delete', F, 'body', null]])
      eq(A.offDelHeld, false)
      eq(A.offDel.got?.part?.value?.members, [WALK, RESTING, RUN, PULSE])
      eq(ops(A.offUndo), [['put', F, 'body', null]])
      eq(A.offUndoCopy, [WALK, RESTING, RUN, PULSE])
      eq(A.offPartLeft, [['body', [RUN, RESTING, WALK, PULSE]]], 'the part on the host never touched')
    })
  })

  group('the store: a folder from before the leak rule that names a private tracker', () => {
    check('a rename where the part can be written moves it to the part', () => {
      eq(A.legacyGate, 'ready')
      eq(ops(A.legacyRename), [
        ['put', F, 'legacy', null],
        ['put', FP, 'legacy', PERS],
      ])
      eq([at(A.legacyRename, F).record.name, at(A.legacyRename, F).record.members], ['Older', [RUN]])
      eq(at(A.legacyRename, FP).record.members, [RUN, RESTING])
      ok(noSpaceInPublic(A.legacyRename), 'no space URI in a public write')
    })
    check('before the parts are read: an edit that would drop it is refused, said, nothing queued', () => {
      eq(A.legacyLoadingGate, 'loading')
      eq(A.legacyLoading.got, { ok: false, refused: [RESTING] })
      eq(ops(A.legacyLoading), [])
      eq(A.legacyLoading.said, ['Resting wasn’t saved in the area: it’s kept in your private space, which hasn’t loaded yet.'])
    })
    check('spaces off: refused the same way, with the unavailable words', () => {
      eq(A.legacyOffGate, 'unavailable')
      eq(A.legacyOff.got, { ok: false, refused: [RESTING] })
      eq(ops(A.legacyOff), [])
      eq(A.legacyOff.said, ['A private tracker wasn’t saved in the area: it’s kept in your private space, which isn’t available here.'])
    })
  })

  group('the store: a challenge deleted or left goes from your areas (dropFromAreas)', () => {
    check('the challenges loaded', () => eq(A.chLoaded, { mine: true, parts: [MINE, THEIRS].sort() }))
    check('deleteChallenge: the challenge, then a plain area by its raw members, and an area with a part through the split', () => {
      const q = ops(A.chDel)
      eq(q.filter((o) => o[1] === TC.challenge), [['delete', TC.challenge, 'mine', null]])
      eq(q.filter((o) => o[1] === F || o[1] === FP).sort(), [
        ['put', F, 'body', null],
        ['put', F, 'home', null],
        ['put', FP, 'body', PERS],
      ].sort())
      const folderAt = (rkey) => (A.chDel.queued || []).find((o) => o.collection === F && o.rkey === rkey)?.record
      eq(folderAt('home')?.members, [SWIM, THEIRS])
      eq(folderAt('body')?.members, [RUN, WALK])
      eq(at(A.chDel, FP).record.members, [RUN, RESTING, WALK, PULSE])
      ok(noSpaceInPublic(A.chDel), 'no space URI in a public write')
    })
    check('leaving your own challenge leaves your areas as they are', () => {
      eq(ops(A.chLeaveMine), [['delete', TC.challengeParticipant, 'p1', null]])
    })
    check('leaving someone else’s takes it out of the area holding it', () => {
      eq(ops(A.chLeaveTheirs), [
        ['delete', TC.challengeParticipant, 'p2', null],
        ['put', F, 'home', null],
      ])
      eq(at(A.chLeaveTheirs, F).record.members, [SWIM, MINE])
    })
  })

  group('the store: a plain area’s raw writes, as before areas (68360fd)', () => {
    const shape = (before, members) => JSON.stringify({ ...before, members, $type: F, updatedAt: 'T' })
    const asWritten = (r) => JSON.stringify({ ...at(r, F).record, updatedAt: 'T' })
    check('toggleFolderMember keeps a gone tracker and a board, the new one at the end', () => {
      eq(ops(A.oddToggle), [['put', F, 'home', null]])
      eq(at(A.oddToggle, F).record.members, [SWIM, GONE, DASH, RUN])
      eq(asWritten(A.oddToggle), shape(A.oddBefore, [SWIM, GONE, DASH, RUN]), 'byte for byte the old record')
    })
    check('deleteTracker takes only the deleted tracker out', () => {
      eq(ops(A.oddDel).filter((o) => o[1] === F || o[1] === FP), [['put', F, 'home', null]])
      eq(at(A.oddDel, F).record.members, [GONE, DASH, RUN])
      eq(asWritten(A.oddDel), shape({ ...A.oddBefore, members: [SWIM, GONE, DASH, RUN] }, [GONE, DASH, RUN]), 'byte for byte the old record')
    })
  })

  group('the store: an area’s part backstops', () => {
    check('a part with no space, or a group’s: refused with the leak words, nothing queued', () => {
      for (const k of ['nullSpace', 'group']) eq([ops(A.refuse[k]), A.refuse[k].said], [[], [LEAK]], k)
    })
    check('a part naming another folder, without members, or naming another space: refused', () => {
      for (const k of ['wrongRkey', 'noMembers', 'otherSpace']) eq([ops(A.refuse[k]), A.refuse[k].said], [[], [LEAK]], k)
    })
    check('a well-formed part in the personal space is queued', () => eq([ops(A.refuse.fine), A.refuse.fine.said], [[['put', FP, 'body', PERS]], []]))
    check('a public folder naming a space URI: refused, nothing queued', () => eq([ops(A.refuse.publicFolder), A.refuse.publicFolder.said], [[], [LEAK]]))
    check('a descriptor in its group’s space is not refused', () => eq(ops(A.refuse.descriptor), [['put', F, 'd1', GRP]]))
    check('createFolder with a space URI in another field: refused before anything changes', () => {
      eq([A.leakCreate.got, ops(A.leakCreate), A.leakCreate.said], [null, [], [LEAK]])
      eq(A.leakCreateKept, false)
    })
    check('the drain drops a stray part op with no space, never sends it', () => {
      eq([A.drained.sent, A.drained.left], [0, 0])
      ok(A.drained.said.includes(LEAK), JSON.stringify(A.drained.said))
    })
  })

  group('the store: signed out, every area action refuses', () => {
    check('setAreaMembers, createArea, seedArea, restoreArea, toggleFolderMember, deleteFolder', () => {
      eq([A.noAccount.set, A.noAccount.create, A.noAccount.seed, A.noAccount.restore, A.noAccount.toggle, A.noAccount.del], [{ ok: false, refused: [] }, null, { folder: null, created: [] }, null, { ok: false, refused: [] }, undefined])
    })
    check('the readers read nothing', () => {
      eq([A.noAccount.partOf, A.noAccount.containing, A.noAccount.members, A.noAccount.partSpace, A.noAccount.gate], [null, [], 0, null, 'unavailable'])
    })
    check('nothing queued, nothing said', () => eq([A.noAccount.ops, A.noAccount.said], [0, 0]))
  })
}
if (!storeSkipped) {
  const E = TC.entry
  const PT = TC.entryPart
  const entryKey = (rkey) => `${ME}::${E}::${rkey}`
  const partKey = (rkey) => `${ME}::${PERS}::${PT}::${rkey}`
  const puts = (r, c = E) => r.queued.filter((o) => o.type === 'put' && o.collection === c)
  const dels = (r, c = PT) => r.queued.filter((o) => o.type === 'delete' && o.collection === c)
  const PINNED = ['$type', 'tracker', 'trackerKind', 'date', 'startedAt', 'endedAt', 'fields', 'route', 'visibility', 'auto', 'backfill', 'createdAt']
  const inPinnedOrder = (rec) => {
    const keys = Object.keys(rec)
    const order = keys.map((k) => PINNED.indexOf(k))
    return order.every((i) => i >= 0) && order.every((i, n) => n === 0 || i > order[n - 1])
  }
  const LEAK = 'A change that would have made private space data public wasn’t saved.'
  // The least distance along the original track from either of its ends to
  // where the stored line's first or last point lies (the trim, measured).
  const alongFromEnds = (track, polyline) => {
    const pts = RO.decodePolyline(polyline)
    const cum = [0]
    for (let i = 1; i < track.length; i++) cum.push(cum[i - 1] + RO.haversine(track[i - 1], track[i]))
    const total = cum[cum.length - 1]
    const nearestAlong = (p) => {
      let best = Infinity
      let at = 0
      for (let i = 0; i < track.length; i++) {
        const d = RO.haversine(track[i], p)
        if (d < best) (best = d), (at = cum[i])
      }
      return Math.min(at, total - at)
    }
    return Math.min(nearestAlong(pts[0]), nearestAlong(pts[pts.length - 1]))
  }

  group('the store: an imported workout’s route (D-28, P8.6)', () => {
    check('it ran', () => eq(RT.threw, undefined))
    check('the world loaded: Running, Cycling, the parts read, c1 joined with its part', () => eq(RT.loaded, { running: true, cycling: true, partsAt: true, c1Part: true }))
    check('routeWriteState: public, private, none for a plain form; by uri; null for nothing', () => eq(RT.states, { running: 'public', cycling: 'private', lift: null, byUri: 'private', none: null }))
    check('heldEntryRkeys: every rkey and its tracker, the same Map until the entries change', () => {
      eq([RT.held.same, RT.held.else, RT.held.c1, RT.held.size], [true, RT.RUNNING, RT.CYCLING, 3])
      eq(RT.heldAfter, { changed: true, r2: RT.RUNNING })
    })
  })

  group('the store: a public import puts the trimmed route in the entry', () => {
    const r = RT.pub
    const rec = puts(r)[0]?.record
    check('one entry put at the import rkey, nothing else', () => {
      eq(r.got, { ok: true, written: [RT.RK.r2], skipped: [], routes: 'kept' })
      eq(r.queued.map((o) => o.key), [entryKey(RT.RK.r2)])
    })
    check('the record, key for key as pinned', () => {
      eq(Object.keys(rec), ['$type', 'tracker', 'trackerKind', 'date', 'startedAt', 'endedAt', 'fields', 'route', 'visibility', 'auto', 'createdAt'])
      eq([rec.tracker, rec.trackerKind, rec.date, rec.startedAt, rec.endedAt, rec.visibility, rec.auto, rec.createdAt], [RT.RUNNING, 'dataset', '2026-10-10', '2026-10-10T07:00:00.000Z', '2026-10-10T08:00:00.000Z', 'public', true, '2026-10-10T07:00:00.000Z'])
      ok(!('backfill' in rec), 'started two hours before the import: not backfill')
      ok(!('value' in rec) && !('note' in rec) && !('images' in rec), 'no value (R15), no note, no photos')
    })
    check('the columns the tracker has on (Running has no cadence)', () => eq(rec.fields, [{ key: 'distance', value: 10200000 }, { key: 'moving', value: 3130 }, { key: 'hr', value: 148 }]))
    check('the route is exactly { polyline, trimmed: 500 }, the trim held against the full track', () => {
      eq(rec.route, RT.pubRoute)
      eq(Object.keys(rec.route), ['polyline', 'trimmed'])
      eq(rec.route.trimmed, 500)
      ok(alongFromEnds(RT.tracks.a, rec.route.polyline) >= 500, `nearest stored point to an end, along the path: ${alongFromEnds(RT.tracks.a, rec.route.polyline)}`)
      ok(RO.decodePolyline(rec.route.polyline).length <= 500, 'at most 500 points')
    })
    check('the store holds it; the PDS gets it', () => {
      eq(RT.pubRow?.value, rec)
      eq(r.sent.map((w) => [w.kind, w.collection, w.rkey]), [['put', E, RT.RK.r2]])
    })
  })

  group('the store: a private import puts the route only in the part, after the entry', () => {
    const r = RT.priv
    check('both written, routes kept', () => eq(r.got, { ok: true, written: [RT.RK.c2, RT.RK.c3], skipped: [], routes: 'kept' }))
    check('the entries carry no route and no Heart rate; a part each at did::personal::entryPart::rkey', () => {
      eq(r.queued.map((o) => o.key).sort(), [entryKey(RT.RK.c2), entryKey(RT.RK.c3), partKey(RT.RK.c2), partKey(RT.RK.c3)].sort())
      for (const o of puts(r)) {
        ok(!('route' in o.record), `no route in entry ${o.rkey}`)
        ok(!o.record.fields.some((f) => f.key === 'hr'), `no Heart rate in entry ${o.rkey}`)
        ok(inPinnedOrder(o.record), `pinned key order: ${Object.keys(o.record)}`)
        eq(o.record.backfill, true, 'started more than 48 hours before the import: backfill')
      }
      eq(Object.keys(puts(r).find((o) => o.rkey === RT.RK.c3).record), ['$type', 'tracker', 'trackerKind', 'date', 'startedAt', 'fields', 'visibility', 'auto', 'backfill', 'createdAt'], 'no endedAt when the file has none')
    })
    check('each part: its private values and its route; a route-only part has fields: []', () => {
      const p2 = puts(r, PT).find((o) => o.rkey === RT.RK.c2)
      const p3 = puts(r, PT).find((o) => o.rkey === RT.RK.c3)
      eq([p2.space, p3.space], [PERS, PERS])
      eq(Object.keys(p2.record), ['$type', 'entry', 'tracker', 'fields', 'route', 'createdAt'])
      eq([p2.record.entry, p2.record.tracker, p2.record.fields, p2.record.route], [`at://${ME}/${E}/${RT.RK.c2}`, RT.CYCLING, [{ key: 'hr', value: 139 }], RT.privRoutes.c])
      eq([p3.record.fields, p3.record.route], [[], RT.privRoutes.d])
      ok(!('trimmed' in p2.record.route), 'a private route is whole (simplified), not trimmed')
    })
    check('each part is queued after its entry, and sent after it', () => {
      for (const rkey of [RT.RK.c2, RT.RK.c3]) {
        const e = r.queued.find((o) => o.key === entryKey(rkey))
        const pt = r.queued.find((o) => o.key === partKey(rkey))
        ok(pt.ts > e.ts, `ts ${pt.ts} > ${e.ts}`)
        const ei = r.sent.findIndex((w) => w.collection === E && w.rkey === rkey)
        const pi = r.sent.findIndex((w) => w.collection === PT && w.rkey === rkey)
        ok(ei >= 0 && pi > ei, `sent order ${ei} then ${pi}`)
        eq(r.sent[pi].space, PERS)
      }
    })
    check('the store joins them: the owner reads the route through the part, never in the value', () => {
      eq(FPv.routeOf(RT.privRow), RT.privRoutes.c)
      ok(!('route' in RT.privRow.value), 'the value has no route')
      eq(RT.privRow.value.fields.map((f) => f.key), ['distance', 'moving', 'hr'])
      eq(FPv.routeOf(RT.privRow3), RT.privRoutes.d)
    })
    check('the snapshot holds the private route only in a part (P8.3’s precedent)', () => {
      const snap = JSON.parse(RT.snapshot)
      const entries = JSON.stringify(Object.values(snap.entriesByTracker).flat().map((e) => e.value))
      ok(!entries.includes(RT.privRoutes.c.polyline), 'no entry value holds it')
      ok(snap.entryParts.some((p) => p.value?.route?.polyline === RT.privRoutes.c.polyline), 'a part does')
    })
    check('never a post, a composer or a haptic; one hand log is (the detector works)', () => {
      eq([RT.shareAfterImport, RT.shareAfterPrivate, RT.vibrations], [null, null, 0])
      ok(RT.shareAfterHandLog != null, 'a hand log bumps the auto-share cadence')
      eq([RT.pub.said, RT.priv.said], [[], []], 'no toast')
    })
  })

  group('the store: what an import skips', () => {
    const r = RT.skip
    check('an rkey another tracker holds: elsewhere, naming it; bad rkeys, days and fields: invalid', () => {
      eq(r.got.ok, false)
      eq(r.got.written, [])
      eq(r.got.skipped.map((x) => [x.reason, x.trackerUri ?? null]), [['elsewhere', RT.RUNNING], ['invalid', null], ['invalid', null], ['invalid', null]])
      eq(r.got.skipped[0].rkey, RT.RK.rElse)
      eq(r.got.skipped[1].rkey, 'not-a-tid')
    })
    check('nothing queued for any of them', () => eq(r.queued, []))
    check('a route of the wrong shape (a full track riding along) is written nowhere', () => {
      const f = RT.fullTrack
      eq([f.got.ok, f.got.routes], [true, 'none'])
      eq(puts(f, PT), [], 'no part: nothing private to keep')
      ok(!puts(f).some((o) => 'route' in o.record || 'points' in o.record), 'no route, no points in the entry')
    })
  })

  group('the store: a re-import upserts the same rkey', () => {
    check('the same rkey, one row; the part put again, its createdAt kept, stamped with the import’s time', () => {
      const r = RT.reimport
      eq(r.got, { ok: true, written: [RT.RK.c2], skipped: [], routes: 'kept' })
      eq(r.queued.map((o) => o.key).sort(), [entryKey(RT.RK.c2), partKey(RT.RK.c2)].sort())
      eq(RT.reimportRows, 1)
      const p = puts(r, PT)[0].record
      eq([p.createdAt, p.updatedAt, p.route], ['2026-10-12T07:00:00.000Z', '2026-10-21T09:00:00.000Z', RT.privRoutes.c])
      eq(puts(r)[0].record.backfill, true, 'the held row keeps its own flag')
    })
    check('private to Public: the hand note and old backfill kept, the route kept in its part, none in the entry', () => {
      const r = RT.stale
      eq(RT.c1Before, { note: 'Felt strong', part: true })
      eq(r.got, { ok: true, written: [RT.RK.c1], skipped: [], routes: 'kept' })
      const rec = puts(r)[0].record
      eq([rec.note, rec.backfill, 'route' in rec], ['Felt strong', true, false])
      eq(Object.keys(rec), ['$type', 'tracker', 'trackerKind', 'date', 'startedAt', 'fields', 'visibility', 'auto', 'backfill', 'createdAt', 'note'], 'the note appended after the pinned keys')
      eq(rec.fields.map((f) => f.key), ['distance', 'moving', 'hr'], 'Heart rate public now: in the entry')
      eq(dels(r), [], 'the part holding the route is never deleted')
      const p = puts(r, PT)
      eq(p.map((o) => o.space), [PERS])
      eq(p[0].record, { ...RT.c1Part, fields: [], updatedAt: '2026-10-05T08:00:00.000Z' }, 'no private value left: the part put with fields: [] and its route')
      eq([RT.staleParts, FPv.routeOf(RT.staleRow)], [1, RT.C1_ROUTE])
      ok(!JSON.stringify(r.queued.filter((o) => !o.space)).includes(RT.C1_ROUTE.polyline), 'the private route is in no public op')
      ok(!JSON.stringify(r.queued).includes(RT.staleRoute.polyline), 'the file’s route is written nowhere')
    })
    check('private to Off: each part put again with its route (Heart rate kept beside it), none deleted, no route in an entry', () => {
      const r = RT.offReimport
      eq(r.got, { ok: true, written: [RT.RK.c2, RT.RK.c3], skipped: [], routes: 'none' })
      eq(dels(r), [])
      for (const o of puts(r)) ok(!('route' in o.record) && !o.record.fields.some((f) => f.key === 'hr'), `nothing private in entry ${o.rkey}`)
      const p2 = puts(r, PT).find((o) => o.rkey === RT.RK.c2)
      const p3 = puts(r, PT).find((o) => o.rkey === RT.RK.c3)
      eq([p2?.space, p2?.record.fields, p2?.record.route], [PERS, [{ key: 'hr', value: 139 }], RT.privRoutes.c])
      eq([p3?.space, p3?.record.fields, p3?.record.route], [PERS, [], RT.privRoutes.d])
      eq([p2.record.updatedAt, p3.record.updatedAt], ['2026-10-22T09:00:00.000Z', '2026-10-22T09:00:00.000Z'])
      eq(RT.offRows, { c2: RT.privRoutes.c, c3: RT.privRoutes.d }, 'the store rows keep them')
    })
    check('Public to private: the entry put again with its public route as stored, no part made, the file’s route nowhere', () => {
      const r = RT.pubToPriv
      eq(r.got, { ok: true, written: [RT.RK.r2], skipped: [], routes: 'kept' })
      eq(r.queued.map((o) => o.key), [entryKey(RT.RK.r2)])
      eq(puts(r)[0].record.route, RT.pubRoute)
      eq(r.said, [], 'no refusal')
      eq(RT.pubToPrivRow?.value?.route, RT.pubRoute)
      ok(!('part' in (RT.pubToPrivRow || {})), 'no part joined')
      ok(!JSON.stringify(r.queued).includes(RT.privA.polyline), 'the file’s whole route is written nowhere')
    })
  })

  group('the store: edits, deletes and Undo of a routed row', () => {
    check('a note-only edit keeps the part (no part op), the entry carries no route', () => {
      const r = RT.noteEdit
      eq(r.got, { ok: true })
      eq(r.queued.map((o) => [o.type, o.collection]), [['put', E]])
      eq(r.queued[0].record.note, 'Windy')
      ok(!('route' in r.queued[0].record), 'no route')
      eq(FPv.routeOf(RT.noteRow), RT.privRoutes.d, 'the store row keeps its part’s route')
    })
    check('deleteRow deletes the part with the entry; Undo puts both back, the route in the part', () => {
      eq(RT.del.queued.map((o) => [o.type, o.collection, o.space]).sort(), [['delete', E, null], ['delete', PT, PERS]].sort())
      eq(RT.undo.queued.map((o) => [o.type, o.collection, o.space]).sort(), [['put', E, null], ['put', PT, PERS]].sort())
      eq(puts(RT.undo, PT)[0].record.route, RT.undoRoute)
      ok(!('route' in puts(RT.undo)[0].record), 'the entry comes back without it')
      eq(FPv.routeOf(RT.undoRow), RT.undoRoute)
    })
    check('an old public route after routes went private: an edit, a flip, a delete and its Undo keep it as stored', () => {
      for (const [what, r] of [['edit', RT.oldNote], ['flip', RT.oldVis], ['undo', RT.oldUndo]]) {
        const o = puts(r)[0]
        ok(o && JSON.stringify(o.record.route) === JSON.stringify(RT.oldRoute), `${what}: the route as stored (${JSON.stringify(o?.record?.route)?.slice(0, 40)})`)
        eq(r.said, [], `${what}: no refusal`)
      }
      eq(puts(RT.oldNote)[0].record.note, 'Hilly')
      eq(puts(RT.oldVis)[0].record.visibility, 'unlisted')
      eq(RT.oldRow?.value?.route, RT.oldRoute)
      eq(RT.oldDel.queued.map((o) => [o.type, o.collection, o.space]), [['delete', E, null]], 'private routes now, no part held: the entry’s delete alone (never blind)')
    })
    check('a copy carrying a route the stored entry never had is refused, and nothing changes', () => {
      eq(RT.forged.got, { ok: false })
      eq(RT.forged.queued, [])
      eq(RT.forged.said, [LEAK])
      ok(RT.forgedKept, 'the store row is as it was')
    })
  })

  group('the store: the route backstop at enqueue', () => {
    const queuedOne = (r) => puts(r).length === 1 && r.said.length === 0
    const refused = (r) => r.queued.length === 0 && r.said.includes(LEAK)
    check('a public entry carrying a route is refused on private routes, routes off, or an unknown tracker', () => {
      for (const k of ['privateRoutes', 'offRoutes', 'unknown']) ok(refused(RT.bs[k]), k)
    })
    check('…and on Public routes unless it is trimmed by at least 500 m', () => {
      for (const k of ['untrimmed', 'short', 'privateRoute']) ok(refused(RT.bs[k]), k)
      ok(queuedOne(RT.bs.publicOk), 'a trimmed route passes')
    })
    check('the route the stored entry already carried passes (priorRoute); another one does not', () => {
      ok(queuedOne(RT.bs.priorHeld), 'held')
      ok(refused(RT.bs.priorOther), 'other')
    })
    check('a record without a route passes exactly as before', () => {
      ok(queuedOne(RT.bs.noRoute), 'Cycling')
      ok(queuedOne(RT.bs.noRouteLift), 'Lift')
    })
  })

  group('the store: where the part can’t be written, no route anywhere', () => {
    check('spaces off: Cycling’s routes are unavailable, Running’s still public', () => eq(RT.offStates, { cycling: 'unavailable', running: 'public' }))
    check('both rows written without a route and without Heart rate; routes unavailable', () => {
      const r = RT.off
      eq([r.got.ok, r.got.written.length, r.got.routes], [true, 2, 'unavailable'])
      eq(r.queued.map((o) => o.collection), [E, E])
      for (const o of r.queued) ok(!('route' in o.record) && !o.record.fields.some((f) => f.key === 'hr'), `nothing private in ${o.rkey}`)
    })
    check('said once for the batch, naming the column', () => eq(RT.off.said, ['Average heart rate wasn’t saved: it’s kept in your private space, which isn’t available here.']))
    check('a space check not settled: nothing written, routes loading; Public routes still import', () => {
      eq(RT.checkingState, 'loading')
      eq(RT.checking.got, { ok: false, written: [], skipped: [], routes: 'loading' })
      eq(RT.checking.queued, [])
      eq([RT.checkingPublic.got.ok, RT.checkingPublic.got.routes, puts(RT.checkingPublic).length], [true, 'kept', 1])
    })
  })

  group('the store: parts not read this session (deleteRow and an import never blind; deleteTracker’s blind deletes, never for Public routes)', () => {
    check('the parts were not read, c2 not joined', () => eq([RT.unread.partsAt, RT.unread.c2part], [null, false]))
    check('deleteRow with the parts unread leaves the part (an Undo finds it); on Public routes never', () => {
      eq(dels(RT.blindRow), [])
      eq([RT.c2Before, RT.c2After], [true, true], 'the host still holds c2’s part')
      eq(dels(RT.publicRow), [])
    })
    check('an import with no part to put, its parts unread, deletes none (a part it doesn’t hold is left: never blind)', () => {
      const r = RT.blindImport
      eq([r.got.ok, r.got.routes], [true, 'none'])
      eq(dels(r), [])
    })
    check('a held row whose part may be there unread: the entry alone, no route placed, the part neither put nor deleted', () => {
      const r = RT.unknownImport
      eq([r.got.ok, r.got.written, r.got.routes], [true, [RT.RK.c3], 'none'])
      eq(r.queued.map((o) => o.key), [entryKey(RT.RK.c3)])
      const rec = puts(r)[0].record
      ok(!('route' in rec) && !rec.fields.some((f) => f.key === 'hr'), 'nothing private in the entry')
      eq(r.said, ['Average heart rate wasn’t saved: it’s kept in your private space, which hasn’t loaded yet.'])
    })
    check('deleteTracker: a blind part delete for each of Cycling’s rows, none for Running’s', () => {
      eq(dels(RT.delTracker).map((o) => o.rkey).sort(), [...RT.cyclingRkeys].sort())
      ok(dels(RT.delTracker).every((o) => o.space === PERS), 'in the personal space')
      eq(dels(RT.delPublicTracker), [], 'Public routes: no part to reach for')
      eq(dels(RT.delPublicTracker, E).length, RT.runningRkeys.length, 'its entries go')
    })
    check('signed out: refused, nothing queued', () => {
      eq(RT.signedOut.got, { ok: false, written: [], skipped: [], routes: 'none' })
      eq(RT.signedOut.queued, [])
    })
  })

  group('the store: the full track never leaves memory', () => {
    const all = RT.allOps || []
    check('every op ran through these cases', () => ok(all.length > 30, `${all.length} ops`))
    check('no op carries a time, height, heart-rate or points array, nor a lat/lon', () => {
      for (const o of all) {
        const j = JSON.stringify(o.record || {})
        ok(!/"(time|times|ele|elevation|hr|points|lat|lon|track)":\s*\[/.test(j), `${o.key}: an array of the track`)
        ok(!/"(lat|lon)":/.test(j), `${o.key}: a position`)
      }
    })
    check('no route in any op decodes to more than 500 points, and every public one is trimmed', () => {
      for (const o of all) {
        const route = o.record?.route
        if (!route) continue
        ok(RO.decodePolyline(route.polyline).length <= 500, `${o.key}: ${RO.decodePolyline(route.polyline).length} points`)
        if (o.collection === E) ok(route.trimmed >= 500, `${o.key}: a public route trimmed`)
        else eq(o.space, PERS, 'a private route only in the personal space')
      }
    })
    check('nor does the snapshot (the store never held one)', () => {
      ok(RT.snapshot.length > 0, 'a snapshot was written')
      ok(!/"(time|times|ele|points|track)":\s*\[/.test(RT.snapshot) && !/"(lat|lon)":/.test(RT.snapshot), 'no track in the snapshot')
    })
    check('no private route in any public record', () => {
      const privs = [RT.privRoutes.c.polyline, RT.privRoutes.d.polyline, RT.C1_ROUTE.polyline]
      for (const o of all.filter((x) => !x.space)) for (const pl of privs) ok(!JSON.stringify(o.record || {}).includes(pl), `${o.key} carries a private route`)
    })
  })
}
if (!storeSkipped) {
  const E = TC.entry
  const PT = TC.entryPart
  group('the store: a part whose entry is gone is kept and ignored (there is no sweep)', () => {
    check('it ran', () => eq(SW.threw, undefined))
    check('an entry not listed yet (another device’s put): its part is kept, and no entry is asked about', () => {
      eq(SW.race.asked, [])
      eq(SW.race.writes, [])
      eq([SW.race.onHost, SW.race.held, SW.race.joined], [true, true, false])
    })
    check('entries gone on the host: after a whole load their parts are kept, never joined, never deleted (a route-only part too)', () => {
      eq(SW.gone, { asked: [], writes: [], onHost: [true, true], held: [true, true], rows: [false, false], partsAt: true })
    })
    check('…and after more whole loads, r1 (its entry here) still joined', () =>
      eq(SW.goneLater, { asked: [], writes: [], onHost: [true, true], held: [true, true], kept: [true, true, true] }))
    check('…and in the next session, and on a cold sign-in', () => eq(SW.goneSessions, { asked: [], writes: [], onHost: [true, true], held: [true, true] }))
    check('the entry back (another device’s Undo, landing late): the part joins it, its value whole', () => eq(SW.goneBack, { joined: true, hr: 160 }))
    check('a row deleted here with the parts unread: no part delete, the part kept', () => {
      eq(SW.hereUnread, { partsAt: null, joined: false })
      eq(SW.hereSame, { partsAt: true, asked: [], writes: [], onHost: true })
      eq(SW.hereSame2, { asked: [], onHost: true })
    })
    check('…so its Undo finds the part joined again', () => eq(SW.hereUndo, { joined: true, hr: 150, onHost: true }))
    check('…and with no Undo, the next session keeps it too', () => eq(SW.nextSession, { asked: [], writes: [], onHost: true, held: true }))
  })
  group('the store: deleteRow deletes only a part it holds (never blind)', () => {
    check('the parts read whole, a row whose part this device doesn’t hold', () => eq(SW.notHeld, { partsAt: true, row: true, joined: false, held: false }))
    check('deleteRow queues only the entry’s delete', () => eq(SW.notHeldDel, [['delete', E, 'r7', null]]))
    check('…the host keeps the part', () => eq(SW.notHeldHost, { entry: false, part: [{ key: 'hr', value: 171 }] }))
    check('…so Undo puts the entry back alone, and a whole load joins the part, its value whole', () => {
      eq(SW.notHeldUndo, [['put', E, 'r7', null]])
      eq(SW.notHeldBack, { joined: true, hr: 171 })
    })
    check('a part held only in the parts list (its row the public entry alone): deleted with the row', () => {
      eq(SW.listed, { joined: false, held: true, fields: ['km'] })
      eq(SW.listedDel.sort(), [['delete', E, 'r2', null], ['delete', PT, 'r2', PERS]].sort())
    })
    check('…and its Undo puts that part back', () => {
      eq(SW.listedUndo.sort(), [['put', E, 'r2', null], ['put', PT, 'r2', PERS]].sort())
      eq(SW.listedBack, { joined: true, hr: 160, host: [{ key: 'hr', value: 160 }] })
    })
  })
  group('the store: the drain sends a part only after the write it follows', () => {
    check('a note-only edit leaves the part’s op as it was, older than the entry’s now', () => eq(SW.olderPart, { same: true, older: true }))
    check('while the entry’s put keeps failing, no part is sent and both wait', () =>
      eq(SW.failing, { sent: [], tried: true, left: [E, PT], onHost: false }))
    check('then the entry is sent first, the part after it, the private value whole', () => {
      eq(SW.landed.sent, [['put', E], ['put', PT]])
      eq([SW.landed.hr, SW.landed.note, SW.landed.left], [[{ key: 'hr', value: 177 }], 'Windy', 0])
    })
    check('ops queued in any order: a part after its entry and its tracker, an area’s part after its folder, the rest in place', () =>
      eq(SW.rawOrder, [
        [E, 'q1'],
        [TC.dataset, 'ride'],
        [PT, 'q1'],
        [TC.folder, 'home'],
        [TC.folderPart, 'home'],
        [E, 'q2'],
      ]))
    check('an area’s part never goes while its folder’s put keeps failing', () => {
      eq(SW.folderFailing, { sent: [], left: [TC.folder, TC.folderPart] })
      eq(SW.folderLanded, { sent: [[TC.folder, 'home'], [TC.folderPart, 'home']], left: 0 })
    })
  })
  group('the store: a refused write never lands half', () => {
    check('a new row’s entry put refused: its part op is dropped too, nothing on the host or in the store', () =>
      eq(SW.refusedNew, { sent: [], left: 0, onHost: [false, false], row: false, held: false }))
    check('an edit refused: the new private value is not sent, the part keeps the stored one', () =>
      eq(SW.refusedEdit, { sent: [], left: 0, host: [{ key: 'hr', value: 150 }], hr: 150 }))
    check('a delete refused: its part’s delete is dropped, and the row comes back whole', () =>
      eq(SW.refusedDel, { sent: [], left: 0, onHost: [true, true], joined: true, hr: 150 }))
    check('a part op queued before the refused entry put (it may follow an entry that landed) is still sent', () =>
      eq(SW.refusedOlder, { sent: [['put', PT]], host: [{ key: 'hr', value: 165 }] }))
    check('a refused folder put drops its area’s part op', () => eq(SW.refusedFolder, { sent: [], left: 0, onHost: false }))
    check('a part DELETE queued before the refused entry put goes with it, however old (the part stays)', () =>
      eq(SW.refusedOlderDelete, { sent: [], left: 0, host: [{ key: 'hr', value: 165 }] }))
  })
  group('the store: a refused write and its parts, write by write (a private value is never lost)', () => {
    const kept150 = { sent: [], host: [{ key: 'hr', value: 150 }], hr: 150, joined: true, left: 0 }
    check('two edits offline: the part’s delete queued with the first, the entry’s op coalesced (newer ts, the first write’s since)', () =>
      eq(SW.coalescedOps, { part: 'delete', sameOp: true, older: true, since: true }))
    check('…refused: the part’s delete is never sent, the part and the row keep the value', () => eq(SW.coalescedDelete, kept150))
    check('…the same through a retried failure (502, an edit coalescing it, then 400)', () => eq(SW.retriedDelete, kept150))
    // Changed on purpose (V5): the first edit's put failed with a 502, which
    // may have landed, so the second edit starts its own since; when that one
    // is refused, the part put riding with the first is kept and sent.
    check('a part put riding with a write whose answer never came (a 502: it may have landed), the next edit refused: the part put is kept and sent', () =>
      eq(SW.retriedPut, { sent: [['put', PT]], host: [{ key: 'hr', value: 199 }], hr: 199, joined: true, left: 0 }))
    check('a new row’s entry landed, its part’s put retried', () => eq(SW.landedFirst, { entry: true, part: false, left: [PT] }))
    // Changed on purpose (V1, V2): the refused edit's version (188) goes; the
    // one riding with the write that landed (177) is what is sent.
    check('…an edit coalescing into that part, its entry put refused: the part is sent as it rode with the landed write, the row whole', () =>
      eq(SW.landedThenRefused, { sent: [['put', PT]], host: [{ key: 'hr', value: 177 }], hr: 177, joined: true, left: 0 }))
    check('the same edit made while the entry put is in flight (it lands, the part’s put retried)', () =>
      eq(SW.inFlightLanded, { entry: [{ key: 'km', value: 43 }], part: null, left: [E, PT] }))
    check('…then that edit’s entry put refused: the part is sent as it rode with the landed write, the row whole', () =>
      eq(SW.inFlightRefused, { sent: [['put', PT]], host: [{ key: 'hr', value: 177 }], hr: 177, joined: true, left: 0 }))
    check('superseded (edited again while the refused put is in flight): that pass neither sends nor drops the part’s delete', () =>
      eq(SW.supersededPass, { sent: [], left: [E, PT], host: [{ key: 'hr', value: 150 }] }))
    check('…the newer write refused too: the delete goes with it, the value kept', () => eq(SW.supersededRefused, kept150))
    check('…or the newer write lands: the part’s delete is sent after it, the value now in the entry', () =>
      eq(SW.supersededLanded, { sent: [['put', E], ['delete', PT]], host: null, hr: 150, joined: false, left: 0, entry: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }], note: 'two' }))
    check('a sign-out inside the refusal, before its parts are decided: nothing deleted, nothing sent', () => {
      for (const k of ['signOut_refused', 'signOut_landed']) eq(SW[k].mid, { left: [E, PT], host: [{ key: 'hr', value: 150 }], sent: [] }, k)
    })
    check('…signed in again, refused again: the part’s delete goes with it, the value kept', () =>
      eq(SW.signOut_refused.after, { ...kept150, entry: [{ key: 'km', value: 10 }] }))
    check('…or the entry put lands: the part’s delete after it, the value in the entry', () =>
      eq(SW.signOut_landed.after, { sent: [['put', E], ['delete', PT]], host: null, hr: 150, joined: false, left: 0, entry: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }] }))
    check('a sign-out while the parts are dropped: the parts go first, and the refused op after them all the same', () =>
      eq(SW.signOutDropping, { order: ['part', 'entry'], left: [], host: [{ key: 'hr', value: 150 }] }))
    check('…signed in again: nothing left to send, the value kept', () => eq(SW.signOutDroppingAfter, kept150))
    check('an import with the parts unread, its entry gone and its part on the host: the entry put alone, never a blind part delete', () => {
      eq(SW.importUnread, { partsAt: null, held: false, row: false })
      eq(SW.importQueued.map(([type, collection, , space]) => [type, collection, space]), [['put', E, null]])
    })
    check('…so once the parts are read the part joins the imported row, its value whole', () =>
      eq(SW.importKept, { host: [{ key: 'hr', value: 152 }], entry: true, joined: true, hr: 152 }))
  })
}
if (!storeSkipped) {
  const E = TC.entry
  const PT = TC.entryPart
  group('the store: a part op’s versions, write by write (every probe that lost a value, by name)', () => {
    const v150 = { host: 150, row: 150, joined: true }
    check('a new row’s entry landed, its part’s put retried (a 503)', () => eq(SW.vLanded, { landed: true, partOnHost: false, left: [PT] }))
    check('…Heart rate turned Public and the row edited: the part op a delete keeping the put’s version (the one before it, the host’s none, pruned: the write it rode with landed)', () =>
      eq(SW.vDeleteOverPut, { type: 'delete', versions: [['put', false], ['delete', false]] }))
    check('b1 vis: that edit refused: the put that rode with the landed entry is sent, the row joins it', () => eq(SW.vB1vis, v150))
    check('b1 clear: the edit clears Heart rate (a delete over the put), refused: the put is sent', () => eq(SW.vB1clear, v150))
    check('b1 wt: two private columns, Heart rate turned Public (a smaller put over the put), refused: both values kept', () =>
      eq(SW.vB1wt, { hr: v150, wt: { host: 70, row: 70, joined: true } }))
    check('c del: the row deleted, its entry’s delete refused: the entry stays and the put is sent beside it', () => eq(SW.vCdel, { ...v150, entry: true }))
    check('c chain3: edit 2 (160) landed with the part still failing, edit 3 (a delete) refused: the part as edit 2 left it', () => {
      eq(SW.vChainLanded, { note: 'two', partOnHost: false })
      eq(SW.vCchain3, { host: 160, row: 160, joined: true })
    })
    check('c relogin: signed out and in between (nothing known of the landed write): the edit refused, the put still sent', () => eq(SW.vCrelogin, v150))
    check('c import: an imported workout’s entry landed, its part failing; the same file again (a delete) refused: the part is sent', () => {
      eq(SW.vImportLanded, { landed: true, partOnHost: false, left: [PT] })
      eq(SW.vCimport, { host: 139, row: 139, joined: true })
    })
    check('b2 two: the edit made while the first part put is in flight, its versions tagged with its own entry write, refused: the part as it landed', () =>
      eq(SW.vB2two, { hr: v150, wt: { host: 70, row: 70, joined: true } }))
    check('b5 refuse2: refused while a newer edit waits, then that one refused: the host’s part exactly as it was, nothing sent', () =>
      eq(SW.vB5, { hr: v150, wt: { host: 70, row: 70, joined: true }, partSent: false }))
    check('b3 direct: a pass started inside the edit’s enqueue, the edit refused: the value kept', () => eq(SW.vB3, v150))
    check('v8: a pass snapshotting the outbox the moment the entry op is in it holds the part op too; refused, the value kept', () => {
      eq(SW.vV8pass, { left: [], partOnHost: true })
      eq(SW.vV8, v150)
    })
    check('v9 note: an entry put that landed with its answer lost (a 502) stays taken: its part not sent yet', () =>
      eq(SW.vV9lost, { landed: true, partOnHost: false, left: [E, PT] }))
    check('…a note edited and refused: the part put is sent, the row joins it', () => eq(SW.vV9, v150))
  })
  group('the store: a write that may have landed is never undone as if it hadn’t (relaunch, retry, sign-out, the snapshot lock)', () => {
    const v150 = { host: 150, row: 150, joined: true }
    check('a new row’s entry put landed with its answer lost (a 502): the pass stops before its part', () => {
      eq(SW.kLost, { landed: true, partOnHost: false, left: [E, PT] })
      eq(SW.k2addLost, { landed: true, partOnHost: false, left: [E, PT] })
    })
    check('K1 note: relaunched offline, the note edited: the edit starts its own since (this page didn’t queue the op it replaces)', () => eq(SW.kOwnSince, true))
    check('…that edit refused: the put of 150 is sent, the row joins it', () => eq(SW.k1note, v150))
    check('K1 hr: relaunched, Heart rate edited to 160 (the part op coalesced), refused: 150 is sent, 160 goes with the refusal', () => eq(SW.k1hr, v150))
    check('K1 relaunched while the spaces are still checked, or with no answer: the value kept', () => {
      eq(SW.k1b_checking, v150, 'checking')
      eq(SW.k1b_noAnswer, v150, 'no answer')
    })
    check('K2 add: the same op sent again and refused (one tab, no edit between): the put of 150 is still sent', () => eq(SW.k2add, v150))
    check('K2 after a relaunch: the retry refused from a page that didn’t queue it: the value kept', () => eq(SW.k2relaunch, v150))
    check('K2 flip: Heart rate Public in the entry, turned Private, a note edit moving it into the part, its entry put landed (answer lost)', () => {
      eq(SW.k2flipPublic, { entry: [{ key: 'km', value: 10 }, { key: 'hr', value: 150 }], partOnHost: false })
      eq(SW.k2flipLost, { entry: [{ key: 'km', value: 10 }], note: 'moved', partOnHost: false, left: [E, PT] })
    })
    check('…its retry refused: the part put is sent beside the entry that landed, the row joins it', () => eq(SW.k2flip, v150))
    check('K2 import: three workouts in one batch (their entries first): the first’s entry landed, the second’s landed with its answer lost, no part sent yet', () => eq(SW.k2importLost, [[true, false], [true, false], [false, false]]))
    check('…its retry refused: every workout’s entry on the host with its Heart rate, each row joined', () =>
      eq(SW.k2import, [
        { entry: true, host: 140, row: 140, joined: true },
        { entry: true, host: 141, row: 141, joined: true },
        { entry: true, host: 142, row: 142, joined: true },
      ]))
    check('an area (Run, and Resting pulse in the personal space): its folder put landed with its answer lost, the part unsent', () => {
      ok(SW.k3resting && SW.k3resting.startsWith(`${PERS}/`), `Resting pulse: ${SW.k3resting}`)
      eq(SW.k3lost, { folder: [`at://${ME}/${TC.number}/run`], partOnHost: false, left: [TC.folder, TC.folderPart] })
    })
    check('K2 area: the folder put’s retry refused: the part naming Resting pulse is sent, the area keeps it', () =>
      eq(SW.k3retry, { name: 'Body', folder: [`at://${ME}/${TC.number}/run`], part: [`at://${ME}/${TC.number}/run`, SW.k3resting], order: [`at://${ME}/${TC.number}/run`, SW.k3resting] }))
    check('K1 area: relaunched offline, the area renamed, the rename refused: the area keeps Resting pulse', () =>
      eq(SW.k3relaunch, { name: 'Body', folder: [`at://${ME}/${TC.number}/run`], part: [`at://${ME}/${TC.number}/run`, SW.k3resting], order: [`at://${ME}/${TC.number}/run`, SW.k3resting] }))
    check('a sign-out while a new row’s entry put is out (it lands, its 502 after): the entry and its part op still queued', () =>
      eq(SW.kSignOutLost, { landed: true, partOnHost: false, left: [E, PT] }))
    check('…signed in again in the same tab, a note edited and refused: the put of 150 is sent, the row joins it', () => eq(SW.kSignOut, v150))
    check('the snapshot lock: a pass started while an edit is being written sends nothing until the write is done', () => eq(SW.snapInside, { sent: [] }))
    check('…so it reads the two edits as one op, never the first alone: refused, 160 goes with it, the host’s entry and part (150) as they were', () =>
      eq(SW.snapLock, { sent: [], host: [{ key: 'hr', value: 150 }], hr: 150, joined: true, left: 0, entry: [{ key: 'km', value: 10 }], note: null }))
  })
  group('the store: after a refusal, nothing is written from a part it doesn’t hold (until the parts are read again)', () => {
    const v150 = { host: 150, row: 150, joined: true }
    const wt70 = { host: 70, row: 70, joined: true }
    const run = `at://${ME}/${TC.number}/run`
    const walk = `at://${ME}/${TC.number}/walk`
    const bodyWhole = () => ({ name: 'Body', folder: [run, walk], part: [run, SW.r2world?.resting, walk], order: [run, SW.r2world?.resting, walk], partOnHost: true })
    check('R1: a row’s delete, or an edit clearing its private values, refused, the reload’s part read failing: the row back unjoined, partsAt cleared', () => {
      eq(SW.r1_delete_after, { partsAt: false, row: true, joined: false }, 'delete')
      eq(SW.r1_clear_after, { partsAt: false, row: true, joined: false }, 'clear')
    })
    check('…Heart rate then typed: no part written from nothing, the host’s part (Heart rate 150, Weight 70) whole, the row joins it', () => {
      eq(SW.r1_delete, { hr: v150, wt: wt70 }, 'delete')
      eq(SW.r1_clear, { hr: v150, wt: wt70 }, 'clear')
    })
    check('R2: an area’s delete refused, the reload’s part read failing: the area back, its gate loading (folderPartsAt cleared)', () => {
      ok(SW.r2world?.resting?.startsWith(`${PERS}/`) && SW.r2world?.sleep?.startsWith(`${PERS}/`), `the personal-space trackers: ${JSON.stringify(SW.r2world)}`)
      eq(SW.r2after, { back: true, gate: 'loading' })
    })
    check('…Sleep then added: no part written from the folder alone, the area keeps Resting pulse', () => eq(SW.r2, bodyWhole()))
    check('R3: a new row’s entry put refused, its part op dropped; the row still joined here mid-pass', () => eq(SW.r3mid, { joined: true, left: [] }))
    check('…its note edited before the reload: the edit queues the part too, so the entry and its part land together', () =>
      eq(SW.r3, { note: 'windy', hr: v150, wt: wt70 }))
    check('R4: Heart rate cleared offline, relaunched with the spaces checked or with no answer, the clear refused: the row reads the part that was sent (150 back)', () => {
      eq(SW.r4_checking_reads, 150, 'checking')
      eq(SW.r4_noAnswer_reads, 150, 'no answer')
    })
    check('…the row deleted and undone: the Undo puts back the part that was sent, Heart rate and Weight kept', () => {
      eq(SW.r4_checking, { hr: v150, wt: wt70 }, 'checking')
      eq(SW.r4_noAnswer, { hr: v150, wt: wt70 }, 'no answer')
    })
    check('R5: Heart rate edited, Weight turned Public and the row edited: the entry carries Weight, the part only Heart rate', () => {
      eq(SW.r5_note_queued, { entry: ['km', 'wt'], part: ['hr'] }, 'note')
      eq(SW.r5_flip_queued, { entry: ['km', 'wt'], part: ['hr'] }, 'flip')
      eq(SW.r5_relaunch_queued, { entry: ['km', 'wt'], part: ['hr'] }, 'relaunch')
    })
    check('…that entry put refused, the reload’s part read failing: the row is the host’s entry with no part joined (never the dropped one)', () => {
      eq(SW.r5_note_after, { partsAt: false, joined: false, keys: ['km'] }, 'note')
      eq(SW.r5_flip_after, { partsAt: false, joined: false, keys: ['km'] }, 'flip')
      eq(SW.r5_relaunch_after, { partsAt: false, joined: false, keys: ['km'] }, 'relaunched from the snapshot before the reload')
    })
    check('…then a note edited (or Weight made private again first; or, relaunched, Heart rate typed): the host’s part (Heart rate 150, Weight 70) whole, the row joins it', () => {
      eq(SW.r5_note, { note: 'windy', hr: v150, wt: wt70 }, 'note')
      eq(SW.r5_flip, { note: 'windy', hr: v150, wt: wt70 }, 'flip')
      eq(SW.r5_relaunch, { note: 'windy', hr: v150, wt: wt70 }, 'relaunched, Heart rate typed: no part written from nothing')
    })
    check('R6: that refusal while a load is in flight (its reads back before the decision, holding Heart rate 160): it lands with no part joined', () =>
      eq(SW.r6_after, { during: ['hr'], partsAt: false, joined: false, keys: ['km'] }))
    check('…then a note edited: the host’s part (Heart rate 150, Weight 70) whole, the row joins it', () => eq(SW.r6, { note: 'windy', hr: v150, wt: wt70 }))
    check('U1: signed out and in, the spaces checked or with no answer: Body’s gate unavailable, its part not held', () => {
      eq(SW.u1_checking_gate, 'unavailable', 'checking')
      eq(SW.u1_noAnswer_gate, 'unavailable', 'no answer')
    })
    check('…Body deleted, then a whole load reading the parts: the part this session’s Undo needs is not swept', () => {
      eq(SW.u1_checking_swept, { folder: false, partOnHost: true }, 'checking')
      eq(SW.u1_noAnswer_swept, { folder: false, partOnHost: true }, 'no answer')
    })
    check('…its Undo: the area back with Resting pulse', () => {
      eq(SW.u1_checking, bodyWhole(), 'checking')
      eq(SW.u1_noAnswer, bodyWhole(), 'no answer')
    })
    check('U2: Body deleted with the spaces checked (no part delete), its delete failing; a whole load reading the parts queues no part delete', () => {
      for (const m of ['relaunch', 'signin', 'later']) eq(SW[`u2_${m}_queued`], [`delete ${TC.folder}`], m)
    })
    check('…then the folder delete refused for good: the area back with its part, Resting pulse kept', () => {
      eq(SW.u2_relaunch, bodyWhole(), 'relaunch')
      eq(SW.u2_signin, bodyWhole(), 'signin')
    })
    check('…the same when the app relaunches with that delete queued (a folder with a queued delete still counts as present for the sweep)', () =>
      eq(SW.u2_later, bodyWhole()))
  })
}
group('delete account: whose groups, and a list that wasn’t read', () => {
  const g = (uri, mine) => ({ uri, mine })
  const words = (state, opts) => AD.spacesForWords(state, { did: 'did:me', ...opts })
  const lines = (spaces) => AD.goesLines({ spaces }).filter((t) => /group|circle|space/.test(t))
  check('theirs and others’ told apart, and a list that failed is “unread”, never none', () => {
    ok(DW.listed[0] === 'delete' && DW.listed[1].theirs && DW.listed[1].mine.length === 1 && DW.listed[1].mine[0].name === 'Crew two', JSON.stringify(DW.listed))
    eq(DW.unread, ['unread', 'unread', 'unread'])
    eq(DW.left, ['delete', false])
  })
  check('none at all: nothing is said of them', () => {
    eq(words({}), { any: false, theirs: false, mine: [] })
    eq(lines(words({})), [])
    eq(lines(words({}, { named: ['at://x'] })), ['Your private space, and what you added to groups and circles'])
  })
  check('a group of theirs: its people counted once with the owner, unreadable said, unread waited for', () => {
    const state = { groups: [g('a', true), g('b', true), g('c', true), g('d', false)], labelsBySpace: { a: 'Crew km', b: 'Swims' }, membersRead: { a: true, b: false }, membersBySpace: { a: [{ did: 'did:me' }, { did: 'did:x' }], b: [] } }
    eq(words(state).mine, [
      { name: 'Crew km', read: true, people: 2 },
      { name: 'Swims', read: true, people: null },
      { name: '', read: false, people: null },
    ])
    eq(lines(words(state)), [
      'Your private space, and what you added to groups and circles',
      '3 circles you made, for everyone in them: Crew km (2 people), Swims (we couldn’t see who’s in it), A circle (we couldn’t see who’s in it).',
      'You stay on the member list of circles you’re in until their owners remove you.',
    ])
  })
  check('only another person’s: no group is said to go', () => {
    eq(lines(words({ groups: [g('d', false)] })), ['Your private space, and what you added to groups and circles', 'You stay on the member list of circles you’re in until their owners remove you.'])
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
  check('"private" only as a private space (or a form’s private columns, or an area’s private trackers, D-27)', () => {
    for (const t of said) {
      const stripped = t.replace(/private (spaces?|groups?|columns|trackers?)/gi, '')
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
