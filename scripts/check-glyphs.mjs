#!/usr/bin/env node
// Checks the one tracker glyph and colour (src/utils/trackerGlyph.js): every
// answer is an icon src/ui/icons.jsx draws; every fixture tracker wears the
// glyph its artboards draw (D1, DD1, D2, D3, D4, D4b, D5, DD3, D6, D12, D13)
// and the same one whichever screen asks (Home's model, the check-in card and
// summary with their card kind, a streak challenge's row, joined or not, a
// group's page); New tracker's preview and idea rows and a tracker's settings
// preview wear the glyph the saved tracker does (draftAsTracker); every
// onboarding preset and first-run idea wears the glyph listed for it; the
// documented order (emoji, name, how it is logged, substrate, 'amount'); the
// emoji edge cases (variation selectors, ZWJ sequences, skin tones);
// colorIdOf's fallback; and that no other file keeps a glyph table, draws a
// tracker with its kind's icon, or keeps its own colour rule.
//
//   node scripts/check-glyphs.mjs
import assert from 'node:assert/strict'
import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs'
import { join, relative } from 'node:path'
import { fileURLToPath } from 'node:url'
import { buildFixture, buildSpaceFixture, CHECKIN_DEVICE_KEYS, C, FIXTURE_VARIANTS, PREVIEW_DID, ARTBOARD_NOW } from './preview/fixture.mjs'
import { buildSocialFixture } from './preview/socialFixture.mjs'
import * as G from '../src/utils/trackerGlyph.js'
import * as H from '../src/utils/homeModel.js'
import { cardKindFor } from '../src/utils/checkinFlow.js'
import { challengeEmoji } from '../src/utils/groups.js'
import { LABEL_IDS, labelOf } from '../src/utils/labels.js'
import { EMPTY_DRAFT, buildFields, presetFields } from '../src/utils/trackerDraft.js'
import { draftFromIdea, draftFromTracker, pickKind, pickSport, previewTracker, setSport } from '../src/utils/trackerForm.js'
import { PRESETS } from '../src/constants/onboardingPresets.js'
import { SPORT_IDS } from '../src/utils/workout.js'
import { IDEAS } from '../src/utils/firstRunIdeas.js'
import { setUnitsViewer } from '../src/utils/units.js'
import * as P from '../src/utils/pickers.js'
import { searchEmojis } from '../src/utils/emojiSearch.js'
import { EMOJI_CATEGORIES } from '../src/constants/emojis.js'

// The emoji each glyph stands in as (D-37): what a tracker with none of its own wears.
const EM = G.GLYPH_EMOJI

const ROOT = fileURLToPath(new URL('..', import.meta.url))
let passed = 0
let failed = 0
function check(name, fn) {
  try {
    fn()
    passed++
  } catch (e) {
    failed++
    console.error(`FAIL ${name}\n  ${String(e.message).split('\n').join('\n  ')}`)
  }
}
const eq = (a, b, msg) => assert.deepEqual(a, b, msg)

// The Icons keys, read off src/ui/icons.jsx (JSX doesn't run under plain Node).
const iconsSrc = readFileSync(join(ROOT, 'src/ui/icons.jsx'), 'utf8')
const iconsBlock = iconsSrc.slice(iconsSrc.indexOf('export const Icons = {'))
const ICONS = new Set([...iconsBlock.matchAll(/^ {2}([a-zA-Z]+): /gm)].map((m) => m[1]))

/* ---- the tables ---- */

check('the icon set was read', () => {
  assert.ok(ICONS.size > 30, `read ${ICONS.size} icons`)
  for (const n of ['run', 'amount', 'trophy', 'plug', 'chevronRight']) assert.ok(ICONS.has(n), n)
})

check('every answer is an icon src/ui/icons.jsx draws', () => {
  const answers = new Set([
    ...G.TRACKER_GLYPHS,
    G.FALLBACK_GLYPH,
    ...Object.values(G.EMOJI_GLYPH),
    ...G.NAME_GLYPH.map(([, g]) => g),
    ...Object.values(G.INPUT_GLYPH),
    ...Object.values(G.SPORT_GLYPH),
    ...Object.values(G.SUBSTRATE_GLYPH),
  ])
  for (const g of answers) {
    assert.ok(ICONS.has(g), `"${g}" is not in Icons`)
    assert.ok(G.TRACKER_GLYPHS.includes(g), `"${g}" is not listed in TRACKER_GLYPHS`)
  }
})

check('the emoji table is keyed by bare code points (no modifiers, one emoji each)', () => {
  for (const key of Object.keys(G.EMOJI_GLYPH)) {
    eq(G.emojiParts(key), [key], `${key} (${[...key].map((c) => c.codePointAt(0).toString(16)).join(' ')})`)
  }
})

/* ---- the fixture trackers ---- */

// Every tracker any fixture can hold, by name: Alex's (every variant), the
// space fixture's and the social fixture's people. The glyph each artboard
// draws (D1 Meditate, Weight, Reading; D3 Water, Stretch, Mood, Run,
// Strength, Garden log; D4b, D6, DD3 Run; D12 Reading via its challenge).
const EXPECT = {
  // Alex, the artboards
  Water: 'water',
  Stretch: 'stretch',
  Mood: 'mood',
  Run: 'run',
  Strength: 'strength',
  'Garden log': 'garden',
  Meditate: 'meditate',
  Weight: 'weight',
  Reading: 'book',
  'Kitchen reno': 'project',
  // Alex, the variants (games, connected, journal)
  Cribbage: 'trophy',
  'Game night': 'trophy',
  Darts: 'trophy',
  Posts: 'plug',
  'New followers': 'plug', // D-69
  'Articles published': 'plug', // D-79
  'Links shared': 'count',
  Sky: 'notes',
  Ride: 'run', // metrics (P8.2): its 🚴 is a run emoji ("Ride" alone is not a run word)
  // the spaces
  'Resting pulse': 'amount',
  'Crew km': 'amount',
  // the people around Alex (--social)
  Sleep: 'sleep',
  'Guitar practice': 'time',
  'Push-ups': 'count',
  Steps: 'count',
  Climbing: 'form',
  '100 km in November': 'amount',
  Cycling: 'run', // a name word since the run words learned cycling, swimming and walking
  Yoga: 'stretch',
  '8 glasses, 30 days': 'count',
  'Cold plunges': 'yesNo',
  'Night walks': 'run',
  // Alex, the workouts variant (D-28, P8.5): each wears its sport's glyph
  Running: 'run',
  'Pool swims': 'run',
  // Alex, the pace variant (D-30, P9.2) and the library variant (D-31, P10):
  // the book; a tracker named Films wears the film strip, a plain amount
  // (pace's) as much as one kept in Popfeed (library's)
  Books: 'book',
  Sketchbook: 'notes',
  Films: 'film',
  Coffee: 'cup',
  // Alex, the times variant (D-74)
  'Out without my phone': 'run',
  'Call Mum': 'yesNo',
  'Long walk': 'run',
  'Cook something new': 'yesNo',
  'Read before bed': 'book',
}

const TRACKER_NSIDS = new Map([C.number, C.time, C.list, C.dataset, C.game, C.project].filter(Boolean).map((nsid) => [nsid, nsid.split('.').pop()]))
// Walk any fixture shape for rows whose record is a tracker.
function trackersIn(obj, out = [], seen = new Set()) {
  if (!obj || typeof obj !== 'object' || seen.has(obj)) return out
  seen.add(obj)
  if (obj.value && TRACKER_NSIDS.has(obj.value.$type) && (typeof obj.uri === 'string' || typeof obj.rkey === 'string')) {
    out.push({ uri: obj.uri || `at://space/${obj.value.$type}/${obj.rkey}`, substrate: obj.substrate || TRACKER_NSIDS.get(obj.value.$type), value: obj.value })
    return out
  }
  for (const v of Array.isArray(obj) ? obj : Object.values(obj)) trackersIn(v, out, seen)
  return out
}

