// A read the page began before the app's code was here (app/earlyReads.js,
// the script index.html carries), for whoever asks for the same address
// first; for anyone after them, and for any other address, a fetch.
//
// Only a whole answer is handed over. One that was refused, never came or
// broke off is as if it had not been asked, so whoever asks hears what the
// network says to them and a Try again is never given the same failure. One
// still on its way, its last byte included, is waited for, until it has been
// out for SLOW_MS: then the question is put again beside it, and whichever
// answers first is the answer.
export const SLOW_MS = 3000
/** An answer this old is asked for again. */
export const LIFE_MS = 60_000

export function earlyFetch(url) {
  const begun = globalThis.__early
  const early = begun?.got[url]
  if (!early) return fetch(url)
  delete begun.got[url]
  // The page is reading now: the script leaves the rest to it.
  begun.taken = true
  const age = Date.now() - early.at
  if (age < 0 || age > LIFE_MS) return fetch(url)
  return new Promise((answer, fail) => {
    let asked = false
    const ask = () => {
      clearTimeout(timer)
      if (asked) return
      asked = true
      fetch(url).then(answer, fail)
    }
    const timer = setTimeout(ask, Math.max(0, SLOW_MS - age))
    early.answer.then((body) => {
      clearTimeout(timer)
      answer(new Response(body))
    }, ask)
  })
}
