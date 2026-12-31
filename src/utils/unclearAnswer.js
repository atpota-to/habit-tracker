// A 4xx that came without a name.
//
// A host names what it refuses (`error` in the answer, `code` through the
// backend). An answer without one is from a server in front of the host, or in
// front of the backend: the page that asks for a sign-in of its own (401), a
// deployment that is switched off (402), a route that is gone (404, 410). It
// says nothing of what was asked.
//
// Left out: a status that is about the request itself, whoever answers, since
// the same request gets the same answer; and 408 and 429, which ask to wait.
const TAKEN_AT_THEIR_WORD = new Set([400, 408, 413, 414, 415, 422, 429, 431])

export const isNameless = (e) => e?.status >= 400 && e.status < 500 && !TAKEN_AT_THEIR_WORD.has(e.status) && !(e.code || e.error)
