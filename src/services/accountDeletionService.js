// Delete account, the half that acts (docs/design/account-deletion.md §4 to
// §9.1) over the pure utils/accountDeletion.js and the flag in
// state/deletionStore.js:
//
//   makeDeletion({ did, client })  the runner of one account's deletion:
//       records, spaces, the one call to our server, this device, in that
//       order, over and over until nothing is left. It only ever begins when
//       start() is called, which only Confirm and "Go on deleting" do.
//   eraseAccountOnDevice(did)      everything this device keeps of an
//       account, read back; the token last, so whatever stops it is tried
//       again at the next launch.
//   heardDeleted(did)              /oauth/session said the data is gone.
//   finishClearing()               at every launch, before the app is drawn.
//
// What holds throughout: nothing outside this device changes before the
// server's call but the person's own records going; every step may be done
// twice; every request is for the flag's account, and stops when the flag is
// gone or the page is in another one.
import { SPACE_COLLECTIONS } from '../constants/spaces.js'
import * as outbox from '../state/outbox.js'
import { emptyRows } from '../state/deviceCopy.js'
import { closeForDeletion, forgetAccountOnDevice, getTrackerState, resetTrackers, trackersAreOf } from '../state/trackerStore.js'
import { forgetSpacesCacheOf, getSpaceState, initSpaces, refreshSpaces, resetSpaces, spacesAreOf, spacesKnownOf } from '../state/spaceStore.js'
import { resetLibraries } from '../state/libraryStore.js'
import { resetPrivatePhotos } from './privatePhotos.js'
import { resetGroups } from '../state/groupStore.js'
import { forgetPeople } from './feedService.js'
import { settleDeviceSignOut } from '../state/checkinDevice.js'
import {
  clearingDids,
  closeAccount,
  pageDeletes,
  pageLeaves,
  readFlag,
  removeFlag,
  sayAfterReload,
  startFlag,
  subscribeDeletion,
  updateFlag,
  writeNote,
} from '../state/deletionStore.js'
import {
  BATCH,
  BUSY_ROUNDS,
  DEVICE_KEYS,
  OUR_COLLECTIONS,
  OUR_PREFIX,
  PAGE,
  accountCounts,
  accountKeys,
  afterFailure,
  afterServerFailure,
  deleteWrites,
  erasedWords,
  inDeletionOrder,
  isHostsNo,
  noteFrom,
  saysGone,
  spaceRule,
  spacesNamedBy,
  spacesPlan,
  stoppedWords,
  waitForLimit,
} from '../utils/accountDeletion.js'
import { eachCursor, rowsOf } from '../utils/eachCursor.js'
import { forgetPictures } from '../utils/keptPictures.js'
import { forgetLastClock } from '../utils/clock.js'
import { parseSpaceUri, rkeyOfUri } from '../utils/spaceUri.js'
import { resolveSignInHost } from './identityService.js'
import * as spaceSvc from './spaceService.js'

/* ==========================================================================
   This device (§8)
   ========================================================================== */

const DEVICE_MS = 10 * 1000
const within = (p, ms, what = 'No answer') => {
  let timer
  const late = new Promise((_, reject) => {
    timer = setTimeout(() => reject(Object.assign(new Error(what), { code: 'TIMEOUT' })), ms)
  })
  return Promise.race([p, late]).finally(() => clearTimeout(timer))
}

const DRAFTS = DEVICE_KEYS.filter((k) => k.store === 'session' && k.per === 'prefix').map((k) => k.key)
// This tab's drafts of the account: those that name it (ReportSheet's `by`),
// and with `inUse` those that name nobody.
function draftKeys(did, inUse) {
  const out = []
  const by = (key) => {
    try {
      return JSON.parse(sessionStorage.getItem(key))?.by || null
    } catch {
      return null
    }
  }
  try {
    for (let i = 0; i < sessionStorage.length; i++) {
      const k = sessionStorage.key(i)
      if (k && DRAFTS.some((p) => k.startsWith(p)) && (by(k) ? by(k) === did : inUse)) out.push(k)
    }
  } catch {}
  return out
}

