// The landing page's model (pure; plan P6.1, P7.5). The signed-out page
// explains the app by showing it: the sample week
// (utils/landingSample.js#buildLandingWeek, in the store's own record shapes)
// run through the board's own tile model (utils/boardTiles.js#tileModel), so
// what a visitor sees is what the app draws for a real week, not a picture
// of one.
//
//   landingModel(now)  { moment, sample, tiles, challenge }
//
// The sample is drawn at landingMoment(now), the Sunday evening on or before
// the visit, so it is a whole week on any day (a Monday visitor sees the
// same full week as a Sunday one). `now` is always an argument; nothing here
// reads the clock, the store or the DOM (scripts/check-welcome.mjs runs it
// under plain Node).

import { buildLandingWeek, landingMoment } from './landingSample.js'
import { tileModel } from './boardTiles.js'
import { formatFixed } from './format.js'

/**
 * The trackers the landing's board draws, in order: one of each way of
 * keeping track (an amount, a count, a yes or no, a rating, a time, a
 * project, a measurement, a journal). On desktop the first four sit beside
 * the headline and the challenge beside the last two.
 */
export const LANDING_TILES = ['Run', 'Water', 'Stretch', 'Mood', 'Reading', 'Kitchen reno', 'Weight', 'Garden log']

/** The sample challenge (D13, DD1's rail): ranks, never a score on a person. */
export const LANDING_CHALLENGE = {
  name: 'Autumn kilometres',
  meta: 'Public challenge · 13 days left',
  unit: 'km',
  color: 'brick',
  rows: [
    { id: 'jb', rank: 1, name: 'Jonas Berg', initials: 'JB', value: formatFixed(58.3, 1), fraction: 1 },
    { id: 'mo', rank: 2, name: 'Mira Okafor', initials: 'MO', value: formatFixed(52, 1), fraction: 52 / 58.3 },
    { id: 'you', rank: 3, name: 'You', value: formatFixed(47.6, 1), fraction: 47.6 / 58.3, you: true },
  ],
  line: `${formatFixed(4.4, 1)} km to 2nd. Tonight’s run counts.`,
}

const byName = (trackers, name) => trackers.find((t) => t.value?.name === name)

/** The board's tiles: [{ tracker, model }] in LANDING_TILES order (utils/boardTiles.js#tileModel). */
function tilesFor(sample, now) {
  const ctx = { trackers: sample.trackers, entriesByTracker: sample.entriesByTracker }
  return LANDING_TILES.map((name) => byName(sample.trackers, name))
    .filter(Boolean)
    .map((t) => ({ tracker: t, model: shortMeta(tileModel(t, sample.entriesByTracker[t.uri] || [], { now, ctx })) }))
}

// A trend's "−0.9 kg this month" wraps over two lines beside the name in a
// desktop tile a quarter of the landing's measure; the figure alone fits
// (its chart's words still say "this month").
function shortMeta(model) {
  if (model?.kind !== 'trend' || model.metaShort || !/ this month$/.test(model.meta || '')) return model
  return { ...model, metaShort: model.meta.replace(/ this month$/, '') }
}

/**
 * Everything the landing draws from the sample week, drawn at
 * landingMoment(now) (the Sunday evening on or before `now`):
 *   moment     that Sunday at 20:20
 *   sample     the week itself (buildLandingWeek)
 *   tiles      [{ tracker, model }] for the board
 *   challenge  the sample standings (LANDING_CHALLENGE)
 */
export function landingModel(now = new Date()) {
  const at = landingMoment(now)
  const sample = buildLandingWeek(at)
  return {
    moment: at,
    sample,
    tiles: tilesFor(sample, at),
    challenge: LANDING_CHALLENGE,
  }
}

export default landingModel
