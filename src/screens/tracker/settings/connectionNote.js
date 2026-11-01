// What a connected tracker's last forward sync couldn't do, in words
// (trackerStore#useConnectionNote): 'uncounted' when it counts how many new
// values show up ("How many new ones") over more records than one read takes,
// so it couldn't tell which are new and counted nothing. The tracker's page
// says so on its Counts row (`row`); its settings say why and what would
// work (`settings`): counting each record instead. Pure, so
// scripts/check-connection.mjs asserts it.
import { sourceOf } from '../../../utils/connectionForm.js'

/**
 * `{ row, settings }` for a connection note, or null when there is none
 * (no note, or one this doesn't know). `connection` is the tracker's.
 */
export function connectionNoteWords(note, connection = null) {
  if (note !== 'uncounted') return null
  const many = sourceOf(connection?.collection).many
  return {
    row: 'New ones aren’t being counted',
    settings: `There are too many ${many} to tell which ones are new, so nothing new is counted. Change it to count how many ${many} there are instead.`,
  }
}
