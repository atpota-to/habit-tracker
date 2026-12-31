// When a rise in level is said, and what is kept of it (app/effects/
// LevelWatcher.jsx).
//
// PURE. Two marks of the highest level already said. The progress record's
// `claimedLevel` is public and follows the account, so it holds only the level
// other people can see; one that private spaces lifted higher would tell them
// how much is in there. This device's mark (the store's `levelSaid`, in its
// snapshot) holds your own level whole.

/**
 * What a level that has held does: `{ say, from, record, device }`.
 *
 * - `level` yours, `publicLevel` what other people see (leveling.js#ownLeveling);
 * - `record` the progress record's mark and `device` this device's, null for none;
 * - `loaded`: a load this session came back whole. Without one nothing happens:
 *   a mark made from a snapshot or a failed read would stand on nothing.
 *
 * `say`: tell them, naming the rise from `from`. `record` and `device`: the
 * mark to write, null to leave it. A mark is never lowered.
 *
 * The first level ever read is taken without a word, and so is the first one
 * on a device where private spaces make up part of it: the record can't say
 * whether it was said elsewhere.
 */
export function claimStep({ level, publicLevel = level, record = null, device = null, loaded = false }) {
  if (!loaded || !Number.isFinite(level)) return { say: false, from: null, record: null, device: null }
  const seen = Math.min(level, publicLevel)
  const from = record == null && device == null ? null : Math.max(record ?? 0, device ?? 0)
  const unknown = from === null || (device == null && level > publicLevel)
  return {
    say: !unknown && level > from,
    from,
    record: record == null || seen > record ? seen : null,
    device: device == null || level > device ? level : null,
  }
}
