// Private spaces and groups (pure): the words and decisions behind Settings →
// Private spaces, New group, a group page's standings and someone else's
// tracker in a space (plan P6.10; docs/SPACES.md; data-map §2.20, §6.11,
// §6.12).
//
//   - which gate failed, in plain words (spaceGate): this app's server has
//     not turned spaces on ('env-off'), your sign-in predates that
//     ('not-granted') or doesn't cover them ('scope'), your account's sign-in
//     server refused them ('refused'), the server that hosts the account
//     doesn't offer them ('pds'), or the check didn't get an answer (null);
//     and what a re-check says, only what changed (recheckWords);
//   - the Settings row's short value (spacesRowValue): "Not available",
//     "Just you", "2 groups";
//   - your personal space and your groups as rows (personalWords,
//     groupRowWords: both kinds, a group on a group host by its handle);
//   - a group's one privacy note's lead by its kind (groupPrivacyLead), why
//     a group isn't open to you (groupRefusedWords), a group on a group host
//     not added yet (hostedStateWords), the lookup's line
//     (hostedLookUpWords), an invitee's line (inviteeWords), and deleting
//     what you wrote in a group that's closed to you (deleteMyDataWords);
//   - a new group's draft: what stops Create and what the foot says
//     (newGroupProblem, newGroupWhy), what it writes (cleanGroupDraft), and
//     after a failed create, whether it was made (afterFailedCreate) and
//     what is left to do in words (halfMadeWords);
//   - what deleting a group takes with it (deleteGroupWords);
//   - a group challenge's standings as Standings rows (groupBoardRows) and
//     the line under them (boardLine: the combined total without a target,
//     decision D-9, then what the figures are);
//   - why someone else's tracker in a space can't be shown (remoteSpaceWhy,
//     spaceReadReason: a refusal by its code).
//
// The not-encrypted sentence is never worded here: every surface renders
// `constants/spaces.js#SPACE_COPY.notEncrypted` verbatim (decision D-8), and
// the group leads come from SPACE_COPY too. Copy follows spec §7: sentence
// case, no em dashes, the three visibility words, ranks not names; a group
// is a group, never a "space".

import { APP_NAME } from '../constants/app.js'
import { GROUP_HOST_DEFAULT, SPACE_COPY } from '../constants/spaces.js'
import { boardNote, fmtFor, ordinal, rankOrder, togetherWords } from './groups.js'
import { parseSpaceUri } from './spaceUri.js'
import { clampText } from './trackerDraft.js'

const plural = (n, one, many = `${one}s`) => `${n} ${n === 1 ? one : many}`

/* ==========================================================================
   The two gates (docs/SPACES.md "Turning it on")
   ========================================================================== */

/**
 * Where this account stands with spaces, from spaceStore's state:
 *
 *   { state: 'checking' }                       nothing known yet
 *   { state: 'ready' }                          both gates pass
 *   { state: 'off', reason, title, line, after?, canRecheck }
 *                                               a gate failed, or the check
 *                                               had no answer
 *
 * `reason` is spaceStore's (services/spaceService.js#probeSupport):
 * 'env-off' (this app's server hasn't turned them on), 'not-granted' (it
 * has, since you signed in), 'scope' (your account's server says your
 * sign-in doesn't cover them), 'refused' (your account's sign-in server
 * refused them: signing in again won't help), 'pds' (the account's host
 * doesn't serve them) or null (no answer: offline, a server error, a
 * session that lapsed). `after` is the one thing to do beyond waiting: sign
 * out and back in. `canRecheck` is whether Check again could change it (only
 * the host's answer and no answer can; the rest need a new sign-in, or the
 * app's server, or nothing).
 */