const now = new Date(ARTBOARD_NOW)
const variants = FIXTURE_VARIANTS.filter((v) => !v.includes('<')).concat(['evening:3'])
const fixtures = variants.map((variant) => ({ variant, f: buildFixture(PREVIEW_DID, now, { variant }) }))
const base = fixtures[0].f
const all = [
  ...fixtures.flatMap(({ f }) => f.snapshot.trackers.map((t) => ({ ...t, from: 'alex' }))),
  ...trackersIn(buildSpaceFixture(PREVIEW_DID, now)).map((t) => ({ ...t, from: 'space' })),
  ...trackersIn(buildSocialFixture(base, now).repos).filter((t) => !t.uri.startsWith(`at://${PREVIEW_DID}/`)).map((t) => ({ ...t, from: 'social' })),
]
const byName = new Map()
for (const t of all) {
  const name = t.value?.name
  if (!byName.has(name)) byName.set(name, [])
  byName.get(name).push(t)
}

check('the fixtures hold trackers to check', () => {
  assert.ok(all.length >= 30, `${all.length} trackers`)
  for (const name of ['Run', 'Reading', 'Kitchen reno', 'Darts', 'Posts', 'Sky', 'Resting pulse', 'Sleep']) assert.ok(byName.has(name), name)
})

check('every fixture tracker resolves to an icon, the one its artboards draw', () => {
  for (const [name, list] of byName) {
    assert.ok(Object.prototype.hasOwnProperty.call(EXPECT, name), `a new fixture tracker, "${name}": add what it should wear to EXPECT`)
    for (const t of list) {
      const g = G.glyphNameFor(t)
      assert.ok(ICONS.has(g), `${name} (${t.from}) → "${g}", not an icon`)
      if (EXPECT[name]) eq(g, EXPECT[name], `${name} (${t.from})`)
    }
  }
})

check('the same tracker, the same glyph, whichever screen asks', () => {
  for (const t of all) {
    const g = G.glyphNameFor(t)
    // The check-in card and its summary pass the card's kind.
    eq(G.glyphNameFor(t, { kind: cardKindFor(t) }), g, `${t.value.name}: the card kind changes nothing`)
    // Any kind: the tracker's own answer always wins over a caller's kind.
    for (const kind of ['rating', 'amount', 'count', 'yesno', 'note', 'choice', 'workout', 'time', 'game', 'project']) {
      eq(G.glyphNameFor(t, { kind }), g, `${t.value.name} with kind ${kind}`)
    }
    // Calling it twice, or on a copy, is the same answer (no hidden state).
    eq(G.glyphNameFor(JSON.parse(JSON.stringify(t))), g, `${t.value.name}: a copy`)
  }
})

// Home's model lists carry the emoji they worked out (D1 "So far today",
// D1b "A new week"; D-37): it must be the one TrackerGlyph would draw.
function homeState(variant, built, at) {
  const f = buildFixture(PREVIEW_DID, new Date(built), { variant })
  const s = f.snapshot
  const dev = JSON.parse(f.storage[CHECKIN_DEVICE_KEYS.settings(PREVIEW_DID)] || '{}')
  const later = JSON.parse(f.storage[CHECKIN_DEVICE_KEYS.later(PREVIEW_DID)] || '{}')
  return {
    config: s.checkins,
    deviceFor: (id) => dev[id] || null,
    records: s.checkinRecords,
    trackers: s.trackers,
    entriesByTracker: s.entriesByTracker,
    laterFor: (id, d) => later[`${id}|${d}`] || [],
    letGo: new Set(),
    now: new Date(at),
    follows: s.follows,
    participations: s.participations,
    challenges: s.challenges,
  }
}

check("Home's lists wear the emoji every other screen draws", () => {
  const scenes = [
    homeState('artboard', ARTBOARD_NOW, ARTBOARD_NOW), // D1
    homeState('evening:done', '2026-10-18T21:14', '2026-10-19T07:30'), // D1b, a Monday
    homeState('no-checkins', ARTBOARD_NOW, ARTBOARD_NOW),
  ]
  let seen = 0
  for (const st of scenes) {
    const checkins = H.homeCheckins(st)
    const items = [...H.soFarToday({ ...st, pending: checkins.pending }), ...H.newWeekReadings(st)]
    for (const it of items) {
      const t = st.trackers.find((x) => x.uri === it.uri)
      assert.ok(t, `${it.name}: a tracker`)
      eq(it.emoji, G.emojiFor(t), `${it.name} on Home`)
      eq(it.color, G.colorIdOf(t), `${it.name}'s colour on Home`)
      seen++
    }
  }
  assert.ok(seen >= 5, `${seen} Home rows`)
  const D1 = scenes[0]
  // Reading has an emoji of its own; Meditate and Weight wear the one their name stands in as.
  eq(H.soFarToday({ ...D1, pending: H.homeCheckins(D1).pending }).map((x) => x.emoji), [EM.meditate, EM.weight, '📖'], 'D1 "So far today"')
})

// groups/ChallengeIcon.jsx: the tracker you count it with, else the one the
// challenge's own setup makes (what joining it by clone writes).
const challengeIcon = (c, tracker = null) => {
  const counted = tracker || G.challengeAsTracker(c?.value)
  return challengeEmoji(c?.value, counted ? G.emojiFor(counted) : null)
}

check("a challenge's row: the trophy for a race, the counted tracker's emoji for a streak (D12, D-37)", () => {
  const s = base.snapshot
  const challengeNamed = (name) => s.challenges.find((c) => c.value?.name === name)
  const counted = (c) => s.trackers.find((t) => t.uri === s.participations.find((p) => p.value?.challenge === c.uri)?.value?.tracker)
  const autumn = challengeNamed('Autumn kilometres')
  const reading = challengeNamed('Read every day')
  assert.ok(autumn && reading, 'the two fixture challenges')
  eq(challengeIcon(autumn, counted(autumn)), EM.trophy, 'Autumn kilometres (D12, D13, DD1, D3)')
  eq(challengeIcon(autumn), EM.trophy, 'a race is a trophy, joined or not')
  eq(challengeIcon(reading, counted(reading)), '📖', 'Read every day wears Reading’s own emoji (D12, DD5)')
  eq(challengeIcon(reading, counted(reading)), G.emojiFor(counted(reading)), 'the streak’s emoji is the tracker’s own')
  // groups.js#challengeEmoji alone: a streak with no emoji given is the trophy.
  eq(challengeEmoji(reading.value, null), EM.trophy)
  eq(G.TROPHY_EMOJI, EM.trophy)
})

