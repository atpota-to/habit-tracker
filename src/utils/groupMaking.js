// Making a private group, press by press: what New group and Start something
// together share. The writes are spacesCreate.js#runGroupSteps', run by the
// store; this keeps what they made, so the next press goes on with that group
// and never makes a second one.
//
//   const maker = groupMaker({ owner, draft, groups, steps, relist })
//   owner()    your DID
//   draft()    { name, members: [{ did }] } as it is now: the fields stay open
//              while it runs, so whoever is picked by then counts too
//   groups()   the groups known now ([{ uri, mine }])
//   steps      spaceStore#createGroupSteps
//   relist     spaceStore#refreshSpaces → { listed }
//
//   maker.press()       make it, finish it, or look again: the group's uri once
//                       everyone is in it and it has its name, else null
//   maker.create(), maker.finish(), maker.checkAgain()   one of them
//   maker.read(), maker.subscribe(fn)   its state, for useSyncExternalStore
//
// A create whose answer was lost may have made one: the spaces are listed
// again before it says nothing was made (`outcome: 'none'`), and where that
// failed too (`'unsure'`) looking again comes before another create. No store
// and no network of its own (scripts/check-spaces.mjs).
import { groupMembersToAdd } from './spacesCreate.js'
import { afterFailedCreate, cleanGroupDraft } from './spacesView.js'

const IDLE = {
  busy: false,
  // What a failed create found: 'none' (nothing made) or 'unsure'.
  outcome: null,
  // Made, but not finished: { uri, failed, pending: [did], named }.
  half: null,
  // Who is in it by now, you among them.
  inside: [],
  // How many people were picked when it stopped, those in it with them.
  picked: 0,
  retried: false,
  checkedAgain: false,
  // It is all made: nothing to go on with.
  done: false,
}

/** The group that is made but not finished, which the next press goes on with, or null. */
export const unfinished = (made) => (made?.half && !made.done ? made.half : null)

export function groupMaker({ owner, draft, groups, steps, relist }) {
  let state = IDLE
  let before = []
  let sent = null
  const listeners = new Set()
  const set = (patch) => {
    state = { ...state, ...patch }
    listeners.forEach((l) => l())
  }

  const plan = () => cleanGroupDraft(draft(), owner())
  /** Whom it still has to add, in order: you first. */
  const waiting = (inside = state.inside) => groupMembersToAdd(owner(), plan().members).filter((d) => !inside.includes(d))

  // Made, and where that stopped. Someone picked since is still to add,
  // whichever step it stopped at.
  const stop = (uri, r) => {
    const added = groupMembersToAdd(owner(), sent?.members).filter((d) => !r.pending.includes(d))
    const inside = [...new Set([...state.inside, ...added])]
    const pending = waiting(inside)
    const people = new Set([...inside, ...pending])
    people.delete(owner())
    set({ busy: false, outcome: null, inside, picked: people.size, half: { uri, failed: pending.length ? 'members' : r.failed, pending, named: !!r.named } })
    return null
  }
  const ready = (uri) => {
    set({ busy: false, done: true, inside: [...new Set([...state.inside, ...groupMembersToAdd(owner(), sent?.members)])] })
    return uri
  }
  // The spaces listed again: was it made? Whether anyone was added isn't
  // known then, so everyone is, you too.
  const tell = async () => {
    const listing = await relist().catch(() => null)
    const found = afterFailedCreate(before, groups(), { listed: !!listing?.listed })
    if (found.state === 'made') stop(found.uri, { failed: 'members', pending: groupMembersToAdd(owner(), sent?.members), named: false })
    else set({ busy: false, outcome: found.state })
    return found.state
  }
  const run = async (resume) => {
    sent = plan()
    // Another one, where the page stays after the last: nothing of it is this one's.
    set({ ...(resume ? state : IDLE), busy: true })
    const r = await steps(sent, resume)
    // Someone else is signed in now, or spaces went away: nothing to say.
    if (r.stale || r.unsupported) return set({ busy: false })
    if (!r.failed) return ready(r.uri)
    if (r.uri) return stop(r.uri, r)
    await tell()
    return null
  }

  const create = async () => {
    if (state.busy) return null
    before = (groups() || []).map((g) => g.uri)
    return (await run(null)) || null
  }
  const finish = async () => {
    if (state.busy || !unfinished(state)) return null
    const { uri, named } = state.half
    const made = (await run({ uri, named, pending: waiting() })) || null
    if (!made) set({ retried: true })
    return made
  }
  const checkAgain = async () => {
    if (state.busy) return null
    set({ busy: true })
    set({ checkedAgain: (await tell()) === 'unsure' })
    return null
  }

  return {
    create,
    finish,
    checkAgain,
    press: () => (state.outcome === 'unsure' ? checkAgain() : unfinished(state) ? finish() : create()),
    /** The draft changed: what the last create found no longer goes for it. */
    edited: () => state.outcome === 'none' && set({ outcome: null }),
    /** The people picked and not in it: whoever was picked while it was made. */
    late: () => {
      const left = waiting()
      return (draft().members || []).filter((p) => left.includes(p.did))
    },
    read: () => state,
    subscribe: (l) => {
      listeners.add(l)
      return () => listeners.delete(l)
    },
  }
}
