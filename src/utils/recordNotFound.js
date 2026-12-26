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
const WORDS = /could not locate record|record not found/i

export function isRecordNotFound(e) {
  return e?.code === 'RecordNotFound' || e?.error === 'RecordNotFound' || WORDS.test(String(e?.message || ''))
}