check("a streak you don't count yet wears what its own setup makes, the emoji its clone will", () => {
  const streak = (value) => ({ uri: 'at://did:plc:x/app.ethogram.challenge/1', value: { goal: { type: 'streak' }, ...value } })
  // Not joined (Groups' "Not joined", a group's page), or New challenge's preview.
  eq(challengeIcon(streak({ name: 'Meditate daily', substrate: 'number', template: { inputMethod: 'toggle' } })), EM.meditate)
  eq(challengeIcon(streak({ name: 'Every day', substrate: 'number', template: { inputMethod: 'toggle' } })), EM.yesNo, 'the template’s input method')
  eq(challengeIcon(streak({ name: 'Every day', substrate: 'number', icon: '💧', template: { inputMethod: 'counter' } })), '💧', 'the challenge’s icon')
  eq(challengeIcon(streak({ name: 'Every day', substrate: 'number', template: { icon: '🏃', inputMethod: 'value' } })), '🏃', 'the template’s icon')
  eq(challengeIcon(streak({ name: 'Every day', substrate: 'number', template: {} })), EM.amount, 'a number clone logs a value')
  eq(challengeIcon(streak({ name: 'Every day', substrate: 'time' })), EM.time)
  eq(challengeIcon(streak({ name: 'Every day', substrate: 'dataset' })), EM.form)
  eq(challengeIcon(streak({ name: 'Every day', substrate: 'list', template: { inputMethod: 'note' } })), EM.notes)
  eq(challengeIcon(streak({ substrate: 'number' })), EM.amount, 'no name: "Challenge"')
  eq(challengeIcon(streak({ name: 'Read every day' })), EM.trophy, 'no substrate: no setup, the trophy')
  eq(challengeIcon({ value: null }), EM.trophy)
  eq(challengeIcon(null), EM.trophy)
  // The shape joinChallengeByClone writes (state/trackerStore.js).
  eq(G.challengeAsTracker({ name: 'Pages', substrate: 'number', icon: '📖', template: { icon: '🏃', inputMethod: 'counter', unit: 'pages' } }), {
    substrate: 'number',
    value: { name: 'Pages', icon: '📖', inputMethod: 'counter' },
  })
  eq(G.challengeAsTracker({ name: 'Kitchen', substrate: 'project', template: { inputMethod: 'value' } }), { substrate: 'project', value: { name: 'Kitchen' } }, 'a project has no input method')
  eq(G.challengeAsTracker({ name: 'X' }), null)
  eq(G.challengeAsTracker(null), null)
  // Joining by clone changes nothing: the clone is that shape.
  const v = { name: 'Stretch daily', substrate: 'number', goal: { type: 'streak' }, template: { inputMethod: 'toggle' } }
  eq(challengeIcon({ value: v }, G.challengeAsTracker(v)), challengeIcon({ value: v }))
  // A group's streak: the row on the group's page and on Groups both pass the
  // tracker you count it with, so both wear it (GroupPage.jsx, Groups.jsx).
  const mine = { uri: 'at://did:plc:x/app.ethogram.number/2', substrate: 'number', value: { name: 'Morning stretch', icon: '🤸', inputMethod: 'toggle' } }
  const group = { uri: 'at:space/did:plc:x/app.ethogram.group/3k/did:plc:x/app.ethogram.challenge/1', value: { ...v, name: 'Crew streak' } }
  eq(challengeIcon(group, mine), '🤸')
  eq(challengeIcon(group), EM.yesNo, 'before you count it: its setup’s emoji, never a different tracker’s')
})

check('every fixture challenge resolves to an icon, joined or not', () => {
  // Every challenge record any fixture holds (Alex's, the group's, the people's).
  const rowsOf = (obj, out = [], seen = new Set()) => {
    if (!obj || typeof obj !== 'object' || seen.has(obj)) return out
    seen.add(obj)
    if (obj.value?.$type === C.challenge) out.push(obj)
    else for (const v of Array.isArray(obj) ? obj : Object.values(obj)) rowsOf(v, out, seen)
    return out
  }
  const challenges = [...base.snapshot.challenges, ...rowsOf(buildSpaceFixture(PREVIEW_DID, now)), ...rowsOf(buildSocialFixture(base, now).repos)]
  assert.ok(challenges.length >= 2, `${challenges.length} challenges`)
  for (const c of challenges) {
    const g = challengeIcon(c)
    assert.ok(g && G.emojiOf(g) === g, `${c.value?.name}: ${g}`)
    if (c.value?.goal?.type !== 'streak') eq(g, EM.trophy, `${c.value?.name} (a race)`)
  }
})

/* ---- drafts: New tracker, a tracker's settings, the ideas ---- */

// create/Preview.jsx and the phone's PreviewCard draw draftAsTracker(draft)
// (a tracker's settings: hooks/useTrackerSettingsPreview.js's `tracker`, the
// tracker as Save would leave it); create/Steps.jsx's idea rows draw
// draftAsTracker(draftFromIdea(preset)).
const drafted = (draft, kind) => G.glyphNameFor(G.draftAsTracker(draft), { kind })

check('New tracker\'s preview wears the glyph the saved tracker will (DD4)', () => {
  const amount = pickKind(EMPTY_DRAFT, 'amount')
  eq(drafted({ ...amount, name: 'Run' }), 'run', 'DD4: "Run", An amount')
  eq(drafted({ ...amount, name: 'Run' }, 'amount'), 'run', 'the card passes its kind: nothing changes')
  eq(drafted({ ...amount, name: '' }), 'amount', 'no name yet: its kind’s')
  eq(drafted({ ...amount, name: 'Thing', icon: '🏃' }), 'run', 'the emoji')
  eq(drafted({ ...pickKind(EMPTY_DRAFT, 'yesno'), name: 'Meditate' }), 'meditate')
  eq(drafted({ ...pickKind(EMPTY_DRAFT, 'yesno'), name: 'Vitamins' }), 'yesNo')
  eq(drafted({ ...pickKind(EMPTY_DRAFT, 'time'), name: 'Reading' }), 'book', 'the name before the clock')
  eq(drafted({ ...pickKind(EMPTY_DRAFT, 'notes'), name: 'Garden log' }), 'garden')
  eq(drafted({ ...pickKind(EMPTY_DRAFT, 'form'), name: 'Meals' }), 'form')
  eq(drafted({ ...pickKind(EMPTY_DRAFT, 'project'), name: 'Kitchen reno' }), 'project')
  eq(drafted({ ...pickKind(EMPTY_DRAFT, 'game'), name: 'Darts' }), 'trophy')
  // From another app: the plug before its source is picked (it can't be saved without one) ...
  const auto = pickKind(EMPTY_DRAFT, 'auto')
  assert.ok(!auto.connection?.collection, 'the auto draft starts without a source')
  eq(drafted({ ...auto, name: '' }), 'plug')
  eq(drafted({ ...auto, name: 'Posts', connection: { ...auto.connection, collection: 'app.bsky.feed.post' } }), 'plug')
  // ... unless its name says what it is, as for a saved one.
  eq(drafted({ ...auto, name: 'Runs' }), 'run')
  // No kind picked: no tracker (TrackerGlyph draws the fallback).
  eq(G.draftAsTracker(EMPTY_DRAFT), null)
  eq(G.draftAsTracker(null), null)
  eq(G.glyphNameFor(G.draftAsTracker(EMPTY_DRAFT)), 'amount')
})

check("a tracker's settings preview wears the glyph its page does", () => {
  for (const t of all.filter((x) => x.from === 'alex')) {
    const d = draftFromTracker(t)
    const g = G.glyphNameFor(t)
    eq(G.glyphNameFor(previewTracker(t, d, {})), g, `${t.value.name}: the settings preview, unchanged`)
    eq(G.glyphNameFor(previewTracker(t, d, undefined)), g, `${t.value.name}: no changes yet`)
    eq(drafted(d), g, `${t.value.name}: its draft, as it would save`)
  }
  const run = byName.get('Run')[0]
  // An edit to the name or the emoji shows before Save.
  eq(G.glyphNameFor(previewTracker(run, draftFromTracker(run), { icon: '📖' })), 'book', 'a new emoji')
  eq(G.glyphNameFor(previewTracker(run, draftFromTracker(run), { name: 'Evening walk', icon: undefined })), 'run', 'a new name (a walk), the emoji cleared')
  eq(G.glyphNameFor(previewTracker(run, draftFromTracker(run), { name: 'Evening distance', icon: undefined })), 'amount', 'a new name with no word, the emoji cleared')
})

