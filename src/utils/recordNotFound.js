// A host's "there is no such record", as opposed to a read that failed.
//
// Only the host's own words count, never the status alone: a 404 is also what
// a server in front of the host says while the host is away, and every 'self'
// record is written by merging over what was read, so a failed read taken for
// "none" would have the next save wipe the fields it didn't touch.
//
// The words: the reference PDS answers a 400 RecordNotFound, "Could not
// locate record: at://…" (older builds name it InvalidRequest), others a 404
// that says "Record not found". Through the backend the name is `code`, from
// an XRPC client `error`.
//
// A 404 in any other words is settled by one more question to the same host,
// what it lists in that collection (isRecordMissing).
import { rowsOf } from './eachCursor.js'

const WORDS = /could not locate record|record not found/i

export function isRecordNotFound(e) {
  return e?.code === 'RecordNotFound' || e?.error === 'RecordNotFound' || WORDS.test(String(e?.message || ''))
}

/**
 * Whether the record `rkey` isn't there, after the read of it threw `e`.
 * `list()` answers a page of its collection from the same host,
 * `{ records, cursor? }`, and is asked only after a 404 that doesn't say: the
 * whole collection without the record in it says so. False is a read that
 * failed, the list's included.
 */
export async function isRecordMissing(e, rkey, list) {
  if (isRecordNotFound(e)) return true
  if (e?.status !== 404) return false
  try {
    const page = await list()
    return !page?.cursor && !rowsOf({ data: page }, 'records').some((r) => String(r?.uri).split('/').pop() === rkey)
  } catch {
    return false
  }
}
