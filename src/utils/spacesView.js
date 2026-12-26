// Private spaces and groups (pure): the words and decisions behind Settings →
// Private spaces, New group, a group page's standings and someone else's
// tracker in a space (plan P6.10; docs/SPACES.md; data-map §2.20, §6.11,
// §6.12).
//
//   - which gate failed, in plain words (spaceGate): this app's server has
//     not turned spaces on ('backend'), the server that hosts the account
//     doesn't offer them ('pds'), or the check didn't get an answer (null);
//     and what a re-check says, only what changed (recheckWords);
//   - the Settings row's short value (spacesRowValue): "Not available",
//     "Just you", "2 groups";
//   - your personal space and your groups as rows (personalWords,
//     groupRowWords), and the forms whose private columns your space keeps
//     (formsWithPrivateColumns, D-26, P8.3);
//   - a new group's draft: what stops Create and what the foot says
//     (newGroupProblem, newGroupWhy), what it writes (cleanGroupDraft), and
//     after a failed create, whether it was made (afterFailedCreate) and
//     what is left to do in words (halfMadeWords, stoppedGroup);
//   - what deleting a group takes with it (deleteGroupWords);
//   - a group challenge's standings as Standings rows (groupBoardRows) and
//     the line under them (boardLine: the combined total without a target,
//     decision D-9, then what the figures are);
//   - why someone else's tracker in a space can't be shown (remoteSpaceWhy,
//     spaceReadReason).
//
// The not-encrypted sentence is never worded here: every surface renders
// `constants/spaces.js#SPACE_COPY.notEncrypted` verbatim (decision D-8 is
// open, so the owner's choice stays a one-line change). Copy follows spec §7:
// sentence case, no em dashes, the three visibility words, ranks not names.

import { boardNote, fmtFor, ordinal, rankOrder, togetherWords } from './groups.js'
import { clampText } from './trackerDraft.js'
import { hasPrivateRoutes, privateFieldKeys } from './fieldPrivacy.js'
import { namesWords } from './format.js'

// Names in a list (format.js#namesWords), still read from here.
export { namesWords }

const plural = (n, one, many = `${one}s`) => `${n} ${n === 1 ? one : many}`

/* ==========================================================================
   The two gates (docs/SPACES.md "Turning it on")
   ========================================================================== */

/**
 * Where this account stands with spaces, from spaceStore's state:
 *
 *   { state: 'checking' }                       nothing known yet
 *   { state: 'ready' }                          both gates pass
 *   { state: 'off', reason, title, line, after? }   a gate failed, or the
 *                                               check had no answer
 *
 * `reason` is spaceStore's: 'backend' (this app's server hasn't asked for
 * the space: grant), 'pds' (the account's host doesn't serve spaces) or null
 * (no answer: offline, a server error, a session that lapsed or a grant the
 * host refused). `after` is the one thing to do beyond waiting: sign out and
 * back in, once the app's server turns them on, or when the check was
 * refused (a 401 or 403, or a scope error, in `sp.errorStatus` / `sp.error`).
 */
export function spaceGate(sp = {}, { online = true } = {}) {
  if (sp.supported) return { state: 'ready' }
  if (sp.status === 'idle' || sp.status === 'checking') return { state: 'checking' }
  if (sp.reason === 'backend') {
    return {
      state: 'off',
      reason: 'backend',
      title: 'Not switched on for this app yet',
      line: 'This app’s server hasn’t turned private spaces on, so everything you track stays on the public network for now.',
      after: 'Once it does, sign out and back in to use them.',
    }
  }
  if (sp.reason === 'pds') {
    return {
      state: 'off',
      reason: 'pds',
      title: 'Your account’s server doesn’t offer them yet',
      line: 'A private space is kept by the server that hosts your account, and most don’t offer one yet. Everything still works on the public network, and this turns on by itself once yours does.',
    }
  }
  const refused = sp.errorStatus === 401 || sp.errorStatus === 403 || /scope/i.test(String(sp.error || ''))
  return {
    state: 'off',
    reason: null,
    title: 'Couldn’t check just now',
    line: online ? 'The check didn’t get an answer. Check again in a moment.' : 'You’re offline. Checking needs a connection.',
    ...(online && refused ? { after: 'If it keeps happening, sign out and back in.' } : {}),
  }
}