// Every key of the account but its token and the flag. One that won't go
// doesn't stop the others.
function sweepKeys(did, inUse) {
  for (const key of accountKeys(did)) {
    try {
      localStorage.removeItem(key)
    } catch {}
  }
  forgetLastClock(did)
  for (const key of draftKeys(did, inUse)) {
    try {
      sessionStorage.removeItem(key)
    } catch {}
  }
}
function keysAreGone(did, inUse) {
  try {
    return accountKeys(did).every((key) => localStorage.getItem(key) == null) && forgetLastClock(did) && !draftKeys(did, inUse).length
  } catch {
    return false
  }
}
async function emptyQueue(did) {
  try {
    await within(outbox.deleteAll(did), DEVICE_MS)
    return (await within(outbox.countStored(did), DEVICE_MS)) === 0
  } catch {
    return false
  }
}
// What this device keeps of it in its two databases, and the pictures, which
// every account here shares: they can only go together.
const emptyDatabases = async (did) => (await Promise.all([emptyQueue(did), emptyRows(did), forgetPictures()])).every(Boolean)

/**
 * Everything this device keeps of an account (§8.1), then read back. The
 * session token, the cached profile and the list's entry go only once the
 * rest has: until then the app is out of the account all the same, and the
 * next launch tries again. Never touches another account's but the pictures,
 * which that one fetches again.
 *
 * Resolves `{ ok, unsent, inUse, next }`: `unsent` how many changes went
 * with it that were never sent, `next` the account signed in here that the
 * app carries on as.
 */
export async function eraseAccountOnDevice(did, { client }) {
  const inUse = client.userDid === did || trackersAreOf(did)
  closeAccount(did)
  const next = client.leaveAccount(did)
  if (trackersAreOf(did)) await closeForDeletion().catch(() => {})
  const unsent = await within(outbox.countStored(did), DEVICE_MS).catch(() => 0)
  let ok = await emptyDatabases(did)
  const quietly = (fn) => {
    try {
      fn()
    } catch {
      ok = false
    }
  }
  quietly(() => {
    if (trackersAreOf(did)) resetTrackers({ forgetSnapshot: true, keepDeviceSubscription: !!next })
    else forgetAccountOnDevice(did, { keepDeviceSubscription: !!next || !inUse })
  })
  quietly(() => (spacesAreOf(did) ? resetSpaces({ forgetCache: true }) : forgetSpacesCacheOf(did)))
  if (inUse) quietly(resetLibraries)
  if (inUse) quietly(resetPrivatePhotos)
  if (inUse) quietly(resetGroups) // its cache is one of the keys below
  if (inUse) quietly(forgetPeople)
  sweepKeys(did, inUse)
  ok = keysAreGone(did, inUse) && ok
  if (ok) ok = client.eraseAccount(did)
  await settleDeviceSignOut()
  // What was still on its way when it all went.
  sweepKeys(did, inUse)
  await emptyDatabases(did)
  return { ok, unsent, inUse, next }
}

// A flag's `device` part: this device, then the done page's note, and the
// flag last. False when something wouldn't go; the next launch tries again.
async function clearDevice(did, note, client) {
  const { ok } = await eraseAccountOnDevice(did, { client })
  return ok && writeNote(note) && removeFlag(did)
}

/** At every launch, before the gate is asked: what a closed page left of §8 to do. */
export async function finishClearing(client) {
  let ok = true
  for (const did of clearingDids()) ok = (await clearDevice(did, readFlag(did).device, client).catch(() => false)) && ok
  return ok
}

/**
 * `/oauth/session` says this account's data was deleted (§4.6). With a flag
 * whose call to the server was made, that call had worked and its answer was
 * lost: this device goes, and the done page says so. Otherwise another device
 * did it: this one is cleared, and told in a toast's words.
 *
 * Resolves `{ done, words, inUse }`: `done` when the done page is to be
 * shown, `words` the toast ('' when nothing may be claimed).
 */
export async function heardDeleted(did, client) {
  // The runner hears it too, and finishes what it is at.
  if (running?.did === did && running.isRunning()) return { done: false, words: '', inUse: true, running: true }
  const flag = readFlag(did)
  const handle = flag?.handle || client.accounts().find((a) => a.did === did)?.handle || null
  if (flag?.plan || flag?.device) {
    const note = flag.device || noteFrom({ flag, plan: flag.plan })
    updateFlag(did, { device: note })
    const inUse = client.userDid === did
    await clearDevice(did, note, client).catch(() => false)
    return { done: true, words: '', inUse }
  }
  const { ok, unsent, inUse } = await eraseAccountOnDevice(did, { client })
  if (ok && flag) removeFlag(did)
  return { done: false, words: ok ? erasedWords(handle, unsent) : '', inUse }
}