// The glyph each onboarding preset (constants/onboardingPresets.js PRESETS)
// and first-run idea (utils/firstRunIdeas.js IDEAS, as idea:<key>) wears, on
// its idea row and once made. A change to the tables shows up here.
const PRESET_GLYPHS = {
  water: 'gen-water gardener-water idea:water',
  // "Dream" is a word for sleep.
  sleep: 'gen-sleep mind-dreams idea:sleep',
  mood: 'gen-mood idea:mood',
  meditate: 'gen-meditate idea:meditation',
  // A workout wears its sport's glyph (SPORT_GLYPH, after the name): Rowing's 🚣 and its name pick none.
  // The fit- ones are workouts too (D-60), and a walk is a walk whoever takes it.
  run: 'gen-steps idea:steps athlete-run fit-run fit-ride fit-swim fit-walk fit-hike pets-walk idea:running workout-run workout-ride workout-swim workout-walk workout-hike workout-row',
  yesNo:
    'health-medication health-vitamins health-floss mind-outside writer-daily artist-photo musician-practice learn-language engineer-ship work-inbox money-nospend home-tidy care-shower care-hair care-wash care-nails parent-dinner social-call farmer-chores cook-home cook-prep games-puzzle less-phone',
  amount:
    'athlete-rhr writer-wpd artist-pieces artist-sketchbook musician-songs musician-shows musician-minutes learn-words learn-courses engineer-problems student-hours engineer-focus money-spending money-savings money-worth home-declutter parent-outings social-letters farmer-rain farmer-harvest cook-recipes cook-grocery taste-new out-nights',
  rating: 'health-energy',
  garden: 'home-plants gardener-log gardener-harvest gardener-seedlings gardener-timer farmer-planting',
  // A 🛠️ or a 🔧 is a project's, so the work log and the upkeep journal wear it too.
  project: 'artist-series musician-ep student-paper engineer-log engineer-side home-upkeep home-room parent-party gardener-beds cook-preserve out-trip',
  notes: 'mind-journal mind-gratitude mind-therapy writer-words writer-log artist-sketch artist-makes home-chores family-journal farmer-notes out-birds pets-vet care-skin care-haircut cycling-maintenance idea:journal',
  book: 'reader-books reader-timer reader-daily reader-pages reader-quotes reader-articles reader-progress reader-shelf writer-draft student-study parent-read idea:books idea:reading',
  // "Training" is strength's word, a dog's included.
  strength: 'athlete-workout athlete-strength pets-training idea:strength',
  trophy: 'athlete-race games-score games-darts games-tennis games-golf games-chess',
  time: 'athlete-timer writer-timer artist-timer musician-timer student-timer engineer-focus-timer games-playtime less-screen idea:guitar',
  form: 'health-pressure health-symptoms tv-log music-albums music-gigs writer-submissions work-applications money-subscriptions cook-bakes coffee-log wine-journal taste-restaurants out-places games-backlog',
  // A film's emoji or name (🎬, 🍿, 🎟️, "films") is the film glyph (D-31), whatever it is.
  film: 'film-log film-count film-cinema tv-time idea:films',
  // Coffee kept in Arabica (D-82); coffees counted or written down by hand are a count and a form.
  cup: 'coffee-brews',
  plug: 'music-scrobbles music-artists online-posts online-followers online-mentions online-photos online-links online-replies online-likes online-follows idea:bluesky',
  count: 'music-podcasts farmer-eggs cook-veg coffee-cups pets-feed care-teeth less-alcohol less-smoking less-takeaway less-sweets idea:coffee',
  weight: 'health-weight idea:weight',
  stretch: 'fit-stretch',
}
const PRESET_EXPECT = Object.fromEntries(Object.entries(PRESET_GLYPHS).flatMap(([g, ids]) => ids.split(/\s+/).map((id) => [id, g])))

check('every preset and first-run idea: its idea row and the tracker it makes wear the glyph listed for it', () => {
  const entries = [...Object.entries(PRESETS), ...IDEAS.map((i) => [`idea:${i.key}`, i.preset])]
  assert.ok(entries.length >= 80, `${entries.length} presets and ideas`)
  const seen = new Set()
  for (const [id, p] of entries) {
    seen.add(id)
    assert.ok(Object.prototype.hasOwnProperty.call(PRESET_EXPECT, id), `a new preset or idea, "${id}" (${p.name}): add what it should wear to PRESET_GLYPHS`)
    const made = G.glyphNameFor({ substrate: p.substrate, value: presetFields(p) })
    eq(made, PRESET_EXPECT[id], `${id} "${p.name}" ${p.icon || ''}`)
    eq(drafted(draftFromIdea(p)), made, `${id}: the idea row (New tracker's search) is the tracker it makes`)
  }
  for (const id of Object.keys(PRESET_EXPECT)) assert.ok(seen.has(id), `PRESET_GLYPHS lists "${id}", which is gone`)
})

// Units (P8.1, J): a measuring preset's record holds the base unit ("m",
// "g"), never the word it was written with, and the glyph never reads a
// unit, so the run, the harvest, the rain and the lifts wear what they did,
// whoever makes them; and a hand-made measured run is still a run.
check('a tracker that measures wears the glyph its name and kind give, on either system', () => {
  const MEASURED = { 'athlete-run': 'run', 'farmer-harvest': 'amount', 'farmer-rain': 'amount', 'gardener-harvest': 'garden', 'athlete-strength': 'strength', 'idea:running': 'run', 'idea:weight': 'weight', 'idea:strength': 'strength' }
  const presetOf = (id) => (id.startsWith('idea:') ? IDEAS.find((i) => `idea:${i.key}` === id).preset : PRESETS[id])
  try {
    for (const system of ['metric', 'imperial']) {
      setUnitsViewer({ system })
      for (const [id, glyph] of Object.entries(MEASURED)) {
        const p = presetOf(id)
        const value = presetFields(p)
        const measures = 'dimension' in value || (value.fields || []).some((f) => 'dimension' in f)
        assert.ok(measures, `${system}: ${id} measures (${JSON.stringify(value).slice(0, 120)})`)
        eq(G.glyphNameFor({ substrate: p.substrate, value }), glyph, `${system}: ${id} "${p.name}"`)
        eq(drafted(draftFromIdea(p)), glyph, `${system}: ${id}: its idea row`)
      }
    }
  } finally {
    setUnitsViewer({ system: null })
  }
  const N = (value) => G.glyphNameFor({ uri: 'at://did:plc:x/c/1', substrate: 'number', value })
  const run = { name: 'Run', inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3 }
  eq(N(run), 'run', 'a hand-made measured Run')
  eq(N({ ...run, unitOverride: 'mi' }), 'run', 'pinned to miles')
  eq(N({ name: 'Crew', inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3 }), N({ name: 'Crew', inputMethod: 'value', unit: 'km', scale: 1 }), 'a unit never picks the glyph')
})

check('the names the presets meant (the merged tables)', () => {
  const N = (name, inputMethod = 'toggle', substrate = 'number', icon) => G.glyphNameFor({ uri: 'at://did:plc:x/c/1', substrate, value: { name, inputMethod, icon } })
  // Beds: a garden's in the plural or with a kind of bed; sleep's alone; not one you make.
  eq(N('Build raised beds', undefined, 'project', '🪵'), 'project', 'gardener-beds: the wood is a build')
  eq(N('Build raised beds', undefined, 'project'), 'garden')
  eq(N('Beds to weed'), 'garden')
  eq(N('Weed the flower bed'), 'garden')
  eq(N('In bed by 11'), 'sleep')
  eq(N('Bed by 10:30'), 'sleep')
  eq(N('Bedtime'), 'sleep')
  eq(N('Naps', 'counter'), 'sleep')
  eq(N('Make the bed'), 'yesNo')
  eq(N('Made my bed'), 'yesNo')
  eq(N('Making the bed', 'counter'), 'count')
  eq(N('Bedroom tidy'), 'yesNo')
  eq(N('Read before bed'), 'book', 'the book is tried first')
  // A workout is a lift (D2c's form wears the strength glyph).
  eq(N('Workouts', undefined, 'dataset'), 'strength')
  eq(N('Workout', undefined, 'dataset'), 'strength')
  // 🎯 is any goal, not a game.
  eq(N('Focus hours', 'value', 'number', '🎯'), 'amount')
  eq(N('Darts', 'scorecard', 'game', '🎯'), 'trophy', 'a game is a trophy anyway')
})