/**
 * What a finished "Check again" says: only what changed, never what the page
 * already shows. `before` is the gate when the check started (spaceGate's
 * result), `sp` the state after it, `answered` whether the probe got an
 * answer (refreshSpaces' result). `{ text, quiet }`: `quiet` words are for a
 * screen reader only, because the page itself has changed to show them.
 *
 *   no answer               "Couldn’t check just now. Try again in a moment."
 *                           ("Still no answer. …" where the page says so already)
 *   the same as before      "Checked. Nothing has changed."
 *   changed                 quiet: "Checked. Private spaces work here now." /
 *                           "Checked. <the new gate's title>."
 */
export function recheckWords(before = {}, sp = {}, { online = true, answered = true } = {}) {
  const g = spaceGate(sp, { online })
  if (g.state === 'checking') return { text: '', quiet: false }
  if (!answered) {
    const said = g.state === 'off' && g.reason == null ? 'Still no answer.' : 'Couldn’t check just now.'
    return { text: `${said} Try again in a moment.`, quiet: false }
  }
  const same = before?.state === g.state && (before?.reason ?? null) === (g.reason ?? null)
  if (same) return { text: 'Checked. Nothing has changed.', quiet: false }
  return { text: g.state === 'ready' ? 'Checked. Private spaces work here now.' : `Checked. ${g.title}.`, quiet: true }
}

/**
 * The Settings row's value: '' while nothing is known (or the check had no
 * answer, which isn't a no), "Not available" (a gate failed), "Just you"
 * (spaces work, no groups), "1 group", "3 groups".
 */
export function spacesRowValue(sp = {}) {
  if (!sp.supported) return sp.status === 'idle' || sp.status === 'checking' || sp.reason == null ? '' : 'Not available'
  const n = (sp.groups || []).length
  return n ? plural(n, 'group') : 'Just you'
}

/* ==========================================================================
   Your personal space and your groups
   ========================================================================== */

/** The trackers kept in one space (archived ones too: they are still in it). */
export function trackersInSpace(trackers, space, spaceOf) {
  if (!space) return []
  return (trackers || []).filter((t) => t?.uri && spaceOf(t) === space)
}

/**
 * The "Just you" section's reading: "Not made yet" (no personal space),
 * "Nothing in it yet", "1 tracker", "4 trackers". A form outside it may keep
 * columns in it (D-26, P8.3: a private column's values live in the personal
 * space), so a space holding only those never reads empty. `columns` counts
 * those columns, which the section lists under their forms
 * (formsWithPrivateColumns): "1 column", "2 trackers and 3 columns".
 * `routes` counts the workouts whose routes it keeps (D-28, P8.6), listed
 * there too, so they never read empty either: "Routes of 1 workout", "1
 * tracker and routes of 1 workout", "2 columns and routes of 1 workout".
 * `forms` (a count of forms) is the older reading, for a caller that lists
 * no forms: "Private columns of 1 form", "2 trackers and private columns of
 * 1 form"; `columns` wins when both are given.
 */
export function personalWords({ exists = false, count = 0, forms = 0, columns = null, routes = 0 } = {}) {
  if (!exists) return 'Not made yet'
  const n = Number(count) > 0 ? Number(count) : 0
  const c = Number(columns) > 0 ? Number(columns) : 0
  const f = columns == null && Number(forms) > 0 ? Number(forms) : 0
  const r = Number(routes) > 0 ? Number(routes) : 0
  if (!n && !c && !f && !r) return 'Nothing in it yet'
  const parts = []
  if (n) parts.push(plural(n, 'tracker'))
  if (c) parts.push(plural(c, 'column'))
  else if (f) parts.push(`private columns of ${plural(f, 'form')}`)
  if (r) parts.push(`routes of ${plural(r, 'workout')}`)
  const words = parts.length > 1 ? `${parts.slice(0, -1).join(', ')} and ${parts[parts.length - 1]}` : parts[0]
  return words.charAt(0).toUpperCase() + words.slice(1)
}

// A form row's subtitle with its routes: "Routes", "Heart rate and routes",
// "Heart rate, Calories and routes", "Heart rate, Calories, 2 more and routes".
function columnsAndRoutes(columns) {
  if (!columns.length) return 'Routes'
  if (columns.length <= 2) return namesWords([...columns, 'routes'])
  return `${columns.slice(0, 2).join(', ')}, ${columns.length - 2} more and routes`
}

/**
 * The forms outside a space that keep columns in your personal space (D-26,
 * P8.3), or a workout's routes (D-28, P8.6: its routes in A private space,
 * fieldPrivacy.js#hasPrivateRoutes, even with no private column), as Just
 * you's rows, by name: `[{ uri, name, columns, routes, subtitle, tracker
 * }]`, `columns` the private columns' names (a column without one reads by
 * its key), `routes` whether it keeps the routes, and `subtitle` them in
 * words ("Heart rate", "Heart rate and Power", "Routes", "Heart rate and
 * routes"). Archived forms too: their values are still in the space. A
 * tracker in a space keeps every column there already, so it is a tracker
 * row (trackersInSpace), never one of these.
 */