export function spaceGate(sp = {}, { online = true } = {}) {
  if (sp.supported) return { state: 'ready' }
  if (sp.status === 'idle' || sp.status === 'checking') return { state: 'checking' }
  const signInAgain = 'Sign out and back in to use them.'
  if (sp.reason === 'env-off' || sp.reason === 'backend') {
    return {
      state: 'off',
      reason: 'env-off',
      title: 'Not switched on for this app yet',
      line: 'This app’s server hasn’t turned private spaces on, so everything you track stays on the public network for now.',
      after: 'Once it does, sign out and back in to use them.',
      canRecheck: false,
    }
  }
  if (sp.reason === 'not-granted') {
    return {
      state: 'off',
      reason: 'not-granted',
      title: 'Sign in again to use them',
      line: 'This app’s server turned private spaces on after you signed in, so your sign-in doesn’t cover them yet.',
      after: signInAgain,
      canRecheck: false,
    }
  }
  if (sp.reason === 'scope') {
    return {
      state: 'off',
      reason: 'scope',
      title: 'Sign in again to use them',
      line: 'The server that hosts your account says your sign-in doesn’t cover private spaces.',
      after: signInAgain,
      canRecheck: false,
    }
  }
  if (sp.reason === 'refused') {
    return {
      state: 'off',
      reason: 'refused',
      title: 'Not allowed by your account yet',
      line: 'Your account’s sign-in server doesn’t allow this yet, so everything you track stays on the public network for now.',
      canRecheck: false,
    }
  }
  if (sp.reason === 'pds') {
    return {
      state: 'off',
      reason: 'pds',
      title: 'Your account’s server doesn’t offer them yet',
      line: 'A private space is kept by the server that hosts your account, and most don’t offer one yet. Everything still works on the public network, and this turns on by itself once yours does.',
      canRecheck: true,
    }
  }
  const refused = sp.errorStatus === 401 || sp.errorStatus === 403 || /scope/i.test(String(sp.error || ''))
  return {
    state: 'off',
    reason: null,
    title: 'Couldn’t check just now',
    line: online ? 'The check didn’t get an answer. Check again in a moment.' : 'You’re offline. Checking needs a connection.',
    ...(online && refused ? { after: 'If it keeps happening, sign out and back in.' } : {}),
    canRecheck: true,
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
 * (spaces work, no groups), "1 group", "3 groups". A group counts once it is
 * yours to use: one you made or joined, or a group host's that has added
 * this app (not one only listed by the host).
 */
export function spacesRowValue(sp = {}) {
  if (!sp.supported) return sp.status === 'idle' || sp.status === 'checking' || sp.reason == null ? '' : 'Not available'
  const n = (sp.groups || []).filter((g) => g && (g.kind !== 'hosted' || g.added || g.joined)).length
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
 * "Nothing in it yet", "1 tracker", "4 trackers".
 */
export function personalWords({ exists = false, count = 0 } = {}) {
  if (!exists) return 'Not made yet'
  return count ? plural(count, 'tracker') : 'Nothing in it yet'
}

/**
 * A group row's subtitle. A group this app made: "Yours · 3 members",
 * "You’re a member · 3 members", "Yours". A group on a group host reads its
 * handle ("rainshadow-riders.opensocial.fyi · 12 members"), or, before this
 * app is in it, "Not added yet" or "Didn’t finish adding".
 */
export function groupRowWords({ mine = false, members = null, kind = 'own', handle = null, added = true, stuck = false } = {}) {
  const count = Number(members) > 0 ? ` · ${plural(Number(members), 'member')}` : ''
  if (kind === 'hosted') {
    if (stuck) return 'Didn’t finish adding'
    if (!added) return 'Not added yet'
    return handle ? `${handle}${count}` : `A group${count}`
  }
  return `${mine ? 'Yours' : 'You’re a member'}${count}`
}

/**
 * The lead of a group's one privacy note (spec §7: on its page and wherever
 * it is picked as a place for data, then SPACE_COPY.notEncrypted): a group
 * this app made, ownGroupLead; one on a group host, hostedLead, or
 * hostedOpen once its admins have opened it to anyone.
 */
export function groupPrivacyLead(row = null) {
  if (!row) return ''
  if (row.kind === 'hosted') return row.open ? SPACE_COPY.hostedOpen : SPACE_COPY.hostedLead
  return SPACE_COPY.ownGroupLead
}

/**
 * Why a group's page can't show it, by the refusal's code (useGroup's
 * `refused`); '' for a code the Private spaces gate words instead
 * (spaceGate: unsupported, scope, …).
 */
export function groupRefusedWords(code) {
  switch (code) {
    case 'not-member':
      return 'This group isn’t open to you.'
    case 'closed-to-members':
      return `${APP_NAME} isn’t open to this group’s members right now.`
    case 'deleted':
      return 'This group was deleted.'
    case 'deactivated':
      return 'This group is switched off.'
    case 'unknown-host':
      return `This group is on a server ${APP_NAME} doesn’t know.`
    default:
      return ''
  }
}

/**
 * A group on a group host that this app isn't in yet, for its page:
 * `{ line, action? }`. Stuck (the host made it but the group doesn't list
 * it): what happened and who can fix it, no action. Not added, and you may
 * add it: the action and what it does. Not added, and you may not: who can.
 * null once it is added.
 */
export function hostedStateWords(row = null) {
  if (!row || row.kind !== 'hosted') return null
  if (row.stuck) return { line: `Adding ${APP_NAME} didn’t finish, or the group removed it. Its admins can sort it out on the group’s site.` }
  if (row.added) return null
  if (row.canAdd) return { action: `Add ${APP_NAME} to this group`, line: 'Its members can then start challenges in it and log to them.' }
  return { line: `An admin of the group can add ${APP_NAME}.` }
}

/** The line beside Look them up: what the lookup tells which host (a host name or its address). */
export function hostedLookUpWords(host = GROUP_HOST_DEFAULT) {
  const name = String(host || '').trim().replace(/^https?:\/\//, '').replace(/[/?#].*$/, '') || GROUP_HOST_DEFAULT
  return name === GROUP_HOST_DEFAULT ? SPACE_COPY.hostedLookUp : `This asks ${name} which groups you’re in.`
}

/** An invitee's line on a group's page, over Join. */
export function inviteeWords(name) {
  const n = String(name || '').trim()
  return n ? `You were added to ${n}.` : 'You were added to this group.'
}

/**
 * Deleting what you wrote in a group that's no longer open to you, for its
 * confirm: how much of yours goes (the store's own records there:
 * `{ trackers, entries, other }` counts), `{ description, button }`.
 */
export function deleteMyDataWords({ trackers = 0, entries = 0, other = 0 } = {}) {
  const t = Number(trackers) || 0
  const e = Number(entries) || 0
  const o = Number(other) || 0
  if (!t && !e && !o) return { description: 'Nothing you wrote in it is left.', button: 'Delete what I wrote' }
  const parts = [t && plural(t, 'tracker'), e && plural(e, 'entry', 'entries'), o && plural(o, 'other record')].filter(Boolean)
  const list = parts.length > 1 ? `${parts.slice(0, -1).join(', ')} and ${parts[parts.length - 1]}` : parts[0]
  return {
    description: `Your ${list} in it go for good. What others have already read can’t be recalled.`,
    button: 'Delete what I wrote',
  }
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

/** What createGroup is called with: a trimmed, clamped name and description, and each member's DID once. */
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
 * Making a group is several writes (the space, its name, then each person:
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
 * from runGroupSteps' result: `failed` ('name' or 'members'), `pending` (the
 * DIDs not added yet), `owner` (your DID, never added) and `picked` (how
 * many people you chose). The name is written before the people are added,
 * so a stop at the name means nobody you picked is in it yet either.
 */
export function halfMadeWords({ failed, pending = [], owner = null, picked = 0 } = {}) {
  const left = (pending || []).filter((d) => d && d !== owner).length
  const nobody = picked === 1 ? 'the person you picked isn’t' : `the ${picked} people you picked aren’t`
  if (failed === 'name') {
    return picked > 0
      ? `It’s made, but its name didn’t save, so it shows as “A private group” for now, and ${nobody} in it yet.`
      : 'It’s made, but its name didn’t save, so it shows as “A private group” for now.'
  }
  if (!left) return 'Setting it up stopped part way.'
  const who = left >= picked ? nobody : `${left} of the ${picked} people you picked ${left === 1 ? 'isn’t' : 'aren’t'}`
  return `Adding people stopped part way, so ${who} in it yet.`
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
 * Each member's place in a group challenge's field
 * (services/spaceService.js#loadSpaceChallengeField), before scoring: one per
 * member, from their latest participant record for this challenge, with the
 * tracker they count with only when it is their own, in this space (its
 * URI's author is the participant), and that tracker's entries (the field
 * holds only its writer's own). So a member can't count another's tracker,
 * or log onto it (space-board-1; the public board's SQL has `e.did = p.did`).
 * `skip` leaves a DID out (yours, which the store's copy stands for).
 *
 *   fieldPlaces(field, { space, challengeUri, skip }) → [{ did, trackerUri, tracker, entries }]
 */
export function fieldPlaces(field, { space = null, challengeUri = null, skip = null } = {}) {
  if (!field || !space || !challengeUri) return []
  const byUri = new Map((field.trackers || []).map((t) => [t.uri, t]))
  const latest = new Map()
  for (const p of field.participants || []) {
    if (!p?.did || p.did === skip || p.value?.challenge !== challengeUri) continue
    const at = String(p.value?.createdAt || '')
    const prev = latest.get(p.did)
    if (!prev || at > String(prev.value?.createdAt || '')) latest.set(p.did, p)
  }
  return [...latest.values()].map((p) => {
    const t = p.value?.tracker
    const at = typeof t === 'string' ? parseSpaceUri(t) : null
    const trackerUri = at && at.spaceUri === space && at.did === p.did ? t : null
    const tracker = trackerUri ? byUri.get(trackerUri) || null : null
    return { did: p.did, trackerUri, tracker, entries: tracker ? field.entriesByTracker?.[trackerUri] || [] : [] }
  })
}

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
 * 'error'; or a refusal's own code (constants/spaces.js#REFUSAL_CODES):
 * 'not-member', 'closed-to-members', 'deleted', 'deactivated', 'scope',
 * 'app-refused', 'version', 'unknown-host'.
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
    case 'not-member':
      return 'It’s kept in a private space, and only its members can open it. This account isn’t one of them.'
    case 'closed-to-members':
      return `It’s kept in a group, and ${APP_NAME} isn’t open to its members right now.`
    case 'deleted':
      return 'It was kept in a group that was deleted.'
    case 'deactivated':
      return 'It’s kept in a group that is switched off right now.'
    case 'scope':
      return 'It’s kept in a private space. Sign out and back in to open it.'
    case 'app-refused':
      return `It’s kept in a private space that doesn’t let ${APP_NAME} open it.`
    case 'version':
      return `It’s kept in a private space on a server ${APP_NAME} can’t read yet.`
    case 'unknown-host':
      return `It’s kept in a group on a server ${APP_NAME} doesn’t know.`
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
 * Why a read through POST /spaces/read failed, for remoteSpaceWhy: a
 * refusal's own code (the backend answered `{ refused }`, which
 * oauth-client-backend.js#readSpace throws as `SpaceRefused`); 'signin' (a
 * lapsed session: sign in again, not "you aren't a member"); 'refused' (a
 * 401 or 403 the backend gave without a code); else 'error' (a server error,
 * a timeout: try again later).
 */
export function spaceReadReason(e) {
  if (!e) return 'error'
  if (e.code === 'SpaceRefused') return e.refused || 'refused'
  if (SIGN_IN_CODES.has(e.code) || e.message === 'Not authenticated') return 'signin'
  if (e.status === 403 || e.status === 401 || /not a member|forbidden/i.test(String(e.message || ''))) return 'refused'
  return 'error'
}