// Workouts (D-28, P8.5): a form with a sport wears the sport's glyph after
// its emoji and its name (SPORT_GLYPH), on its idea row, in New tracker's
// preview, once made, and as a challenge's clone; a plain form stays a form.
check("a workout wears its sport's glyph after its emoji and its name", () => {
  const W = (sport, value = {}) => G.glyphNameFor({ uri: 'at://did:plc:x/app.ethogram.dataset/1', substrate: 'dataset', value: { name: 'Thing', inputMethod: 'form', entryMode: 'workout', sport, ...value } })
  eq(Object.keys(G.SPORT_GLYPH), SPORT_IDS, 'one glyph per sport, in the sports’ order')
  for (const sport of SPORT_IDS) {
    eq(W(sport), G.SPORT_GLYPH[sport], `${sport}: a neutral name, no emoji`)
    eq(W(sport, { name: 'Pool laps' }), 'run', `${sport}: a name with no glyph word`)
    eq(W(sport, { icon: '📖' }), 'book', `${sport}: the emoji still wins`)
    eq(W(sport, { name: 'Strength' }), 'strength', `${sport}: a word in the name still wins`)
    eq(G.glyphNameFor({ substrate: 'dataset', value: { name: 'Thing', inputMethod: 'form', sport } }), 'form', `${sport}: a form without entryMode is a form`)
  }
  eq(W('ski'), 'run', 'a sport this app doesn’t know: still a workout')
  eq(W(undefined), 'run', 'a workout with no sport')
  eq(G.glyphNameFor({ substrate: 'number', value: { name: 'Thing', inputMethod: 'value', entryMode: 'workout', sport: 'run' } }), 'amount', 'only a form is a workout')
  eq(G.glyphNameFor({ substrate: 'dataset', value: { name: 'Thing', inputMethod: 'form', entryMode: 'generic' } }), 'form', 'a generic form')
  eq(G.glyphNameFor({ substrate: 'dataset', value: { name: 'Thing', inputMethod: 'form', entryMode: 'workout' } }, { kind: 'workout' }), 'run', 'the card kind changes nothing')
})

check("New tracker's workout: the preview, its settings and a challenge's clone wear the glyph the made tracker does", () => {
  const picked = pickKind(EMPTY_DRAFT, 'workout')
  eq(drafted(picked), 'run', 'A workout before its sport is picked')
  eq(drafted({ ...picked, name: 'Meals' }), 'run', 'a typed name with no glyph word')
  for (const system of ['metric', 'imperial']) {
    for (const sport of SPORT_IDS) {
      for (const name of [null, 'Thing', 'Pool laps']) {
        const base = pickSport(picked, sport, { system })
        const d = name ? { ...base, name } : base
        const made = { uri: 'at://did:plc:x/app.ethogram.dataset/1', substrate: 'dataset', value: buildFields(d, { system }) }
        eq(drafted(d), G.glyphNameFor(made), `${system} ${sport} "${d.name}": the preview is the made tracker`)
        eq(drafted(d, 'workout'), G.glyphNameFor(made), `${sport}: the card kind changes nothing`)
        eq(G.glyphNameFor(made), name ? 'run' : G.glyphNameFor({ substrate: 'dataset', value: { name: d.name, entryMode: 'workout', sport, inputMethod: 'form' } }), `${sport}: made`)
        // Settings: its draft, and a sport switched before Save.
        const back = draftFromTracker(made)
        eq(drafted(back), G.glyphNameFor(made), `${sport}: its settings draft`)
        eq(G.glyphNameFor(previewTracker(made, back, { sport: 'ride' })), G.glyphNameFor({ ...made, value: { ...made.value, sport: 'ride' } }), `${sport}: the settings preview after a sport change`)
        eq(drafted(setSport(back, 'swim')), drafted({ ...back, config: { ...back.config, sport: 'swim' } }), `${sport}: setSport's draft`)
      }
    }
  }
  // A challenge made from a workout clones a workout (D-28): the clone
  // joinChallengeByClone writes carries the template's mode and sport.
  for (const sport of SPORT_IDS) {
    const tpl = { inputMethod: 'form', entryMode: 'workout', sport, fields: [{ key: 'distance', label: 'Distance', type: 'number', dimension: 'distance', unit: 'm', scale: 3 }] }
    const v = { name: 'November', substrate: 'dataset', goal: { type: 'streak', cadence: { frequency: 'weekly' } }, template: tpl }
    eq(G.challengeAsTracker(v), { substrate: 'dataset', value: { name: 'November', inputMethod: 'form', entryMode: 'workout', sport } }, `${sport}: the clone's shape`)
    const clone = { substrate: 'dataset', value: { name: 'November', visibility: 'public', inputMethod: 'form', entryMode: 'workout', sport, fields: tpl.fields } }
    eq(challengeIcon({ value: v }), G.emojiFor(clone), `${sport}: before you join, the emoji its clone will wear`)
    eq(challengeIcon({ value: v }), G.SPORT_EMOJI[sport], `${sport}: a streak on a workout wears its sport`)
  }
  eq(G.challengeAsTracker({ name: 'November', substrate: 'dataset', template: { inputMethod: 'form', sport: 'run' } }), { substrate: 'dataset', value: { name: 'November', inputMethod: 'form' } }, 'a plain form template carries no sport')
  // As joinChallengeByClone gates it: a sport this app doesn't know is left off.
  eq(G.challengeAsTracker({ name: 'Paddles', substrate: 'dataset', template: { inputMethod: 'form', entryMode: 'workout', sport: 'kayak' } }), { substrate: 'dataset', value: { name: 'Paddles', inputMethod: 'form', entryMode: 'workout' } }, "another client's sport stays off the clone")
  eq(G.challengeAsTracker({ name: 'Darts', substrate: 'game', template: { inputMethod: 'scorecard', entryMode: 'workout' } }), { substrate: 'game', value: { name: 'Darts', inputMethod: 'scorecard' } }, 'only a form is a workout')
})
/* ---- the order ---- */

const T = (value = {}, substrate = 'number') => ({ uri: 'at://did:plc:x/c/1', substrate, value })
const CONNECTED = { collection: 'app.bsky.feed.post', metric: 'count' }

check('1. the emoji beats the name', () => {
  eq(G.glyphNameFor(T({ name: 'Run', icon: '📖' })), 'book')
  eq(G.glyphNameFor(T({ name: 'Reading', icon: '🏃' }, 'time')), 'run')
  eq(G.glyphNameFor(T({ name: 'Lift', icon: '🏋️' })), 'strength')
})