/* ==========================================================================
   Beginning
   ========================================================================== */

/**
 * "Delete it all": asks our server afresh whether it can do its part, then
 * writes the flag, and holds this device still. Nothing has begun unless it
 * resolves 'begun'; 'server' (it isn't answering, or can't) and 'storage'
 * (nowhere to keep the flag) say why not. `still()` says whether the page
 * that asks is still there when the answer comes: without a yes it is
 * 'left', and nothing begins.
 */
export async function beginDeletion({ did, client, billing = null, spaces = [], still }) {
  const answer = await client.askSession()
  if (!still?.()) return 'left'
  if (client.userDid !== did || answer?.capabilities?.accountDeletion !== true) return 'server'
  const state = getTrackerState()
  const known = [...spacesKnownOf(did).map((s) => s.uri), ...spacesNamedBy(state), ...spaces]
  pageDeletes(did)
  if (!startFlag(did, { handle: client.session?.handle || null, total: accountCounts(state).total, spaces: known, billing })) {
    removeFlag(did)
    pageDeletes(null)
    return 'storage'
  }
  deletionOf(did, client).start({ closing: closeForDeletion() })
  return 'begun'
}

/* ==========================================================================
   The runner (§5, §6, §9.1)
   ========================================================================== */

// How long one call to the host may take: the proxy's own function ends at 30 s.
const CALL_MS = 40 * 1000
// A page this far into being refused, whole, isn't gone through one by one.
const ENOUGH_REFUSED = 20
// A collection that has been seen to its end and still gets new records this
// often is left to the next round, which counts them (§5.4).
const LATE_WRITES = 3

class Halt extends Error {
  constructor(problem) {
    super(problem.kind)
    this.problem = problem
  }
}
class Stopped extends Error {}
class Deleted extends Error {}

const SESSION_CODES = ['FRONTEND_SESSION_INVALID', 'OAUTH_SESSION_MISSING']
const sessionDoubt = (e) => SESSION_CODES.includes(e?.code) || e?.status === 401
const ELSEWHERE = Symbol('elsewhere')

// The runner of the account this page is deleting. One at a time.
let running = null
/** The page is leaving `did` for another account or a sign-in: its runner stops, its flag stays. */
export const pauseDeletion = () => running?.pause()
/** The runner for `did`: the same one for as long as the page is. */
export function deletionOf(did, client) {
  if (running?.did !== did) running = makeDeletion({ did, client })
  return running
}