export function formsWithPrivateColumns(trackers, spaceOf) {
  const out = []
  for (const t of trackers || []) {
    if (!t?.uri || spaceOf(t)) continue
    const keys = privateFieldKeys(t)
    const routes = hasPrivateRoutes(t)
    if (!keys.length && !routes) continue
    const byKey = new Map((t.value?.fields || []).filter((f) => f?.key).map((f) => [f.key, f]))
    const columns = keys.map((k) => String(byKey.get(k)?.label || '').trim() || k)
    out.push({ uri: t.uri, name: String(t.value?.name || '').trim() || 'Untitled', columns, routes, subtitle: routes ? columnsAndRoutes(columns) : namesWords(columns), tracker: t })
  }
  return out.sort((a, b) => a.name.localeCompare(b.name))
}

/** A group row's subtitle: "Yours · 3 members", "You’re a member · 3 members", "Yours". */
export function groupRowWords({ mine = false, members = null } = {}) {
  const who = mine ? 'Yours' : 'You’re a member'
  return Number(members) > 0 ? `${who} · ${plural(Number(members), 'member')}` : who
}

/* ==========================================================================
   A new group
   ========================================================================== */

export const GROUP_NAME_MAX = 100
export const GROUP_ABOUT_MAX = 300

/** Does the draft hold anything leaving would lose? */
export function groupDraftHasContent(d = {}) {
  return !!(String(d.name || '').trim() || String(d.description || '').trim() || (d.members || []).length)
}

/**
 * What stops Create, in words ('' when nothing): a name first, then a
 * connection (a group is made on the server that hosts your account, now,
 * not queued), then spaces at all.
 *
 *   { field: 'name' | null, message }
 */
export function newGroupProblem(d = {}, { online = true, supported = true } = {}) {
  if (!supported) return { field: null, message: 'Groups need private spaces, which aren’t available on this account.' }
  if (!String(d.name || '').trim()) return { field: 'name', message: 'Give the group a name.' }
  if (!online) return { field: null, message: 'You’re offline. Making a group needs a connection.' }
  return null
}

/** What createGroupSteps is called with: a trimmed, clamped name and description, and each member's DID once. */
export function cleanGroupDraft(d = {}, myDid = null) {
  const name = clampText(String(d.name || '').trim(), GROUP_NAME_MAX, GROUP_NAME_MAX * 2).trim()
  const description = clampText(String(d.description || '').trim(), GROUP_ABOUT_MAX, GROUP_ABOUT_MAX * 2).trim()
  const seen = new Set(myDid ? [myDid] : [])
  const members = []
  for (const p of d.members || []) {
    const did = typeof p === 'string' ? p : p?.did
    if (!did || !String(did).startsWith('did:') || seen.has(did)) continue
    seen.add(did)
    members.push(did)
  }
  return { name, ...(description ? { description } : {}), members }
}

/**
 * The line in New group's foot, over Create: only what no field shows. A
 * missing name is the Name field's own error, so the foot leaves it out.
 * Offline says so before anything is typed (a group is made now, on the
 * server that hosts your account, not queued). `outcome` is what a failed
 * create found: 'none' (nothing was made).
 */
export function newGroupWhy(d = {}, { online = true, supported = true, tried = false, outcome = null } = {}) {
  if (!supported) return newGroupProblem(d, { online, supported }).message
  if (!online) return 'You’re offline. Making a group needs a connection.'
  if (outcome === 'none') return 'Nothing was made. Try again.'
  const problem = tried ? newGroupProblem(d, { online, supported }) : null
  return problem && problem.field !== 'name' ? problem.message : ''
}

/**
 * Making a group is several writes (the space, each person, then its name:
 * utils/spacesCreate.js#runGroupSteps), so a create that failed at the first
 * step may still have made the space (the answer was lost on the way back).
 * After it, the spaces are listed again; this says what that found, from
 * the group URIs that were there before:
 *
 *   { state: 'made', uri }   one new group of yours: it was made
 *   { state: 'none' }        a fresh listing without it: nothing was made
 *   { state: 'unsure' }      the listing failed (`listed` false), or more
 *                            than one new group appeared: it can't tell
 */