check('2. a word in the name beats how it is logged', () => {
  eq(G.glyphNameFor(T({ name: 'Evening jog', inputMethod: 'toggle' })), 'run')
  eq(G.glyphNameFor(T({ name: 'Garden log', inputMethod: 'note' }, 'list')), 'garden')
  eq(G.glyphNameFor(T({ name: 'Sleep', inputMethod: 'clock' }, 'time')), 'sleep')
  eq(G.glyphNameFor(T({ name: 'Read every day' })), 'book')
  // Glyphs are tried in a fixed order: "Lift weights" is a lift, not a weight.
  eq(G.glyphNameFor(T({ name: 'Lift weights' })), 'strength')
  eq(G.glyphNameFor(T({ name: 'Read before bed' })), 'book')
  // Whole words only.
  eq(G.glyphNameFor(T({ name: 'Brunch', inputMethod: 'counter' })), 'count')
  eq(G.glyphNameFor(T({ name: 'Already', inputMethod: 'toggle' })), 'yesNo')
  // An emoji the table doesn't know falls through to the name.
  eq(G.glyphNameFor(T({ name: 'Morning run', icon: '🦄' })), 'run')
  // Getting about on your own steam wears the run glyph, as 🚴 🏊 🚶 do,
  // so these never read as an amount (their input method's glyph).
  for (const name of ['Cycling', 'Cycle to work', 'Cyclists', 'Bike rides', 'Biking', 'Swimming', 'Swims', 'Night walks', 'Walk the dog', 'Walking', 'Hiking', 'Hikes', 'Hike miles']) {
    eq(G.glyphNameFor(T({ name, inputMethod: 'value' })), 'run', name)
  }
  eq(G.glyphNameFor(T({ name: 'Night walks', inputMethod: 'value' })), G.glyphNameFor(T({ name: 'Run', icon: '🚶' })), 'a walk by its name or by its emoji')
  // ... but not a cycle that is a sleep's, a period's or a phase, nor a walkthrough.
  eq(G.glyphNameFor(T({ name: 'Sleep cycles', inputMethod: 'value' })), 'sleep')
  eq(G.glyphNameFor(T({ name: 'Cycle tracking', inputMethod: 'toggle' })), 'yesNo')
  eq(G.glyphNameFor(T({ name: 'Menstrual cycle', inputMethod: 'toggle' })), 'yesNo')
  eq(G.glyphNameFor(T({ name: 'Cycle day', inputMethod: 'counter' })), 'count')
  eq(G.glyphNameFor(T({ name: 'Walkthroughs', inputMethod: 'counter' })), 'count')
  eq(G.glyphNameFor(T({ name: 'Swimwear', inputMethod: 'value' })), 'amount')
})

check('3. how it is logged: the plug, then the input method, then the card kind', () => {
  // One that logs itself wears the plug (D7 "From another app") ...
  eq(G.glyphNameFor(T({ name: 'Posts', icon: '💬', inputMethod: 'value', connection: CONNECTED })), 'plug')
  // ... unless its emoji or name already says what it is.
  eq(G.glyphNameFor(T({ name: 'Runs', inputMethod: 'value', connection: CONNECTED })), 'run')
  eq(G.glyphNameFor(T({ name: 'Songs played', icon: '💧', inputMethod: 'counter', connection: CONNECTED })), 'water')
  // Only a number tracker can be connected; a stray `connection` elsewhere is ignored.
  eq(G.glyphNameFor(T({ name: 'Thing', connection: CONNECTED }, 'list')), 'notes')
  // Each input method.
  eq(G.glyphNameFor(T({ name: 'Did it', inputMethod: 'toggle' })), 'yesNo')
  eq(G.glyphNameFor(T({ name: 'Pages', inputMethod: 'counter' })), 'count')
  eq(G.glyphNameFor(T({ name: 'Km', inputMethod: 'value' })), 'amount')
  eq(G.glyphNameFor(T({ name: 'Old', inputMethod: 'timer' })), 'amount')
  eq(G.glyphNameFor(T({ name: 'Energy', inputMethod: 'rating' })), 'rating')
  eq(G.glyphNameFor(T({ name: 'Practice', inputMethod: 'clock' }, 'time')), 'time')
  eq(G.glyphNameFor(T({ name: 'Diary', inputMethod: 'composer' }, 'list')), 'notes')
  eq(G.glyphNameFor(T({ name: 'Weather', inputMethod: 'choice' }, 'list')), 'notes')
  eq(G.glyphNameFor(T({ name: 'Meals', inputMethod: 'form' }, 'dataset')), 'form')
  eq(G.glyphNameFor(T({ name: 'Chess', inputMethod: 'scorecard' }, 'game')), 'trophy')
  // The tracker's input method beats a caller's kind ...
  eq(G.glyphNameFor(T({ name: 'Pages', inputMethod: 'counter' }), { kind: 'rating' }), 'count')
  // ... and the kind answers only when the tracker doesn't say.
  eq(G.glyphNameFor(T({ name: 'Thing' }, undefined), { kind: 'rating' }), 'rating')
  eq(G.glyphNameFor(null, { kind: 'yesno' }), 'yesNo')
  eq(G.glyphNameFor(null, { kind: 'workout' }), 'form')
  eq(G.glyphNameFor(null, { kind: 'choice' }), 'notes')
  eq(G.glyphNameFor(undefined, { kind: 'game' }), 'trophy')
})

check('4. the substrate, then 5. the amount', () => {
  eq(G.glyphNameFor(T({ name: 'Thing' }, 'number')), 'amount')
  eq(G.glyphNameFor(T({ name: 'Thing' }, 'time')), 'time')
  eq(G.glyphNameFor(T({ name: 'Thing' }, 'list')), 'notes')
  eq(G.glyphNameFor(T({ name: 'Thing' }, 'dataset')), 'form')
  eq(G.glyphNameFor(T({ name: 'Thing' }, 'game')), 'trophy')
  eq(G.glyphNameFor(T({ name: 'Thing' }, 'project')), 'project')
  // The legacy in-memory field (`kind`) is read too, as constants/kinds.js#substrateOf does.
  eq(G.glyphNameFor({ kind: 'project', value: { name: 'Thing' } }), 'project')
  eq(G.glyphNameFor(T({ name: 'Thing' }, 'mystery')), 'amount')
  eq(G.glyphNameFor(null), 'amount')
  eq(G.glyphNameFor(undefined), 'amount')
  eq(G.glyphNameFor({}), 'amount')
  eq(G.glyphNameFor(T({ name: 'Thing', inputMethod: 'unknown' })), 'amount')
  eq(G.glyphNameFor(null, { kind: 'nonsense' }), 'amount')
  // Inherited keys are not answers.
  eq(G.glyphNameFor(T({ name: 'Thing', inputMethod: 'toString' })), 'amount')
  eq(G.glyphNameFor(T({ name: 'Thing', icon: 'constructor' })), 'amount')
})

/* ---- emoji edge cases ---- */

const E = (icon, name = 'Thing') => G.glyphNameFor(T({ name, icon, inputMethod: 'value' }))

check('variation selectors: with, without, or text presentation', () => {
  eq(E('🏋️'), 'strength', 'U+1F3CB U+FE0F')
  eq(E('🏋'), 'strength', 'U+1F3CB')
  eq(E('🏋︎'), 'strength', 'U+1F3CB U+FE0E')
  eq(E('⚖️'), 'weight')
  eq(E('⚖'), 'weight')
  eq(E('🕯️'), 'meditate')
  eq(E('✏️'), 'notes')
  eq(E('⏱️'), 'time')
  eq(E('♟️'), 'trophy')
  eq(E('☮️'), 'meditate')
})

check('ZWJ sequences: read part by part', () => {
  eq(E('🏃‍♀️'), 'run', 'woman running')
  eq(E('🏃‍♂️'), 'run', 'man running')
  eq(E('🏃‍♀️‍➡️'), 'run', 'woman running facing right')
  eq(E('🏋️‍♀️'), 'strength', 'woman lifting')
  eq(E('🧘‍♂️'), 'meditate')
  eq(E('🧑‍🌾'), 'garden', 'farmer: the sheaf names it')
  eq(E('👩‍🌾'), 'garden')
  eq(E('👩‍🍳'), 'amount', 'cook: nothing in the table, so the input method')
  eq(E('👩‍🍳', 'Bread baking'), 'amount')
  eq(E('👨‍👩‍👧', 'Family dinner'), 'amount', 'a family: no part answers, the name has no word either')
  eq(E('👨‍👩‍👧', 'Family run'), 'run', 'then the name')
  eq(G.emojiParts('🧑‍🌾'), ['🧑', '🌾'])
})

check('skin tones', () => {
  eq(E('🏃🏽'), 'run')
  eq(E('💪🏿'), 'strength')
  eq(E('🧘🏻‍♀️'), 'meditate')
  eq(E('🤸🏾‍♂️'), 'stretch')
  eq(E('🚴🏼'), 'run')
  eq(G.emojiParts('🏃🏽‍♀️'), ['🏃', '♀'])
})

