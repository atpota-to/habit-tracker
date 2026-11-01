// What a connected tracker's last forward sync couldn't do, in words
// (trackerStore#useConnectionNote). 'uncounted' when it counts how many new
// values show up ("How many new ones") over more records than one read takes,
// so it couldn't tell which values are new (the artists among plays, the
// languages among posts: whatever its field holds) and counted nothing. The
// tracker's page says so once, in its head's place (`row`, notedHero; the
// inspector's figure too), as do its Trackers row and board tile
// (notedTile); its settings say why and what would work (`settings`):
// counting each record instead, which counts something else. 'undated' when its day comes from another field ("The
// date it counts on" set to something other than the record's own date)
// over more records than one read takes: a record not read could fall on
// any day, so no day can be counted as whole and nothing new is counted
// (utils/connection.js#datedByKey). The row says the same; its settings say
// that leaving that field blank would work. Pure, so
// scripts/check-connection.mjs asserts it.
import { sourceOf } from '../../../utils/connectionForm.js'

/**
 * `{ row, settings }` for a connection note, or null when there is none
 * (no note, or one this doesn't know). `connection` is the tracker's.
 */
export function connectionNoteWords(note, connection = null) {
  if (note !== 'uncounted' && note !== 'undated') return null
  const { one, many } = sourceOf(connection?.collection)
  if (note === 'undated') {
    return {
      row: 'New ones aren’t being counted',
      settings: `There are too many ${many} to read them all, and each one’s day comes from another field, so nothing new is counted. Leaving “The date it counts on” blank would work.`,
    }
  }
  // It is the values in its field that are new or not (the metric card's
  // "A value counts the first time it shows up"), never the records, and a
  // count of the records is a different figure, so it says that too.
  return {
    row: 'New ones aren’t being counted',
    settings: `There are too many ${many} to tell which values are new, so nothing new is counted. Counting how many ${many} there are would work, but it counts every ${one}, not just new values.`,
  }
}

/**
 * A tracker page's head (utils/trackerPage.js#heroModel's `{ label, value,
 * unit, progress, note }`) while its connection isn't counting (`noted`,
 * connectionNoteWords' answer): no figure for today or the week, which
 * would print a 0 or a short total as a fact (architecture rule 9), and the
 * row's words as the note. Without a note, the head as it is.
 */
export function notedHero(hero, noted) {
  if (!noted) return hero
  return { label: '', value: null, unit: '', progress: null, note: `${noted.row}.` }
}

/**
 * A board tile's model (utils/boardTiles.js#tileModel) while its connection
 * isn't counting: no figure and no chart (a week of zeros would read as
 * fact), the row's words as its note. Without a note, the model as it is.
 */
export function notedTile(model, noted) {
  if (!noted) return model
  return { ...model, value: '', unit: '', caption: '', chart: null, compact: null, action: null, summary: noted.row, note: noted.row, deskNote: undefined }
}
