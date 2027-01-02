#!/usr/bin/env node
/**
 * check-tile-order — trackers put in another order on the board (D-79; spec
 * §6 "Trackers, board", §10.91).
 *
 *   src/utils/trackerOrder.js   where each tracker's `position` puts it, and
 *                               what a move has to write
 *   src/utils/tileDrag.js       where a held tile would go, in the grid the
 *                               board draws (its holes filled)
 *   src/utils/boardGroups.js    which groups follow it: the trackers in no
 *                               area or no check-in, never an area's or a
 *                               check-in's, which keep their own order
 *
 * What the store writes for a move, in each kind of group, is in
 * check-tracker-models; the field's parity across the six lexicons in
 * validate-lexicons. The cells below are worked out by hand from CSS Grid's
 * own placement; the drag itself is tried with the harness's --drag.
 *
 *   node scripts/check-tile-order.mjs     → exits 0, prints a line per group
 */
import { EDGE, EDGE_SPEED, edgeScroll, nearestPlace, placeTiles, slotsFor } from '../src/utils/tileDrag.js'
import { POSITION_GAP, byPosition, movedTo, positionOf, positionsFor } from '../src/utils/trackerOrder.js'
import { checkinGroups, folderGroups } from '../src/utils/boardGroups.js'

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
function eq(a, b, what) {
  ok(JSON.stringify(a) === JSON.stringify(b), `${what}: got ${JSON.stringify(a)}, want ${JSON.stringify(b)}`)
}
function group(name, fn) {
  const before = failures
  try {
    fn()
  } catch (e) {
    failures++
    console.error(`  ✗ ${name} threw: ${e.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}

const ME = 'did:plc:me'
const T = (name, position, over = {}) => ({
  uri: `at://${ME}/app.ethogram.number/${name}`,
  rkey: name,
  substrate: 'number',
  value: { name, inputMethod: 'counter', ...(position === undefined ? {} : { position }), ...over },
})
const names = (list) => list.map((t) => t.value.name).join(' ')
// The list as it reads once what a move writes is written.
const written = (list, moved) => {
  const put = new Map(positionsFor(list, moved.uri).map((x) => [x.uri, x.position]))
  return list.map((t) => (put.has(t.uri) ? T(t.value.name, put.get(t.uri)) : t))
}

group('a tracker’s position', () => {
  eq(positionOf(T('a', 3)), 3, 'a whole number')
  eq(positionOf(T('a', 0)), 0, 'nought is one')
  eq(positionOf(T('a', -7)), -7, 'and so is one below it')
  for (const bad of [undefined, null, '3', 1.5, NaN, 2 ** 60]) eq(positionOf(T('a', bad)), null, `${String(bad)} is none`)
  eq(positionOf(null), null, 'nor has no tracker at all')
})

group('the order positions make', () => {
  const plain = [T('a'), T('b'), T('c')]
  ok(byPosition(plain) === plain, 'nobody placed: the very same list')
  eq(names(byPosition([T('a', 30), T('b', 10), T('c', 20)])), 'b c a', 'lower is earlier')
  eq(names(byPosition([T('a', 30), T('new'), T('b', 10), T('newer')])), 'new newer b a', 'those never placed first, as they came')
  eq(names(byPosition([T('a', 5), T('b', 5)])), 'a b', 'the same number twice: as they came')
  eq(byPosition(null), [], 'no list')
})

group('a move in a list', () => {
  const list = ['a', 'b', 'c', 'd']
  eq(movedTo(list, 0, 2).join(''), 'bcad', 'later')
  eq(movedTo(list, 3, 1).join(''), 'adbc', 'earlier')
  eq(list.join(''), 'abcd', 'the list given is left as it was')
  for (const [from, to] of [[1, 1], [-1, 2], [0, 4], [9, 0]]) ok(movedTo(list, from, to) === list, `${from} to ${to} is no move`)
})

group('what a move writes', () => {
  // The first move where nothing was placed: every one gets a number.
  const first = [T('b'), T('a'), T('c')]
  const puts = positionsFor(first, first[1].uri)
  eq(puts.map((x) => x.position / POSITION_GAP), [1, 2, 3], 'the first move numbers them all')
  eq(names(byPosition([T('c', 3 * POSITION_GAP), T('a', 2 * POSITION_GAP), T('b', POSITION_GAP)])), 'b a c', 'and they read back in that order')

  // From then on, one: the tracker that moved.
  const placed = [T('b', 100), T('a', 200), T('c', 300), T('d', 400)]
  const between = movedTo(placed, 3, 1)
  eq(positionsFor(between, placed[3].uri), [{ uri: placed[3].uri, position: 150 }], 'between two: half way, and nothing else')
  eq(positionsFor(movedTo(placed, 3, 0), placed[3].uri), [{ uri: placed[3].uri, position: 100 - POSITION_GAP }], 'to the front: before the first')
  eq(positionsFor(movedTo(placed, 0, 3), placed[0].uri), [{ uri: placed[0].uri, position: 400 + POSITION_GAP }], 'to the end: after the last')
  eq(positionsFor(placed, placed[1].uri), [], 'moved nowhere: nothing')

  // A new tracker sits first with no number, and is given one when it or another moves past it.
  const withNew = [T('b', 100), T('new'), T('a', 200)]
  eq(positionsFor(withNew, withNew[1].uri), [{ uri: withNew[1].uri, position: 150 }], 'a new one put among the placed')
  const passed = [T('a', 200), T('new'), T('b', 100)]
  const after = written(passed, passed[0])
  eq(names(byPosition([...after].reverse())), 'a new b', 'one put before a new one: both are numbered, and it holds')
  ok(positionsFor(passed, passed[0].uri).every((x) => x.uri !== passed[2].uri), 'the one that was placed keeps its number')

  // No room, or an order that isn't one: numbered again.
  const tight = [T('a', 1), T('x', 9), T('b', 2)]
  eq(positionsFor(tight, tight[1].uri).map((x) => x.position / POSITION_GAP), [1, 2, 3], 'no whole number left between two')
  const twins = [T('a', 5), T('x', 9), T('b', 5)]
  eq(names(byPosition(written(twins, twins[1]))), 'a x b', 'two with one number (another device)')
  const huge = [T('a', Number.MAX_SAFE_INTEGER - 1), T('x', 1)]
  ok(written(huge, huge[1]).every((t) => Number.isSafeInteger(t.value.position)), 'never past the largest whole number')
})

group('any number of moves reads back as it was put', () => {
  // A made-up run of moves, the same each time: list what was asked for beside what the records say.
  let seed = 7
  const next = (n) => (seed = (seed * 48271) % 2147483647) % n
  let list = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'].map((n) => T(n))
  let wrote = 0
  let bad = 0
  for (let i = 0; i < 2000; i++) {
    const from = next(list.length)
    const to = next(list.length)
    const moved = movedTo(list, from, to)
    if (moved === list) continue
    wrote += positionsFor(moved, list[from].uri).length
    list = written(moved, list[from])
    if (names(byPosition([...list].sort((a, b) => (a.rkey < b.rkey ? -1 : 1)))) !== names(list)) bad++
  }
  eq(bad, 0, 'moves that read back in another order')
  ok(wrote < 2000 * 2, `about one write a move (${wrote} for 2000)`)
})

group('the cells a grid gives its tiles', () => {
  const cells = (spans, columns, opts) => placeTiles(spans, columns, opts).map((c) => `${c.row}${c.col}`).join(' ')
  eq(cells([1, 1, 1], 2), '00 01 10', 'halves, two across')
  eq(cells([1, 2, 1], 2), '00 10 01', 'a half fills the hole a wide one left')
  eq(cells([1, 2, 1], 2, { dense: false }), '00 10 20', 'and leaves it where the grid isn’t dense')
  eq(cells([2, 1, 2], 1), '00 10 20', 'one column: a wide tile is as wide as it')
  eq(cells([1, 1, 1, 2, 1], 4), '00 01 02 10 03', 'four across')
})

group('where a held tile would be drawn', () => {
  // Two columns of 100 with gaps of 10: a wide tile (span 2), then four halves.
  const tiles = [{ span: 2, height: 80 }, ...[50, 60, 70, 40].map((height) => ({ span: 1, height }))]
  const at = (from) => slotsFor({ tiles, from, columns: 2, columnWidth: 100, gapX: 10, gapY: 10 })
  const wide = at(0)
  eq(wide.map((s) => s.y), [0, 70, 70, 150, 150], 'the wide one: first, or under as many rows as come before it')
  ok(wide.every((s) => s.x === 0 && s.w === 210 && s.h === 80), 'always the whole width')
  const half = at(1)
  eq(half.map((s) => `${s.x},${s.y}`), ['0,0', '0,90', '110,90', '0,170', '110,170'], 'a half one: each cell')
  eq(half.map((s) => s.h), [60, 60, 60, 50, 50], 'each as tall as its row’s tallest: the 60 beside it, then itself beside the 40')
})

group('the place nearest the held tile', () => {
  const slots = [
    { x: 0, y: 0, w: 100, h: 100 },
    { x: 110, y: 0, w: 100, h: 100 },
    { x: 0, y: 110, w: 100, h: 100 },
  ]
  eq(nearestPlace(slots, 50, 50, 0), 0, 'over its own')
  eq(nearestPlace(slots, 104, 50, 0), 0, 'not yet half way to the next')
  eq(nearestPlace(slots, 106, 50, 0), 1, 'past half way')
  eq(nearestPlace(slots, 106, 50, 2), 1, 'whichever it was lifted from: the finger’s place alone says')
  eq(nearestPlace(slots, 50, 900, 0), 2, 'far under them all: the last')
  const twice = [slots[0], slots[1], { ...slots[1] }, slots[2]]
  eq(nearestPlace(twice, 160, 50, 3), 2, 'two places drawn in one spot: the one nearer where it was')
  eq(nearestPlace(twice, 160, 50, 0), 1, 'from the other side, the other')
})

group('the page goes on near an edge', () => {
  eq(edgeScroll(400, 60, 780), 0, 'not in the middle')
  eq(edgeScroll(60, 60, 780), -EDGE_SPEED, 'up, at the top')
  eq(edgeScroll(780, 60, 780), EDGE_SPEED, 'down, at the foot')
  eq(edgeScroll(780 - EDGE / 2, 60, 780), EDGE_SPEED / 2, 'half as fast half way in')
  eq(edgeScroll(2000, 60, 780), EDGE_SPEED, 'and no faster past it')
  ok(edgeScroll(110, 60, 120) > 0 && edgeScroll(90, 60, 120) === 0, 'a window too short for both keeps a middle')
  eq(edgeScroll(50, 100, 100), 0, 'no room at all')
})

group('which groups follow it', () => {
  const run = T('Run', 900)
  const swim = T('Swim', 100)
  const walk = T('Walk')
  const old = T('Old', 1, { archivedAt: '2026-01-01T00:00:00.000Z' })
  const trackers = [run, swim, walk, old]
  const said = (groups) => groups.map((g) => `${g.title}: ${names(g.trackers)}`).join(' | ')
  const area = { uri: `at://${ME}/app.ethogram.folder/f`, rkey: 'f', value: { name: 'Body', members: [run.uri, swim.uri] } }
  eq(said(folderGroups(trackers, [])), 'null: Walk Swim Run', 'no areas: the positions, a new one first, none archived')
  eq(said(folderGroups(trackers, [area])), 'Body: Run Swim | In no area: Walk', 'an area keeps its members’ order')
  const gym = T('Gym', 50)
  eq(said(folderGroups([...trackers, gym], [area])), 'Body: Run Swim | In no area: Walk Gym', 'and the ones in none keep theirs')
  const now = new Date(2026, 9, 18, 9)
  const checkins = { checkins: [{ id: 'morning', name: 'Morning', trackers: [run.uri, walk.uri], schedule: { kind: 'anytime' } }] }
  eq(said(checkinGroups({ trackers: [...trackers, gym], checkins, now })), 'Morning check-in: Run Walk | Not in a check-in: Gym Swim', 'a check-in keeps the order it asks in')
})

console.log(`\n${checks - failures} of ${checks} checks passed`)
process.exit(failures ? 1 : 0)