check('spaces, several emoji, keycaps, flags and plain text', () => {
  eq(E(' 🏃'), 'run', 'a leading space')
  eq(E('🙂🏃'), 'mood', 'the first emoji answers')
  eq(E('🏃🙂'), 'run')
  eq(E('🙂 🏃'), 'mood')
  eq(E('1️⃣'), 'amount', 'a keycap')
  eq(E('🇬🇧'), 'amount', 'a flag')
  eq(E('🏴󠁧󠁢󠁳󠁣󠁴󠁿'), 'amount', 'a tag sequence')
  eq(E('R', 'Run'), 'run', 'a letter is no emoji: the name answers')
  eq(E(''), 'amount')
  eq(E(null), 'amount')
  eq(E(5), 'amount')
  eq(G.emojiParts(''), [])
  eq(G.emojiParts(null), [])
  eq(G.emojiParts('🙂🏃'), ['🙂'])
})

/* ---- the emoji (D-37) ---- */

check('every glyph stands in as an emoji, and no two kinds as the same one', () => {
  for (const g of G.TRACKER_GLYPHS) assert.ok(G.emojiOf(G.GLYPH_EMOJI[g]) === G.GLYPH_EMOJI[g], `${g}: ${G.GLYPH_EMOJI[g]}`)
  eq(Object.keys(G.GLYPH_EMOJI).sort(), [...G.TRACKER_GLYPHS].sort(), 'one for each glyph, no more')
  eq(new Set(Object.values(G.GLYPH_EMOJI)).size, G.TRACKER_GLYPHS.length, 'each its own')
  // A workout's stand-in is its template's own emoji.
  for (const sport of SPORT_IDS) eq(G.SPORT_EMOJI[sport], PRESETS[`workout-${sport}`]?.icon, `workout-${sport}`)
  eq(Object.keys(G.SPORT_EMOJI).sort(), [...SPORT_IDS].sort())
  eq(G.SPORT_EMOJI.run, G.GLYPH_EMOJI.run)
})

check('emojiOf: the first emoji a field holds, whole', () => {
  eq(G.emojiOf('🎸'), '🎸')
  eq(G.emojiOf(' 🎸 '), '🎸')
  eq(G.emojiOf('🏃🏽‍♀️'), '🏃🏽‍♀️', 'a skin tone and a ZWJ sequence stay whole')
  eq(G.emojiOf('🏋️'), '🏋️', 'the variation selector stays')
  eq(G.emojiOf('🇯🇵'), '🇯🇵', 'a flag')
  eq(G.emojiOf('1️⃣'), '1️⃣', 'a keycap')
  eq(G.emojiOf('🙂🏃'), '🙂', 'the first of two')
  eq(G.emojiOf('PenLine'), '', 'a legacy icon name')
  eq(G.emojiOf('12'), '', 'digits alone')
  eq(G.emojiOf(''), '')
  eq(G.emojiOf(null), '')
  eq(G.emojiOf(undefined), '')
})

check('emojiFor: its own emoji, else the one its kind stands in as', () => {
  eq(G.emojiFor(T({ name: 'Guitar', icon: '🎸', inputMethod: 'value' })), '🎸', 'its own')
  eq(G.emojiFor(T({ name: 'Evening jog', icon: '🎸', inputMethod: 'value' })), '🎸', 'its own, whatever its name')
  eq(G.emojiFor(T({ name: 'Evening jog', inputMethod: 'value' })), EM.run, 'a word in its name')
  eq(G.emojiFor(T({ name: 'Thing', inputMethod: 'toggle' })), EM.yesNo, 'how it is logged')
  eq(G.emojiFor(T({ name: 'Thing', icon: 'PenLine', inputMethod: 'counter' })), EM.count, 'a legacy icon name is none')
  eq(G.emojiFor({ substrate: 'time', value: { name: 'Thing' } }), EM.time, 'what it is')
  eq(G.emojiFor({ substrate: 'dataset', value: { name: 'Laps', entryMode: 'workout', sport: 'swim' } }), G.SPORT_EMOJI.swim, 'a workout wears its sport')
  eq(G.emojiFor({ substrate: 'dataset', value: { name: 'Laps', entryMode: 'workout', sport: 'curling' } }), G.SPORT_EMOJI.run, 'a sport the app doesn’t know')
  eq(G.emojiFor(null), EM[G.FALLBACK_GLYPH])
  eq(G.emojiFor({}), EM[G.FALLBACK_GLYPH])
  // Never empty, and the same on every call, for every fixture tracker.
  for (const t of all) {
    const e = G.emojiFor(t)
    assert.ok(e && G.emojiOf(e) === e, `${t.value?.name}: ${e}`)
    eq(G.emojiFor(JSON.parse(JSON.stringify(t))), e, `${t.value?.name}: a copy`)
    if (G.emojiOf(t.value?.icon)) eq(e, G.emojiOf(t.value.icon), `${t.value.name}: its own`)
    // A caller's kind changes nothing, for one with no emoji too (the
    // colours variant's Kitchen reno, a project).
    for (const kind of ['rating', 'amount', 'workout']) eq(G.emojiFor(t, { kind }), e, `${t.value?.name} with kind ${kind}`)
  }
})

/* ---- the colour ---- */

check('colorIdOf: the label or the hex, else grey', () => {
  eq(G.colorIdOf({ value: { color: 'brick' } }), 'brick')
  eq(G.colorIdOf({ value: { color: ' Slate ' } }), 'slate', 'case and spaces are forgiven')
  eq(G.colorIdOf({ value: { color: '#3E6CA0' } }), '#3E6CA0', 'a hex is a colour of its owner’s own (D-37)')
  eq(G.colorIdOf({ value: { color: ' #3e6ca0 ' } }), '#3E6CA0', 'in one spelling')
  eq(G.colorIdOf({ value: { color: '#3E6CA' } }), 'grey', 'half a hex is no colour')
  eq(G.colorIdOf({ value: { color: 'grey' } }), 'grey')
  eq(G.colorIdOf({ value: { color: 'teal' } }), 'grey', 'an unknown id')
  eq(G.colorIdOf({ value: { color: '' } }), 'grey')
  eq(G.colorIdOf({ value: {} }), 'grey', 'no colour (Weight)')
  eq(G.colorIdOf({}), 'grey')
  eq(G.colorIdOf(null), 'grey')
  eq(G.colorIdOf(undefined), 'grey')
  eq(G.colorIdOf('moss'), 'moss', 'the raw field reads too')
  for (const id of LABEL_IDS) eq(G.colorIdOf({ value: { color: id } }), id)
})