export function afterFailedCreate(beforeUris = [], groupsAfter = [], { listed = true } = {}) {
  if (!listed) return { state: 'unsure' }
  const before = new Set(beforeUris || [])
  const fresh = (groupsAfter || []).filter((g) => g?.uri && g.mine && !before.has(g.uri))
  if (fresh.length === 1) return { state: 'made', uri: fresh[0].uri }
  return fresh.length ? { state: 'unsure' } : { state: 'none' }
}

/** The half-made group's one new group, or null (afterFailedCreate's 'made'). */
export function halfMadeGroup(beforeUris = [], groupsAfter = []) {
  const r = afterFailedCreate(beforeUris, groupsAfter)
  return r.state === 'made' ? r.uri : null
}

/**
 * What a group that was made but not finished is missing, in one sentence,
 * from runGroupSteps' result: `failed` ('members' or 'name'), `pending` (the
 * DIDs not added yet, yours too when it stopped there), `owner` (your DID)
 * and `picked` (how many people you chose). The people are added before the
 * name, so a stop while adding them means it has no name yet either.
 */
export function halfMadeWords({ failed, pending = [], owner = null, picked = 0 } = {}) {
  const left = (pending || []).filter((d) => d && d !== owner).length
  if (failed === 'name') {
    return picked > 0
      ? 'Everyone you picked is in it, but its name didn’t save, so it shows as “A private group” for now.'
      : 'It’s made, but its name didn’t save, so it shows as “A private group” for now.'
  }
  if (!left) return 'Setting it up stopped part way, so it has no name yet.'
  const who =
    left >= picked
      ? picked === 1
        ? 'the person you picked isn’t'
        : `the ${picked} people you picked aren’t`
      : `${left} of the ${picked} people you picked ${left === 1 ? 'isn’t' : 'aren’t'}`
  return `Adding people stopped part way, so ${who} in it yet, and it has no name yet.`
}

/**
 * Where making a group stopped, from utils/groupMaking.js' state: made but not
 * finished, or it couldn't tell whether it was made. `{ title, line, status,
 * action, busyLabel }` (`status` the foot's line, '' for none), or null while
 * there is nothing to go on with.
 */
export function stoppedGroup(made, { owner = null, online = true } = {}) {
  if (made?.half) {
    return {
      title: 'The group is made, but not finished',
      line: halfMadeWords({ ...made.half, owner, picked: made.picked }),
      status: !online ? 'You’re offline. Finishing it needs a connection.' : made.retried ? 'It still didn’t finish. Try again in a moment.' : '',
      action: 'Finish it',
      busyLabel: 'Finishing',
    }
  }
  if (made?.outcome === 'unsure') {
    return {
      title: 'Couldn’t tell whether it was made',
      line: 'The answer didn’t come back. Check again before trying once more, so you don’t end up with two groups.',
      status: !online ? 'You’re offline. Checking needs a connection.' : made.checkedAgain ? 'Still couldn’t tell. Try again in a moment.' : '',
      action: 'Check again',
      busyLabel: 'Checking',
    }
  }
  return null
}

/**
 * What deleting a group takes with it, for its confirm: the space goes, and
 * with it every record kept in it, so your trackers in it (named, with their
 * entries: it can't be undone) and everything the other members keep there.
 * `trackers`: [{ name, entries }] (yours in the space). `{ description, button }`.
 */
export function deleteGroupWords({ trackers = [] } = {}) {
  const list = trackers || []
  const n = list.length
  const entries = list.reduce((sum, t) => sum + (Number(t?.entries) || 0), 0)
  const rest = 'Everyone else loses access to the group, its challenges and what they keep in it. What their apps have already synced can’t be recalled.'
  if (!n) {
    return {
      description: 'Everyone loses access to the group, its challenges and what they keep in it. What their apps have already synced can’t be recalled.',
      button: 'Delete',
    }
  }
  const names = list.map((t) => String(t?.name || '').trim() || 'Untitled')
  const named = names.length > 3 ? `${names.slice(0, 3).join(', ')} and ${names.length - 3} more` : names.length > 1 ? `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}` : names[0]
  const withEntries = entries ? `, with ${n === 1 ? 'its' : 'their'} ${plural(entries, 'entry', 'entries')}` : ''
  const yours = n === 1 ? `Your tracker in it, ${named}, goes too${withEntries}.` : `Your ${n} trackers in it (${named}) go too${withEntries}.`
  return { description: `${yours} ${rest}`, button: `Delete it and ${plural(n, 'tracker')}` }
}

/* ==========================================================================
   A group challenge's standings (Standings rows)
   ========================================================================== */

