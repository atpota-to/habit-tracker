// Who blocked whom, as the index last said, kept in memory for two minutes, so
// a screen that leaves blocked accounts out of five reads asks for them once.
// services/feedService.js has the one this page uses, and every read that
// leaves someone out goes through it.
//
//   const blocks = blockMemory((half, viewer) => Promise<Set of DIDs>)
//
//   blocks.now(half, viewer)    the Set, or null when it has to be asked
//   blocks.read(half, viewer)   a promise of it, asking only when `now` has
//                               none; one question however many ask at once;
//                               `{ again: true }` always asks (a Try again)
//   blocks.last(half, viewer)   the last answer whatever its age, for a page
//                               that is already open by it, and for a count,
//                               which names nobody
//   blocks.unblocked(did)       you took a block back
//   blocks.forget()             a sign-out
//
// The two halves are kept apart: 'incoming' is who blocked the viewer, which
// only the index can say, and 'outgoing' is who the viewer blocked, asked for
// only while the store can't say (hooks/useOwnRecords.js#ownBlockRead).
//
// - A read that fails is never kept and never answers: `read` rejects, so
//   nobody can take it for "no one".
// - Two minutes is how long someone who has just blocked you may still be
//   shown to you here. It counts from when the question was asked.
// - The index keeps the row of a block you took back until the delete reaches
//   it. So who you unblock is left out of 'outgoing' for as long as the page
//   lives, in an answer held and in any that comes later. Blocking them again
//   is the store's to say: its own list is always counted beside this one.
import { onTheWay } from './briefMemory.js'

export const BLOCKS_MS = 2 * 60_000

const same = (a, b) => a.size === b.size && [...a].every((d) => b.has(d))

export function blockMemory(ask, { life = BLOCKS_MS, now = Date.now } = {}) {
  let held = new Map() // `half viewer` → { dids, at }, `at` when it was asked for
  let out = onTheWay({ now })
  const takenBack = new Set()
  const keyOf = (half, viewer) => `${half} ${viewer}`
  const without = (half, dids) => (half === 'outgoing' && [...takenBack].some((d) => dids.has(d)) ? new Set([...dids].filter((d) => !takenBack.has(d))) : dids)

  const last = (half, viewer) => held.get(keyOf(half, viewer))?.dids || null
  const fresh = (half, viewer) => {
    const e = held.get(keyOf(half, viewer))
    const age = e && now() - e.at
    // A clock set back makes no answer younger.
    return e && age >= 0 && age < life ? e.dids : null
  }

  function read(half, viewer, { again = false } = {}) {
    const key = keyOf(half, viewer)
    if (!again) {
      const have = fresh(half, viewer)
      if (have) return Promise.resolve(have)
      const asked = out.get(key)
      if (asked) return asked
    }
    const at = now()
    const into = held
    const answer = Promise.resolve(ask(half, viewer)).then((all) => {
      let dids = without(half, all)
      const e = into.get(key)
      if (e && same(e.dids, dids)) dids = e.dids // nothing new: nothing worked out from it is either
      // One asked earlier that comes later says nothing new, and one from
      // before a sign-out is nobody's.
      if (held === into && !(e?.at > at)) into.set(key, { dids, at })
      return dids
    })
    out.set(key, answer)
    return answer
  }

  return {
    now: fresh,
    last,
    read,
    unblocked(did) {
      takenBack.add(did)
      for (const [key, e] of held) if (key.startsWith('outgoing ') && e.dids.has(did)) held.set(key, { ...e, dids: without('outgoing', e.dids) })
    },
    forget() {
      held = new Map()
      out = onTheWay({ now })
      takenBack.clear()
    },
  }
}