check('every fixture tracker paints with a label id, a colour of its own or grey, as labelOf says', () => {
  for (const t of all) {
    const c = G.colorIdOf(t)
    assert.ok(c === 'grey' || LABEL_IDS.includes(c) || /^#[0-9A-F]{6}$/.test(c), `${t.value.name}: ${c}`)
    eq(c, labelOf(t) || 'grey', t.value.name)
  }
  eq(G.colorIdOf(byName.get('Weight')[0]), 'grey', 'Weight has no colour (D5, DD3)')
  eq(G.colorIdOf(byName.get('Run')[0]), 'brick')
})

/* ---- the two pickers' words ---- */

check('Pick an emoji: the note under the search, the group it opens on, its words', () => {
  eq(P.searchNote('', searchEmojis('')), '', 'nothing typed, nothing said')
  eq(P.searchNote('   ', searchEmojis('   ')), '')
  eq(P.searchNote('guitar', searchEmojis('guitar')), '', 'a search that fits says nothing')
  eq(P.searchNote(' qqzz ', searchEmojis(' qqzz ')), 'No emoji for “qqzz”. Try another word.', 'the word as typed, less its spaces')
  eq(P.searchNote('a', { emojis: Array(300).fill('x'), total: 412 }), 'The first 300 of 412. Add a word to narrow it.')
  const wide = searchEmojis('face', 20)
  assert.ok(wide.total > wide.emojis.length, 'more faces than twenty')
  eq(P.searchNote('face', wide), `The first 20 of ${wide.total}. Add a word to narrow it.`)

  eq(P.emojiGroupOf(''), EMOJI_CATEGORIES[0].id, 'none held: the first group')
  eq(P.emojiGroupOf(null), EMOJI_CATEGORIES[0].id)
  eq(P.emojiGroupOf('PenLine'), EMOJI_CATEGORIES[0].id, 'a word an old client stored')
  eq(P.emojiGroupOf('🎸'), 'objects')
  eq(P.emojiGroupOf('⏰'), 'travel')
  eq(P.emojiGroupOf('🇯🇵'), 'flags')
  eq(P.emojiGroupOf('🏃'), 'people')
  eq(P.emojiGroupOf('🥦'), 'food')
  for (const c of EMOJI_CATEGORIES) eq(P.emojiGroupOf(c.emojis[0][0]), EMOJI_CATEGORIES.find((x) => x.emojis.some(([e]) => e === c.emojis[0][0])).id)

  eq(P.EMOJI_SUGGESTIONS, 8)
  eq(P.suggestedHeading('Guitar'), 'Suggested for Guitar')
  eq(P.suggestedHeading('  Morning run '), 'Suggested for Morning run')
  eq(P.suggestedHeading(''), 'Suggested')
  eq(P.suggestedHeading('   '), 'Suggested')
  eq(P.suggestedHeading(undefined), 'Suggested')
  eq(P.useEmojiWords('🎸'), 'Use 🎸')
  eq(P.useEmojiWords(''), 'Pick an emoji')
})

check('Pick a colour: the seven with grey last, the line for a colour drawn a shade off, the hex error', () => {
  eq(P.PRESET_COLOURS, ['brick', 'slate', 'mustard', 'moss', 'plum', 'kraft', 'grey'])
  eq(P.adjustedNote('#C2267A'), '', 'drawn as picked')
  eq(P.adjustedNote('#FFFFFF'), '', 'white and black are drawn as picked')
  eq(P.adjustedNote('#000000'), '')
  eq(P.adjustedNote('#FF0000'), 'Drawn a little darker, so the words on it stay readable.')
  eq(P.adjustedNote('#808080'), 'Drawn a little darker, so the words on it stay readable.')
  eq(P.adjustedNote('#909090'), 'Drawn a little lighter, so the words on it stay readable.')
  eq(P.adjustedNote('#D98A00'), 'Drawn a little lighter, so the words on it stay readable.')
  eq(P.adjustedNote('#d98a00'), 'Drawn a little lighter, so the words on it stay readable.', 'in any spelling')
  eq(P.adjustedNote('brick'), '', 'a label is no hex')
  eq(P.adjustedNote(''), '')
  eq(P.HEX_ERROR, 'Use six letters or digits: 0 to 9 and A to F.')
})

/* ---- one source of truth ---- */

function filesUnder(dir) {
  const out = []
  for (const name of readdirSync(dir)) {
    const p = join(dir, name)
    if (statSync(p).isDirectory()) out.push(...filesUnder(p))
    else if (/\.(js|jsx|mjs)$/.test(name)) out.push(p)
  }
  return out
}
const SRC = filesUnder(join(ROOT, 'src')).map((p) => ({ path: relative(ROOT, p), text: readFileSync(p, 'utf8') }))

check('the old helpers stay gone', () => {
  for (const gone of ['src/screens/tracker/TrackerIcon.jsx', 'src/screens/checkin/trackerGlyph.jsx', 'src/screens/home/Glyph.jsx']) {
    assert.ok(!existsSync(join(ROOT, gone)), `${gone} is back: draw screens/shared/TrackerGlyph.jsx instead`)
  }
})

check('no other file maps a tracker to a glyph', () => {
  const OWN = new Set(['src/utils/trackerGlyph.js'])
  const pattern = /\b(glyphFor|glyphName|EMOJI_GLYPH|NAME_GLYPH|KIND_GLYPH|SPORT_GLYPH|SUBSTRATE_GLYPH|BY_EMOJI|BY_WORD|BY_KIND)\b/
  const hits = SRC.filter((f) => !OWN.has(f.path) && pattern.test(f.text)).map((f) => `${f.path}: ${f.text.match(pattern)[0]}`)
  eq(hits, [], 'use utils/trackerGlyph.js#glyphNameFor (or screens/shared/TrackerGlyph.jsx)')
})

check("a tracker is never drawn with its kind's icon: kind icons are for New tracker's kind cards", () => {
  // New tracker's kinds (D7) and New challenge's "It counts" lead with the
  // kind's icon; a tracker (a preview, an idea, a row) wears TrackerGlyph.
  const kindIcon = /<KindIcon\b/g
  const hits = []
  for (const f of SRC) {
    if (!/^src\/(screens|app)\//.test(f.path)) continue
    f.text.split('\n').forEach((line, i) => {
      if (kindIcon.test(line) && !/<ChoiceCard\b/.test(line)) hits.push(`${f.path}:${i + 1}: ${line.trim().slice(0, 100)}`)
      kindIcon.lastIndex = 0
    })
  }
  eq(hits, [], 'draw <TrackerGlyph tracker={draftAsTracker(draft)} /> for a tracker')
  const preview = SRC.find((f) => f.path === 'src/screens/create/Preview.jsx')
  assert.ok(preview, 'src/screens/create/Preview.jsx')
  assert.ok((preview.text.match(/<TrackerGlyph\b/g) || []).length >= 2, 'Preview.jsx draws the card head and the list row with TrackerGlyph')
  assert.ok(!/kindById|Icons\[[^\]]*\.icon\]/.test(preview.text), 'Preview.jsx picks no kind icon')
  assert.ok(/draftAsTracker\(/.test(preview.text) && /live\?\.tracker/.test(preview.text), 'Preview.jsx: the draft as it would save, or the tracker as Save would leave it')
  const steps = SRC.find((f) => f.path === 'src/screens/create/Steps.jsx')
  assert.ok(/<TrackerGlyph tracker=\{draftAsTracker\(/.test(steps.text), "Steps.jsx: an idea row wears the glyph of the tracker it makes")
})

check('every challenge row passes the tracker you count it with', () => {
  const hits = []
  for (const f of SRC) {
    for (const m of f.text.matchAll(/<ChallengeIcon\b[^>]*\/>/g)) if (!/\btracker=\{/.test(m[0])) hits.push(`${f.path}: ${m[0]}`)
  }
  eq(hits, [], 'pass tracker={…} (null when you count it with none), so a streak wears it')
  assert.ok(SRC.some((f) => f.path === 'src/screens/groups/GroupPage.jsx' && /<ChallengeIcon challenge=\{challenge\} tracker=\{yours\}/.test(f.text)), "GroupPage passes your participation's tracker")
})

check("screens paint a tracker with colorIdOf, not their own labelOf(...) || 'grey'", () => {
  // Any `labelOf(x) || 'grey'` in a screen: colorIdOf takes a record or a raw colour.
  const fallback = /labelOf\([^()]*\)\s*\|\|\s*['"]grey['"]/
  const own = SRC.filter((f) => /^src\/(screens|app)\//.test(f.path) && fallback.test(f.text)).map((f) => `${f.path}: ${f.text.match(fallback)[0]}`)
  eq(own, [], 'use utils/trackerGlyph.js#colorIdOf')
  // A tracker record passed to labelOf in a screen (a draft's or a preset's
  // `.color` field is not a tracker and may still read it directly).
  const pattern = /labelOf\((?:t|tracker|[\w.?]*\.tracker)\)/
  const hits = SRC.filter((f) => /^src\/(screens|app)\//.test(f.path) && pattern.test(f.text)).map((f) => `${f.path}: ${f.text.match(pattern)[0]}`)
  eq(hits, [], 'use utils/trackerGlyph.js#colorIdOf')
})

console.log(`check-glyphs: ${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
