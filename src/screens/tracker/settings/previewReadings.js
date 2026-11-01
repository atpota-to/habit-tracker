// A tracker's settings preview (hooks/useTrackerSettingsPreview.js): its
// board tile and its Trackers row's line, read as the list and the board
// read them (screens/trackers/TrackerListRow.jsx, BoardTile.jsx), so the
// preview never says what those wouldn't: a tracker in a group host's group
// its admins opened to anyone reads "open to anyone" (`group`, spaceStore's
// row), and a connection that isn't counting new ones shows its words in
// the figure's place (`noted`, connectionNote.js#notedTile). Pure, so
// scripts/check-trackers.mjs asserts it.
import { rowReading, tileModel } from '../../../utils/boardTiles.js'
import { connectionNoteWords, notedTile } from './connectionNote.js'

/** `{ tile, subtitle }` for the tracker as Save would leave it (`t`) over its entries. */
export function previewReadings(t, entries = [], { now = new Date(), ctx, group = null, noted = null } = {}) {
  return {
    tile: notedTile(tileModel(t, entries, { now, ctx }), noted),
    subtitle: rowReading(t, entries, { now, ctx, group, noted }),
  }
}

// What the connection reads and counts by: a note about the stored one
// says nothing of a draft that counts something else.
const countsBy = (c) => (c ? [c.collection || '', c.metric || '', c.field || '', c.dateField || ''].join('|') : null)

/**
 * The note words for the preview: the stored connection's note (`note`,
 * trackerStore#useConnectionNote) while the draft (`draft`, the connection
 * as Save would leave it) still reads and counts what `stored` does; none
 * once the draft disconnects or counts something else.
 */
export function previewNoted(note, stored, draft) {
  const key = countsBy(draft)
  if (!key || key !== countsBy(stored)) return null
  return connectionNoteWords(note, draft)
}
