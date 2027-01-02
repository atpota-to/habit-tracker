// What this device last counted from each collection a tracker is connected to,
// so that a launch or a return doesn't read the whole of it again to find
// nothing new (trackerStore.js#syncSource).
//
// Counting a source gives an answer that is made of four things and nothing
// else: the records of the collection, what the tracker counts and from when,
// the days it holds, and the day a time falls on here. Where all four are as
// they were when it was last counted, and there was nothing left to write
// then, there is nothing to write now. So a note of them is kept for each
// collection:
//
//   mark     the collection, told from the repo's tree
//            (services/connectionService.js#sourceMark): another one whenever
//            a record of it is added, edited or taken out, and the same while
//            anything else in the repo changes
//   read     which records were counted (readMark)
//   sure     that `mark` is the mark of those very records. They are read over
//            some seconds, and the repo may be written to meanwhile, so it is
//            true when the repo stood still from before the read to after it,
//            or when the read before this one gave the same records under the
//            same mark
//   at       when they were read. A day later they are read again, whatever
//            the mark says: nothing a host gets wrong can last
//   days     by tracker, the other three things (trackerMark)
//
// Only for a collection that took more than a page or two to read: for a
// shorter one, asking would cost as much as reading. It holds no record and
// no text of one. Under a key of its own, in the lists a sign-out and Delete
// account go by (utils/accountDeletion.js#DEVICE_KEYS). Two tabs may write
// over each other's: each note says only what is true wherever it is read.
import { localDateOf } from '../utils/connection.js'
import { deterministicRkey } from '../utils/tid.js'
import { todayLocalDate } from '../services/trackerService.js'

// Raise it with any change to what the same records count as: the reading of
// them (utils/connection.js, services/connectionService.js#listForeignRecords) or
// what the store then writes (trackerStore.js#toWrite). Every source is then
// counted again. `check-connection` holds a mark of that code.
export const COUNTED_AS = 2

const PAGES_WORTH_ASKING = 3
const READ_AGAIN_MS = 24 * 60 * 60 * 1000

const keyOf = (did) => `tracker-counted-${did}`
function notesOf(did) {
  try {
    const kept = JSON.parse(localStorage.getItem(keyOf(did)))
    return kept && typeof kept === 'object' && !Array.isArray(kept) ? kept : {}
  } catch {
    return {}
  }
}
function keepNotes(did, notes) {
  try {
    if (Object.keys(notes).length) localStorage.setItem(keyOf(did), JSON.stringify(notes))
    else localStorage.removeItem(keyOf(did))
  } catch {} // no room: read again next time
}

export const noteOf = (did, collection) => notesOf(did)[collection] || null
export function keepNote(did, collection, note) {
  const { [collection]: _old, ...rest } = notesOf(did)
  keepNotes(did, note ? { ...rest, [collection]: note } : rest)
}
/** Only the collections something is connected to are noted. */
export function keepOnlyNotes(did, collections) {
  const notes = notesOf(did)
  const gone = Object.keys(notes).filter((c) => !collections.includes(c))
  if (gone.length) keepNotes(did, Object.fromEntries(Object.entries(notes).filter(([c]) => !gone.includes(c))))
}
export function forgetNotes(did) {
  try {
    localStorage.removeItem(keyOf(did))
  } catch {}
}

/** Where the days a time falls on are counted from. */
export const zoneHere = () => `${Intl.DateTimeFormat().resolvedOptions().timeZone} ${new Date().getTimezoneOffset()}`

/**
 * What counting a source for `tracker` is made of besides its records: the
 * whole connection, the precision, where its days are counted from, and the
 * days it holds now. Put into words before anything is waited for. Null for
 * one that counts nothing, disconnected as its source was read.
 */
export function trackerMark(tracker, entries) {
  const { connection, scale } = tracker.value
  if (!connection) return null
  return deterministicRkey(
    JSON.stringify([
      COUNTED_AS,
      connection,
      scale || 0,
      localDateOf(connection.connectedAt) || todayLocalDate(),
      zoneHere(),
      (entries || []).map(({ value }) => [value?.date, value?.value, !!value?.auto]),
    ]),
  )
}

/** May this note still be gone by, the collection being `at` ({ rev, mark }, or null) now? */
export function noteStands(note, at, now = Date.now()) {
  const age = now - note?.at
  return !!note?.sure && !!at && note.mark === at.mark && age >= 0 && age < READ_AGAIN_MS
}

/** Is a collection read in this many pages worth a note? */
export const isLong = (pages) => pages >= PAGES_WORTH_ASKING

/**
 * The note of a read: `before` and `after` are where the collection stood on
 * either side of it, `read` is its readMark, `last` the note it replaces. Null
 * where the host doesn't say.
 */
export function newNote({ before, after, read, last, days, now = Date.now() }) {
  if (!after) return null
  const sure = before?.rev === after.rev || (last?.mark === after.mark && last.read === read)
  return { mark: after.mark, read, sure, at: now, days }
}