/**
 * useGroupBoard's ranked rows as Standings rows: rank, name (yours is
 * "You"), the figure, the bar's fraction of the leader. `hrefFor(did, row)`
 * links a member's row (their tracker in the group, else their profile; none
 * for yours).
 */
export function groupBoardRows(ranked, v, { hrefFor = null } = {}) {
  const rows = ranked || []
  const order = rankOrder(v)
  const days = v?.goal?.type === 'streak'
  const vals = rows.map((r) => Number(r.current)).filter((n) => Number.isFinite(n))
  const top = vals.length ? (order === 'asc' ? Math.min(...vals) : Math.max(...vals)) : 0
  const fmt = fmtFor(v, days ? 'streak' : 'reach')
  return rows.map((r) => {
    const cur = Number(r.current)
    const known = r.current != null && Number.isFinite(cur)
    const fraction = !known ? 0 : order === 'asc' ? (cur > 0 ? top / cur : 1) : top > 0 ? cur / top : 0
    return {
      id: r.id || r.did,
      rank: r.rank,
      name: r.you ? 'You' : r.name || 'A member',
      value: known ? fmt(cur) : '',
      fraction: Math.max(0, Math.min(1, fraction)),
      you: !!r.you,
      href: r.you || !r.did || !hrefFor ? undefined : hrefFor(r.did, r),
    }
  })
}

/** Your place on a group board, "2nd" "of 3"; null off the board or alone on it. */
export function groupPlace(ranked) {
  const rows = ranked || []
  const you = rows.find((r) => r.you)
  if (!you || rows.length < 2 || you.current == null) return null
  return { strong: ordinal(you.rank), rest: `of ${rows.length}` }
}

/**
 * The line under a group's standings: the combined total where the figures
 * add up (D-9, no shared target: "103 km together"), then what they are
 * ("Totals in km, from each person’s tracker for this challenge.").
 */
export function boardLine(ranked, v) {
  const together = togetherWords(ranked, v)
  const what = boardNote(v, { days: v?.goal?.type === 'streak' })
  return together ? `${together}. ${what}` : what
}

/* ==========================================================================
   Someone else's tracker in a space
   ========================================================================== */

/**
 * Why a tracker in a space can't be shown, in one line, by the reason
 * useSpaceRecord gives: 'unsupported' (spaces don't work on this account),
 * 'personal' (it is in someone's own space, which only they can open),
 * 'offline', 'refused' (this account isn't let in), 'signin' (this app's
 * session with you lapsed), 'signedout' (a visitor: nobody is signed in),
 * 'missing' (read, not there), 'partial' (a member's server didn't answer),
 * 'error'.
 */
export function remoteSpaceWhy(reason) {
  switch (reason) {
    case 'unsupported':
      return 'It’s kept in a private space, and private spaces aren’t available on this account.'
    case 'personal':
      return 'It’s kept in someone’s own private space, which only they can open.'
    case 'offline':
      return 'It’s kept in a private space. Opening it needs a connection.'
    case 'refused':
      return 'It’s kept in a private space, and only its members can open it. This account isn’t one of them.'
    case 'signin':
      return 'It’s kept in a private space. Sign in again to open it.'
    case 'signedout':
      return 'It’s kept in a private space, which only its members can open once signed in.'
    case 'missing':
      return 'It isn’t in the private space any more. Its owner may have deleted it.'
    case 'partial':
      return 'It’s kept in a private space, and its owner’s server didn’t answer. Try again later.'
    default:
      return 'It’s kept in a private space, and it couldn’t be read just now. Try again later.'
  }
}

// The backend's answers that mean this app's session with you lapsed (a
// frontend session the BFF no longer knows, an OAuth session it lost), not
// that the space refused you (oauth-client-backend.js#SIGN_IN_CODES).
const SIGN_IN_CODES = new Set(['FRONTEND_SESSION_INVALID', 'OAUTH_SESSION_MISSING'])

/**
 * Why a read through POST /spaces/read failed, for remoteSpaceWhy:
 * 'signin' (a lapsed session: sign in again, not "you aren't a member"),
 * 'refused' (a 403, or a 401 the space's credential path gave: not a
 * member), else 'error' (a server error, a timeout: try again later).
 */
export function spaceReadReason(e) {
  if (!e) return 'error'
  if (SIGN_IN_CODES.has(e.code) || e.message === 'Not authenticated') return 'signin'
  if (e.status === 403 || e.status === 401 || /not a member|forbidden/i.test(String(e.message || ''))) return 'refused'
  return 'error'
}
