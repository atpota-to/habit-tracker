// What a connected tracker's last forward sync couldn't do, in words
// (trackerStore#useConnectionNote): 'uncounted' when it counts how many new
// values show up ("How many new ones") over more records than one read takes,
// so it couldn't tell which values are new (the artists among plays, the
// languages among posts: whatever its field holds) and counted nothing. The
// tracker's page says so on its Counts row (`row`); its settings say why and
// what would work (`settings`): counting each record instead, which counts
// something else. Pure, so scripts/check-connection.mjs asserts it.
import { sourceOf } from '../../../utils/connectionForm.js'

/**
 * `{ row, settings }` for a connection note, or null when there is none
 * (no note, or one this doesn't know). `connection` is the tracker's.
 */
export function connectionNoteWords(note, connection = null) {
  if (note !== 'uncounted') return null
  const { one, many } = sourceOf(connection?.collection)
  // It is the values in its field that are new or not (the metric card's
  // "A value counts the first time it shows up"), never the records, and a
  // count of the records is a different figure, so it says that too.
  return {
    row: 'New ones aren’t being counted',
    settings: `There are too many ${many} to tell which values are new, so nothing new is counted. Counting how many ${many} there are would work, but it counts every ${one}, not just new values.`,
  }
}