export function makeDeletion({ did, client, deps = {} }) {
  const {
    now = () => performance.now(),
    clock = () => Date.now(),
    sleep = (ms) => new Promise((r) => setTimeout(r, ms)),
    online = () => typeof navigator === 'undefined' || navigator.onLine !== false,
    locks = typeof navigator === 'undefined' ? null : navigator.locks,
    leave = () => {
      pageLeaves()
      window.location.replace('/')
    },
    hostOf = (d) => resolveSignInHost(d),
    callMs = CALL_MS,
  } = deps

  const flag = () => readFlag(did)
  let state = { step: 'question', deleted: flag()?.deleted || 0, total: flag()?.total ?? null, wait: null, problem: null, host: null, stopping: false }
  const listeners = new Set()
  const set = (patch) => {
    state = { ...state, ...patch }
    listeners.forEach((l) => l())
  }

  let halt = null // 'stop': the person's own; 'pause': the page is leaving for another account
  let active = null // the run under way
  let wake = null
  // What the person has chosen to leave behind, in this page's memory only.
  let left = { records: null, count: 0, spaces: null }
  let withoutSpaces = false
  let failed = { kind: null, tries: 0 }

  /* ---- before every request, and after every wait ---- */
  function check() {
    if (halt || !flag() || client.userDid !== did) throw new Stopped()
  }
  const nudge = () => wake?.()
  const off = subscribeDeletion(() => {
    if (active && !flag()) nudge()
  })
  // Waits on a clock no one can set, and wakes for a Stop or the network.
  async function pause(ms) {
    const end = now() + ms
    while (now() < end) {
      check()
      await Promise.race([sleep(Math.min(end - now(), 5000)), new Promise((r) => (wake = r))])
      wake = null
    }
    check()
  }
  async function waitSeconds(seconds) {
    if (!(seconds > 0)) return
    set({ wait: { until: clock() + seconds * 1000 } })
    await pause(seconds * 1000)
    set({ wait: null })
  }
  async function waitOnline() {
    set({ wait: 'offline' })
    while (!online()) {
      check()
      await Promise.race([sleep(2000), new Promise((r) => (wake = r))])
      wake = null
    }
    check()
    set({ wait: null })
  }

  /* ---- one call, and what follows its failure ---- */
  const fresh = () => ({ tries: 0, limits: 0, asked: false })
  // A refusal for the session: `/oauth/session` is asked, once a call, before
  // anyone is asked to sign in. True when the session stands.
  async function sessionStands(n) {
    if (n.asked) return false
    n.asked = true
    const s = await client.revalidate()
    if (s.deleted) throw new Deleted()
    check()
    return !s.needsSignIn && !s.unanswered
  }
  // Waits out a failure and says how to go on: 'again', 'singles' or 'skip'.
  // Anything the person must do is thrown.
  async function recover(e, n, { batch = false } = {}) {
    check()
    if (SESSION_CODES.includes(e?.code) && (await sessionStands(n))) return 'again'
    if (e?.status === 429) n.limits += 1
    else n.tries += 1
    const f = afterFailure(e, { tries: n.tries, limits: n.limits, online: online(), batch })
    if (f.next === 'offline') {
      await waitOnline()
      n.tries = 0
      return 'again'
    }
    if (f.next === 'wait') {
      await waitSeconds(f.seconds)
      return 'again'
    }
    if (f.next === 'retry') {
      await pause(f.seconds * 1000)
      return 'again'
    }
    if (f.next === 'stop') throw new Halt({ kind: f.kind, leave: f.leave })
    return f.next
  }
  // A read of the host: its answer, or null for a collection the sign-in doesn't cover.
  async function ask(fn) {
    const n = fresh()
    for (;;) {
      check()
      try {
        return await within(fn(client.agent), callMs)
      } catch (e) {
        if ((await recover(e, n)) === 'skip') return null
      }
    }
  }

  /* ---- records (§5.1) ---- */
  const repo = (agent) => agent.com.atproto.repo
  // An answer without a list of collections is no answer.
  const describe = () =>
    ask(async (agent) => {
      const list = (await repo(agent).describeRepo({ repo: did }))?.data?.collections
      if (!Array.isArray(list)) throw new Error('No list of collections')
      return list
    })
  // Up to a batch of a collection's records, always from the start, past
  // those the host has refused already.
  const firstRecords = (collection, refused) =>
    ask(async (agent) => {
      const all = new Set()
      const next = []
      const seen = new Set()
      let cursor
      do {
        const res = await repo(agent).listRecords({ repo: did, collection, limit: PAGE, cursor })
        for (const r of rowsOf(res, 'records')) {
          const rkey = rkeyOfUri(r?.uri)
          if (!rkey) throw new Error('A record with no address')
          if (!all.has(rkey) && !refused.has(rkey) && next.length < BATCH) next.push(rkey)
          all.add(rkey)
        }
        cursor = res.data.cursor || undefined
        if (cursor && seen.has(String(cursor))) throw new Error('The list goes in a circle')
        seen.add(String(cursor))
      } while (cursor && next.length < BATCH)
      return { all, next, whole: !cursor }
    })
  // Every record of a collection the host lists: nothing of it is being
  // deleted meanwhile, so a cursor may walk it.
  const everyRecord = (collection) =>
    ask(async (agent) => {
      const all = new Set()
      await eachCursor(async (cursor) => {
        const res = await repo(agent).listRecords({ repo: did, collection, limit: PAGE, cursor })
        for (const r of rowsOf(res, 'records')) if (rkeyOfUri(r?.uri)) all.add(rkeyOfUri(r.uri))
        return res.data.cursor
      })
      return all
    })

  function makeRecords() {
    const refusedBy = new Map() // collection → rkeys the host won't delete
    const goneBy = new Map() // collection → rkeys it said it deleted
    const other = new Set() // collections the sign-in doesn't cover
    const closed = new Set() // collections the host refuses to delete anything of
    const setOf = (m, c) => m.get(c) || m.set(c, new Set()).get(c)
    const refusedCount = () => [...refusedBy.values()].reduce((sum, s) => sum + s.size, 0)

    function counted(collection, rkeys) {
      const gone = setOf(goneBy, collection)
      const now_ = rkeys.filter((k) => !gone.has(k))
      now_.forEach((k) => gone.add(k))
      if (!now_.length) return
      const deleted = state.deleted + now_.length
      // A flag that is gone, or won't take the count, is a Stop.
      if (!updateFlag(did, { deleted }) && !flag()) throw new Stopped()
      set({ deleted })
    }

    // A page the host won't delete whole, a record at a time. One it goes on
    // failing for is asked about: a host that still answers has refused it.
    async function singles(collection, rkeys) {
      const refused = setOf(refusedBy, collection)
      let patient = true
      let gone = 0
      for (const [i, rkey] of rkeys.entries()) {
        if (i === ENOUGH_REFUSED && !gone) {
          closed.add(collection)
          return 'closed'
        }
        const n = fresh()
        for (;;) {
          check()
          try {
            await within(repo(client.agent).deleteRecord({ repo: did, collection, rkey }), callMs)
            gone += 1
            counted(collection, [rkey])
          } catch (e) {
            const answered = isHostsNo(e) && ![401, 429].includes(e.status)
            const lost = !isHostsNo(e)
            const own = afterFailure(e, { online: online() })
            if (own.next !== 'stop' && own.next !== 'skip' && (answered || (lost && online() && (!patient || n.tries >= 3)))) {
              if (lost) {
                patient = false
                await firstRecords(collection, refused) // throws when the host has stopped answering
              }
              refused.add(rkey)
              break
            }
            const next = await recover(e, n)
            if (next === 'skip') return next
            if (next === 'singles') refused.add(rkey)
            else continue
          }
          break
        }
      }
      return 'done'
    }

    // Lists and deletes until the host lists no more of a collection but what
    // it refused, or something goes on writing to it. Resolves how many
    // records it found there.
    async function empty(collection) {
      const refused = setOf(refusedBy, collection)
      let n = fresh()
      let found = 0
      let unsure = []
      let stuck = 0
      let ended = null // every record there was, once a list came to its end
      let late = 0
      for (;;) {
        if (closed.has(collection)) {
          const all = await everyRecord(collection)
          all?.forEach((k) => refused.add(k))
          return found
        }
        const page = await firstRecords(collection, refused)
        if (!page) return skip(collection, found)
        // A batch whose answer was lost: those a whole list hasn't are gone.
        if (page.whole) {
          counted(collection, unsure.filter((k) => !page.all.has(k)))
          unsure = []
          if (ended && page.next.some((k) => !ended.has(k)) && (late += 1) > LATE_WRITES) return found
          ended = new Set([...(ended || []), ...page.all])
        }
        if (!page.next.length) return found
        // It said it deleted these, and lists them still.
        if (page.next.every((k) => setOf(goneBy, collection).has(k))) {
          stuck += 1
          if (stuck > 3) {
            page.next.forEach((k) => refused.add(k))
            continue
          }
          await pause(2000 * stuck)
        } else {
          found += page.next.length
          stuck = 0
        }
        check()
        try {
          const { limit } = await within(repo(client.agent).applyWrites({ repo: did, writes: deleteWrites(collection, page.next) }), callMs)
          counted(collection, page.next)
          n = fresh()
          await waitSeconds(waitForLimit(limit))
        } catch (e) {
          if (e instanceof Stopped) throw e
          const next = await recover(e, n, { batch: true })
          if (next === 'skip') return skip(collection, found)
          if (next === 'singles') {
            if ((await singles(collection, page.next)) === 'skip') return skip(collection, found)
            n = fresh()
          } else unsure = [...new Set([...unsure, ...page.next])]
        }
      }
    }
    function skip(collection, found) {
      other.add(collection)
      return found
    }

    return { empty, refusedCount, other, firstRecords: (c) => firstRecords(c, setOf(refusedBy, c)) }
  }

  // Rounds, until the host names nothing of ours but what may be left.
  // `named` are the collections our server still found listed.
  async function deleteRecords(run, named = []) {
    set({ step: 'records' })
    const missing = (client.grants?.missingAppCollections || []).filter((c) => OUR_COLLECTIONS.includes(c))
    if (missing.length) throw new Halt({ kind: 'scope', leave: false })
    let first = true
    for (;;) {
      const here = inDeletionOrder(await describe())
      // The session stands, so no call to our server has gone through.
      if (flag()?.plan) updateFlag(did, { plan: null })
      if (named.length && !here.some((c) => named.includes(c))) {
        // Our server looked at the account's host as it is now, and this
        // sign-in still reaches another: the account has moved.
        let any = false
        for (const c of named) any = any || !!(await run.records.firstRecords(c))?.next.length
        if (!any) throw new Halt({ kind: 'signin', leave: false })
      }
      const todo = inDeletionOrder([...here, ...named]).filter((c) => !run.records.other.has(c))
      named = []
      if (!todo.length) return
      let found = 0
      for (const c of todo) found += await run.records.empty(c)
      if (!found) {
        const refused = run.records.refusedCount()
        if (refused) throw new Halt({ kind: 'refused', count: refused, leave: true })
      }
      // Only the first round may find any.
      if (!first || !found) busier(run)
      if (!found) await pause(2000) // named still, and empty: a host that is catching up
      first = false
    }
  }
  function busier(run) {
    run.busy += 1
    if (run.busy >= BUSY_ROUNDS) throw new Halt({ kind: 'busy', leave: true })
  }

  /* ---- spaces (§6) ---- */
  const knownSpaces = () => [...new Set([...(flag()?.spaces || []), ...spacesKnownOf(did).map((s) => s.uri)])].filter((uri) => spaceRule(parseSpaceUri(uri), did))

  // `once`: after Leave the rest it is tried once, going on whatever it hears.
  async function deleteSpaces(run, { once = false } = {}) {
    set({ step: 'spaces' })
    left.spaces = null // an earlier round's word
    const known = knownSpaces()
    const giveUp = () => {
      left.spaces = known.length ? 'known' : 'perhaps'
    }
    const n = fresh()
    if (!spacesAreOf(did)) await within(initSpaces(client, did), callMs).catch(() => {})
    for (;;) {
      check()
      try {
        const heard = await within(refreshSpaces({ force: true }), callMs)
        const now_ = getSpaceState()
        const plan = spacesPlan({ ...heard, reason: now_.reason, known: known.length > 0 })
        if (plan === 'none') return
        if (plan === 'off') {
          run.spacesOff = true
          return
        }
        if (plan === 'unread') throw Object.assign(new Error('Spaces unread'), { status: now_.errorStatus || 0, unread: true })
        const listed = [now_.personal, ...now_.groups.map((g) => g.uri)].filter(Boolean)
        await emptySpaces([...new Set([...listed, ...known])], new Set(listed))
        const after = await within(refreshSpaces({ force: true }), callMs)
        const then = getSpaceState()
        if (after.listed && !then.personal && !then.groups.some((g) => g.mine)) return
        throw Object.assign(new Error('Spaces still listed'), { status: 0, unread: true })
      } catch (e) {
        if (e instanceof Stopped || e instanceof Deleted) throw e
        // The space store keeps a refusal's status and not its code.
        if (sessionDoubt(e)) {
          if (await sessionStands(n)) continue
          if (!once && client.needsSignIn) throw new Halt({ kind: 'signin', leave: client.signInReason === 'reauth' })
        }
        if (once) return giveUp()
        if ((e?.status === 429 || !online()) && (await recover(e, n)) === 'again') continue
        if (withoutSpaces) return giveUp()
        n.tries += 1
        if (n.tries <= 2) {
          await pause(n.tries === 1 ? 2000 : 8000)
          continue
        }
        throw new Halt({ kind: 'spaces', leave: false })
      }
    }
  }

  // Groups they are in, then groups they made, then the personal space. The
  // rule is asked for each: nothing of another account's is ever deleted.
  async function emptySpaces(uris, listed) {
    const spaces = uris.map((uri) => ({ uri, p: parseSpaceUri(uri) })).map((s) => ({ ...s, rule: spaceRule(s.p, did) }))
    const personal = (s) => s.p.type === `${OUR_PREFIX}personal`
    const order = [...spaces.filter((s) => s.rule === 'records'), ...spaces.filter((s) => s.rule === 'space' && !personal(s)), ...spaces.filter((s) => s.rule === 'space' && personal(s))]
    // A known space the host never listed: refused by its own address, it is gone.
    const goneIf = (s, e) => !listed.has(s.uri) && saysGone(e)
    let refused = null // one that won't go doesn't keep the others
    for (const s of order) {
      try {
        if (s.rule === 'records') await emptyGroup(s)
        else {
          check()
          await within(spaceSvc.deleteSpace(client.agent, s.uri), callMs)
        }
      } catch (e) {
        if (goneIf(s, e)) continue
        if (!(e?.status >= 400) || [401, 408, 429].includes(e.status)) throw e
        refused ||= e
      }
    }
    if (refused) throw refused
  }
  async function emptyGroup(s) {
    for (const collection of inDeletionOrder(SPACE_COLLECTIONS[s.p.type])) {
      for (let pass = 0; ; pass++) {
        check()
        const rows = await within(spaceSvc.listSpaceRecords(client.agent, s.uri, did, collection), callMs)
        if (!rows.length) break
        if (pass > 2) throw new Error('A record in a group that won’t go')
        for (const r of rows) {
          check()
          await within(spaceSvc.deleteSpaceRecord(client.agent, s.uri, did, collection, r.rkey), callMs)
        }
      }
    }
  }

  /* ---- the server (§9.1) ---- */
  // Resolves its answer, or `{ records: [...] }` to go back for more.
  async function askServer(run) {
    check()
    const plan = { host: state.host, spacesOff: run.spacesOff, left: { ...left, other: [...run.records.other].map((c) => c.slice(OUR_PREFIX.length)) } }
    const n = fresh()
    for (;;) {
      set({ step: 'server' })
      // What would be left, before the call: its answer may never come.
      if (!updateFlag(did, { plan })) check()
      check()
      try {
        return { answer: await client.deleteAccount({ did, recordsKept: !!left.records }), plan }
      } catch (e) {
        // An answer that isn't yes changed nothing there. A session that has
        // ended may have ended because an earlier try worked.
        if (e?.status && e.status < 500 && e.status !== 401) updateFlag(did, { plan: null })
        if (e?.code === 'FRONTEND_SESSION_INVALID' && (await sessionStands(n))) continue
        n.tries += 1
        const f = afterServerFailure(e, { tries: n.tries, online: online() })
        if (f.next === 'offline') {
          await waitOnline()
          n.tries = 0
        } else if (f.next === 'retry') {
          await pause(f.seconds * 1000)
        } else if (f.next === 'records') return { records: f.collections }
        else if (f.next === 'reload') throw new Stopped()
        else throw new Halt({ kind: f.kind, leave: f.leave })
      }
    }
  }

  /* ---- this device ---- */
  async function finish(note) {
    set({ step: 'device', problem: null, wait: null })
    updateFlag(did, { device: note })
    if (!(await clearDevice(did, note, client).catch(() => false))) {
      lastNote = note
      throw new Halt({ kind: 'device', leave: false })
    }
    leave()
  }
  let lastNote = null

  /* ---- a run ---- */
  async function run({ closing = null } = {}) {
    const r = { records: makeRecords(), busy: 0, spacesOff: false }
    const lost = () => {
      const f = flag()
      return f?.device || (f?.plan ? noteFrom({ flag: f, plan: f.plan }) : null)
    }
    try {
      set({ step: left.records ? 'spaces' : 'records', problem: null, wait: null, stopping: false })
      if (closing) await closing
      if (!state.host) await findHost()
      if (left.records) await deleteSpaces(r, { once: true })
      let named = []
      let moved = 0
      for (;;) {
        if (!left.records) {
          try {
            await deleteRecords(r, named)
          } catch (e) {
            // The server's look and the sign-in's host disagree. Once may be
            // a record that came and went between the two.
            if (!(e instanceof Halt && e.problem.kind === 'signin' && !e.problem.leave && named.length && !client.needsSignIn) || moved++) throw e
          }
          await deleteSpaces(r)
        }
        const out = await askServer(r)
        if (out.answer) return await finish(noteFrom({ flag: flag(), plan: out.plan, answer: out.answer }))
        named = out.records
        busier(r)
      }
    } catch (e) {
      if (e instanceof Deleted) {
        const note = lost()
        if (note) return await finish(note).catch(halted)
        return eraseUnasked()
      }
      if (e instanceof Stopped) return stopped()
      halted(e)
    }
  }
  function halted(e) {
    const problem = e instanceof Halt ? e.problem : { kind: 'silent', leave: true }
    failed = { kind: problem.kind, tries: failed.kind === problem.kind ? failed.tries + 1 : 1 }
    set({ problem: { ...problem, tries: failed.tries }, wait: null })
  }
  // The data was deleted by another device while this one was at it.
  async function eraseUnasked() {
    set({ step: 'device', problem: null, wait: null })
    const handle = flag()?.handle
    const { ok, unsent } = await eraseAccountOnDevice(did, { client })
    if (ok) {
      removeFlag(did)
      sayAfterReload(erasedWords(handle, unsent))
    }
    leave()
  }
  function stopped() {
    // Whoever paused it is leaving, and may be back: a sign-in given up, or
    // the browser's Back. Then it asks, as after a reload.
    if (halt === 'pause') return set({ step: 'question', problem: null, wait: null, stopping: false })
    // Theirs, another tab's, or a page that is in another account by now.
    if (halt === 'stop' && flag()) {
      removeFlag(did)
      sayAfterReload(stoppedWords(state.deleted))
    }
    leave()
  }

  async function findHost() {
    let host = null
    try {
      host = client.issuer ? new URL(client.issuer).host : null
    } catch {}
    if (host) return set({ host })
    set({ host: await within(Promise.resolve(hostOf(did)), 8000).catch(() => null) })
  }

  // One at a time in this page, and one page at a time (§4.5).
  function begin(opts) {
    if (active) return active
    pageDeletes(did)
    halt = null
    // On its way from the press: the question isn't drawn again while the lock is asked for.
    set({ step: left.records ? 'spaces' : 'records', problem: null, wait: null, deleted: flag()?.deleted || 0, total: flag()?.total ?? null })
    const alone = locks?.request ? locks.request(`tracker-deleting-${did}`, { ifAvailable: true }, (lock) => (lock ? run(opts) : ELSEWHERE)) : run(opts)
    active = Promise.resolve(alone)
      .then((r) => r === ELSEWHERE && waitForOther())
      .finally(() => {
        active = null
      })
    return active
  }
  // Another tab is at it: this one waits for its lock, then asks.
  let waiting = false
  function waitForOther() {
    pageDeletes(null)
    set({ step: 'elsewhere', problem: null, wait: null })
    if (waiting) return
    waiting = true
    locks
      .request(`tracker-deleting-${did}`, () => {})
      .catch(() => {})
      .then(() => {
        waiting = false
        if (state.step === 'elsewhere' && flag()) set({ step: 'question', deleted: flag().deleted, total: flag().total })
      })
  }

  return {
    did,
    getState: () => state,
    isRunning: () => !!active,
    subscribe(l) {
      listeners.add(l)
      return () => listeners.delete(l)
    },
    /** The page is open: is another tab at it, and which host is it? */
    async open() {
      if (flag()?.device && !active) set({ step: 'device', problem: { kind: 'device', tries: 1 } })
      if (!state.host) findHost().catch(() => {})
      if (!locks?.request || active || state.step !== 'question') return
      const free = await locks.request(`tracker-deleting-${did}`, { ifAvailable: true }, (lock) => !!lock).catch(() => true)
      if (!free && !active && state.step === 'question') waitForOther()
    },
    /** Confirm, and "Go on deleting". */
    start: (opts) => begin(opts),
    again() {
      if (state.step === 'device') {
        const note = flag()?.device || lastNote
        if (!note || active) return active
        active = finish(note)
          .catch(halted)
          .finally(() => (active = null))
        return active
      }
      return begin()
    },
    /** "Delete what our server keeps and leave the rest". */
    leaveRest() {
      const p = state.problem
      if (!p?.leave) return
      left = { ...left, records: p.kind === 'silent' || p.kind === 'refused' || p.kind === 'deactivated' || p.kind === 'barred' || p.kind === 'busy' ? p.kind : 'signin', count: p.count || 0 }
      return begin()
    },
    /** "Go on without them", after three tries at the spaces. */
    withoutSpaces() {
      withoutSpaces = true
      return begin()
    },
    /** Stop: once the request that is out has answered, the flag goes. Not while our server is at its part. */
    async stop() {
      if (state.step === 'device' || (state.step === 'server' && active && !state.wait)) return
      halt = 'stop'
      set({ stopping: true })
      nudge()
      if (active) return active
      stopped()
    },
    /** The app is leaving for another account, or a sign-in: nothing more goes out. */
    pause() {
      halt = 'pause'
      nudge()
      return active || Promise.resolve()
    },
    /** The network is back. */
    nudge,
    dispose: off,
  }
}
