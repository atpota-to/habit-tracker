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
//   - the screens' words for both kinds of group (design §7): a row's line
//     on Groups and challenges and on Private spaces (groupListLine,
//     spacesGroupLine, rowClosedCode, groupClosedLine), the group host
//     lookup's row, setting and read (hostedLookUpTitle, hostedReadWords,
//     hostLabel), a group page's head (groupKicker, groupWaitTitle), the
//     page for a link that isn't yours (openGroupWords) and for one refused
//     by its code (groupRefusedPage), a member's place (memberRoleWords,
//     ADDED_NOT_JOINED), the one privacy note's lead where a group or a
//     space is picked or listed (pickedGroupLead, spaceChoiceLead,
//     groupsNoteLead, hostedStandingsLead), the wide sign-in's line
//     (wildcardWords) and the toasts after a group's writes (groupDoneWords);
//   - a new group's draft: what stops Create and what the foot says
//     (newGroupProblem, newGroupWhy), what it writes (cleanGroupDraft), and
//     after a failed create, whether it was made (afterFailedCreate) and
//     what is left to do in words (halfMadeWords);
//   - what deleting a group takes with it (deleteGroupWords);
//   - a group challenge's standings as Standings rows (groupBoardRows) and
//     the line under them (boardLine: the combined total without a target,
//     decision D-9, then what the figures are);
//   - why someone else's tracker in a space can't be shown (remoteSpaceWhy,
//     spaceReadReason: a refusal by its code), and why a check-in didn't
//     load (activityFailWords: offline, cut short in a group, no answer).
//
// The not-encrypted sentence is never worded here: every surface renders
// `constants/spaces.js#SPACE_COPY.notEncrypted` verbatim (decision D-8), and
// the group leads come from SPACE_COPY too. Copy follows spec §7: sentence
// case, no em dashes, the three visibility words, ranks not names; a group
// is a group, never a "space".

import { APP_NAME } from '../constants/app.js'
import { CLOSED_SPACE_CODES, GROUP_HOST_DEFAULT, SPACE_COPY } from '../constants/spaces.js'
import { boardNote, fmtFor, joinSentence, newTrackerGroupCode, newTrackerGroupWords, ordinal, rankOrder, readingOf, togetherWords } from './groups.js'
import { groupKindOf, parseSpaceUri, spaceOfUri } from './spaceUri.js'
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
 * out and back in (for 'env-off' and 'refused', once the server allows it:
 * a new sign-in asks for spaces again). `canRecheck` is whether Check again could change it (only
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
      // A new sign-in asks for spaces again, and clears this once they're granted.
      after: 'Once it does, sign out and back in to use them.',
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
 * The one line where a read of a group closed to you would be (a
 * challenge's standings, its notes), by the closed code
 * (spaceStore#isSpaceClosed, constants/spaces.js#CLOSED_SPACE_CODES):
 * groupRefusedWords, and for the two codes it leaves out, why this app
 * can't open it. A definite no, so nothing beside it says to try again.
 * '' for a code that doesn't close a group.
 */
export function closedGroupWords(code) {
  if (!CLOSED_SPACE_CODES.has(code)) return ''
  if (code === 'app-refused') return `This group doesn’t let ${APP_NAME} open it.`
  if (code === 'version') return `This group is on a server ${APP_NAME} can’t read yet.`
  return groupRefusedWords(code) || 'This group can’t be opened here.'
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
  if (row.canAdd) return { action: `Add ${APP_NAME} to this group`, line: `With ${APP_NAME} in it, its members can start challenges here and log to them.` }
  return { line: `An admin of the group can add ${APP_NAME}.` }
}

/** A group host as the copy names it: its host name ("opensocial.fyi"), from a name or an address. */
export function hostLabel(host = GROUP_HOST_DEFAULT) {
  return String(host || '').trim().replace(/^https?:\/\//, '').replace(/[/?#].*$/, '') || GROUP_HOST_DEFAULT
}

/** The line beside Look them up: what the lookup tells which host (a host name or its address). */
export function hostedLookUpWords(host = GROUP_HOST_DEFAULT) {
  const name = hostLabel(host)
  return name === GROUP_HOST_DEFAULT ? SPACE_COPY.hostedLookUp : `This asks ${name} which groups you’re in.`
}

/** The lookup's row and its setting: "Your groups on opensocial.fyi", "Look up my groups on opensocial.fyi". */
export function hostedLookUpTitle(host = GROUP_HOST_DEFAULT, { setting = false } = {}) {
  return setting ? `Look up my groups on ${hostLabel(host)}` : `Your groups on ${hostLabel(host)}`
}

/**
 * What the group host's part of a list says while it isn't a list yet, or
 * isn't all of it: `loading` (a Loading label), `failed` (with Try again),
 * `offline` (in place of failed: Try again could only fail), `truncated` (it
 * listed more groups than were read).
 */
export function hostedReadWords(host = GROUP_HOST_DEFAULT) {
  const h = hostLabel(host)
  return {
    loading: `Looking up your groups on ${h}`,
    failed: `Couldn’t look up your groups on ${h}.`,
    offline: `Looking up your groups on ${h} needs a connection.`,
    truncated: `You’re in more groups on ${h} than this shows.`,
  }
}

/**
 * What a list of your groups shows in place of rows (Groups and challenges'
 * Private groups, Private spaces' Groups), from spaceStore's `ownListing`
 * (whether the listing of your own groups came back whole this session):
 * 'list' (there are rows), 'failed' (it didn't come back: Try again),
 * 'waiting' (not back yet: a loading row), 'host' (yours are known, the group
 * host's part is still being read and says so itself: nothing here), 'none'
 * (no groups: said only once the listing came back whole). Architecture rule
 * 9: none known is not none.
 */
export function groupsListState({ count = 0, listing = 'idle', hostWaits = false } = {}) {
  if (count > 0) return 'list'
  if (listing === 'error') return 'failed'
  if (listing !== 'ready') return 'waiting'
  return hostWaits ? 'host' : 'none'
}

/**
 * The line under a list of your groups (groupsListState 'list') when the
 * listing of your own groups didn't come back this session (`ownListing`
 * 'error'): the rows are a group host's, or what this device listed last,
 * so one of yours may be missing (architecture rule 9). `{ online, offline }`
 * for ReadFailed (Try again beside the online words), or null when the list
 * is whole, or isn't drawn (groupsListState's 'failed' says so itself).
 */
export function groupsListShort({ count = 0, listing = 'idle' } = {}) {
  if (!(count > 0) || listing !== 'error') return null
  return { online: 'Couldn’t load all your groups, so some may be missing.', offline: 'Your groups need a connection.' }
}

/**
 * Your challenges' line while that listing is out (`ownListing` 'error'): a
 * challenge in a group the store doesn't know of isn't read, so one may be
 * missing from the list, and an empty list isn't none. '' otherwise.
 */
export function challengesGroupsShort(listing) {
  return listing === 'error' ? 'A challenge in one of your groups may be missing.' : ''
}

/**
 * Whether Your challenges waits before it may say "No challenges yet": a
 * challenge you made or joined in one of your groups is read only once the
 * spaces store knows whether spaces work here (`status` 'idle' or
 * 'checking': a first launch with no spaces cache) and has your own groups'
 * first listing back this session (`listing`, as listingShown draws it:
 * 'loading', or 'idle' while spaces are known to work and the listing
 * hasn't begun). Architecture rule 9: none read yet is not none. A listing
 * that failed says so instead (challengesGroupsShort), and one that came
 * back, or a definite no ('unsupported' with nothing to list), waits for
 * nothing.
 */
export function challengesGroupsWait({ status = 'idle', listing = 'idle' } = {}) {
  if (status === 'idle' || status === 'checking') return true
  if (listing === 'loading') return true
  return listing === 'idle' && status === 'ready'
}

/**
 * spaceStore's `ownListing` as Groups and challenges draws it: while a
 * listing that failed is read again (Try again, or back online: 'loading'
 * after 'error'), the failed one stands until it answers, so its line stays
 * with Try again busy beside it, rather than a loading row, or "No
 * challenges yet" in Your challenges, for the length of the read
 * (architecture rule 9). `settled`: the last listing this screen saw settle
 * ('ready' or 'error'), or null.
 */
export function listingShown(listing, settled = null) {
  return listing === 'loading' && settled === 'error' ? 'error' : listing
}

/**
 * A group that's closed to you, in a row's few words ('' for one that
 * isn't): every code in CLOSED_SPACE_CODES has its words, so a row sorted
 * with the closed ones (groups.js#sortGroupRows) says why it sits there. One
 * this app can't open (a host it doesn't know, an app or a version the host
 * refuses) says so.
 */
export function groupClosedLine(code) {
  if (code === 'not-member' || code === 'closed-to-members') return 'Not open to you'
  if (code === 'deleted') return 'Deleted'
  if (code === 'deactivated') return 'Switched off'
  if (code === 'unknown-host' || code === 'app-refused' || code === 'version') return HOST_REFUSED
  return ''
}

/**
 * Why a group row is closed to you, as a refusal's code: its last read's
 * (useGroupRows' `refused`, when it is a closed code), else what its group
 * host said (switched off, no longer listing you, or a refusal of its own
 * that closes it, as unknown-host); null when it isn't.
 */
export function rowClosedCode(row = {}) {
  if (row.refused && CLOSED_SPACE_CODES.has(row.refused)) return row.refused
  if (row.kind === 'hosted') {
    if (row.deactivated) return 'deactivated'
    if (row.vouched === false) return 'not-member'
    if (row.hostRefused && CLOSED_SPACE_CODES.has(row.hostRefused)) return row.hostRefused
  }
  return null
}

// A group host's group it hasn't answered for yet (`known` false: its row
// comes from your own listing alone): nothing about it is known, so it says
// only that its host didn't answer (`hostDown`), or nothing while it's read.
const unknownHosted = (row) => row.kind === 'hosted' && row.known === false
const HOST_DOWN = 'Its host didn’t answer'
// A group host's group none of this app's hosts knows (its host refused it
// as unknown-host): its page says so in full.
const HOST_REFUSED = 'Can’t be opened here'

/**
 * A group host's handle where its row or page shows it beside the name: ''
 * when the name is the handle (a group with no display name is named by its
 * handle), so the same words never sit twice in one row.
 */
function shownHandle(row = {}) {
  const handle = String(row.handle || '').trim()
  return handle && String(row.name || '').trim() !== handle ? handle : ''
}

/**
 * A group's line on Private spaces: closed to you, else groupRowWords
 * ("Yours · 3 members", a group host's by its handle); a group host's it
 * hasn't answered for, that its host didn't (`hostDown`), else nothing yet.
 * No member count from a read of who is in it that came back in part
 * (`row.membersPartial`, shownMemberCount): it isn't the group's.
 */
export function spacesGroupLine(row = {}, { hostDown = false } = {}) {
  const closed = groupClosedLine(rowClosedCode(row))
  if (closed) return closed
  if (row.kind === 'hosted' && row.hostRefused) return HOST_REFUSED
  if (unknownHosted(row)) return hostDown ? HOST_DOWN : ''
  const members = shownMemberCount(row.members, { partial: !!row.membersPartial })
  if (row.kind === 'hosted' && row.added && !row.stuck) {
    const count = Number(members) > 0 ? plural(Number(members), 'member') : ''
    return [shownHandle(row), count].filter(Boolean).join(' · ')
  }
  return groupRowWords({ mine: !!row.mine, members, kind: row.kind || 'own', handle: row.handle || null, added: row.kind !== 'hosted' || !!row.added, stuck: !!row.stuck })
}

/**
 * A group's line on Groups and challenges. A group this app made: who is in
 * it and what it is doing ("3 members · 361 km together"), else "Nothing
 * running yet" (`idle`: no challenge, and none being read). One on a group
 * host reads its handle first ("rainshadow-riders.opensocial.fyi · 12
 * members"), or that this app isn't in it yet; one its host hasn't answered
 * for yet says nothing, or that the host didn't answer (`hostDown`), never
 * "Not added yet". A group that's closed to you says so (`row.refused`; a
 * hosted one switched off too).
 */
export function groupListLine(row = {}, { members = null, together = '', running = '', idle = false, hostDown = false } = {}) {
  const closed = groupClosedLine(rowClosedCode(row))
  if (closed) return closed
  if (row.kind === 'hosted' && row.hostRefused) return HOST_REFUSED
  if (unknownHosted(row)) return hostDown ? HOST_DOWN : ''
  const count = Number(members) > 0 ? plural(Number(members), 'member') : ''
  const doing = together || running
  if (row.kind === 'hosted') {
    if (row.stuck || !row.added) return groupRowWords({ kind: 'hosted', added: !!row.added, stuck: !!row.stuck })
    return [shownHandle(row), count, doing].filter(Boolean).join(' · ')
  }
  return [count, doing].filter(Boolean).join(' · ') || (idle ? 'Nothing running yet' : '')
}

/**
 * The kicker over a group's page: "Private group · 3 members"; a group on a
 * group host by its handle, "rainshadow-riders.opensocial.fyi · 12 members".
 */
export function groupKicker(row = {}, members = null) {
  const count = Number(members) > 0 ? plural(Number(members), 'member') : ''
  // A group host's group its host hasn't named yet has no kicker: its title
  // already says "A group" (or is its handle).
  const what = row.kind === 'hosted' ? shownHandle(row) : 'Private group'
  return [what, count].filter(Boolean).join(' · ')
}

/** A group page's title before its name is known: a group this app made is a private group; one on a group host may not be. */
export function groupWaitTitle(kind) {
  return kind === 'hosted' ? 'A group' : 'A private group'
}

/**
 * The page for a group link that isn't one of yours, before anything is
 * read from it: its title, the address as a row (who made an app-made group,
 * a group host's group by its handle, else its DID) and the line on what
 * opening it tells (SPACE_COPY.openUnknown).
 */
export function openGroupWords(kind, { handle = null, did = null } = {}) {
  const h = String(handle || '').trim()
  const address =
    kind === 'own'
      ? { title: 'A private group', subtitle: h ? `Made by @${h}` : did ? `Made by ${did}` : '' }
      : { title: 'A group', subtitle: h || did || '' }
  return { title: 'Open this group?', address, line: SPACE_COPY.openUnknown, open: 'Open it' }
}

/**
 * A group page that can't show the group, by the refusal's code (useGroup's
 * `refused`): `{ title, line }`. The codes the Private spaces gate words
 * ('unsupported', 'scope') take its words: `gate` is spaceGate's result for
 * this account ('unsupported'), else its words for that reason. Where private
 * spaces work here (`gate` ready), 'unsupported' is about the group: one on a
 * group host this sign-in can't reach (`hostedOff`), else a server that
 * can't be read. Where the check had no answer (`gate` off with no reason),
 * it is not a no: the gate's line says so, and `recheck` (as New group's)
 * offers Check again.
 */
export function groupRefusedPage(code, gate = null, { hostedOff = false } = {}) {
  switch (code) {
    case 'not-member':
      return { title: 'This group isn’t open to you', line: 'It may have been deleted, or you’re not in it.' }
    case 'closed-to-members':
      return { title: `${APP_NAME} isn’t open to this group’s members right now`, line: 'Its admins can change that on the group’s site.' }
    case 'deleted':
      return { title: 'This group was deleted', line: '' }
    case 'deactivated':
      return { title: 'This group is switched off', line: '' }
    case 'unknown-host':
      return { title: 'This group can’t be opened here', line: `It’s on a server ${APP_NAME} doesn’t know.` }
    case 'app-refused':
      return { title: 'This group can’t be opened here', line: `It doesn’t let ${APP_NAME} open it.` }
    case 'version':
      return { title: 'This group can’t be opened here', line: `It’s on a server ${APP_NAME} can’t read yet.` }
    case 'scope': {
      const g = spaceGate({ status: 'unsupported', reason: 'scope' })
      return { title: 'Sign in again to open it', line: `${g.line} ${g.after}` }
    }
    case 'unsupported': {
      if (gate && gate.state === 'ready') {
        return hostedOff
          ? { title: 'This group can’t be opened here', line: 'Groups on other servers aren’t available on this account.' }
          : { title: 'This group can’t be opened here', line: `It’s on a server ${APP_NAME} can’t read yet.` }
      }
      if (gate && gate.state === 'off' && gate.reason == null) return { title: 'Couldn’t check whether groups work here', line: gate.line, recheck: true }
      const g = gate && gate.state === 'off' ? gate : spaceGate({ status: 'unsupported', reason: 'pds' })
      return { title: 'Groups aren’t available here', line: g.after ? `${g.line} ${g.after}` : g.line }
    }
    default:
      return { title: 'This group can’t be opened here', line: '' }
  }
}

/** A member's place in a group, as their row's value: "Owner" (whoever made a group this app made), "Admin" (a group host's admin), else ''. */
export function memberRoleWords(m = {}, { authority = null } = {}) {
  if (m.owner || (authority && m.did === authority)) return 'Owner'
  return (m.roles || []).includes('admin') ? 'Admin' : ''
}

/** Added people, before they join a group of yours: the heading over them. */
export const ADDED_NOT_JOINED = 'Added, hasn’t joined yet'

/**
 * The one privacy note's lead where a challenge is put in a group (Start
 * something together's Who step): the group's lead (a new group is one this
 * app makes), then, when a private tracker's setup goes with it, that its
 * members see it.
 */
export function pickedGroupLead(row = null, { leaves = false, setupName = '' } = {}) {
  const lead = groupPrivacyLead(row || { kind: 'own' })
  return leaves ? `${lead} Its members see how ${String(setupName || '').trim() || 'your tracker'} is set up.` : lead
}

/**
 * The one privacy note's lead where a space is picked for a tracker (New
 * tracker's Which space: `option` is useCreateTracker's `{ kind, open }`):
 * your own space has none (the card already says only you), a group its
 * kind's lead.
 */
export function spaceChoiceLead(option = null) {
  if (!option || option.kind === 'personal' || !option.kind) return ''
  return groupPrivacyLead({ kind: option.kind, open: !!option.open })
}

/**
 * Groups and challenges' one privacy note (and Friends' groups): only a
 * group's members can open it, unless a group host's admins open theirs to
 * anyone. `standings`: Friends' wording, which shows their standings too.
 */
export function groupsNoteLead(groups = [], { standings = false } = {}) {
  if ((groups || []).some((g) => g?.kind === 'hosted')) return 'Only members can open a group, unless its admins open it to anyone.'
  return standings ? 'Only members can open a group and see its standings.' : 'Only members can open a group.'
}

/**
 * A tracker's "Who can see it" reading (utils/trackerPage.js#visibilityOf's
 * `{ kind, word }`), told the group it is in (`group`: spaceStore's row, or
 * `{ kind }` when the row isn't known): a group host's group whose admins
 * opened it to anyone (`group.open`) isn't private, so it reads "Open to
 * anyone" with the public icon; any other group is "A private group" (a
 * group is never called a space); your own private space, and a tracker
 * outside a space, as visibilityOf says. The privacy note under it keeps
 * the group's lead (hostedOpen).
 */
export function trackerVisibility(vis, group = null) {
  if (vis?.kind !== 'space' || !group) return vis
  if (group.kind === 'hosted' && group.open) return { kind: 'public', word: 'Open to anyone' }
  return { kind: 'space', word: 'A private group' }
}

/**
 * Where a tracker in a space is, as a list row's few words beside its
 * reading (Trackers, Home's today, the log sheet's picker): "your private
 * space", "private group", or "open to anyone" for a group host's group
 * its admins opened (trackerVisibility). '' for a tracker outside a space.
 * `group` is spaceStore's row for its space (groupRowFor) or null; a group
 * whose row isn't known reads as private.
 */
export function spaceRowWord(tracker, group = null) {
  const space = tracker?.space || spaceOfUri(tracker?.uri)
  if (!space) return ''
  const kind = groupKindOf(space)
  if (!kind) return 'your private space'
  return trackerVisibility({ kind: 'space', word: '' }, group || { kind }).kind === 'public' ? 'open to anyone' : 'private group'
}

/**
 * The join sheet's one privacy note, `{ kind: 'public' | 'space', text }`
 * (the screen adds SPACE_COPY.notEncrypted to a space's): a public challenge
 * is public; one in a group this app made shows you to its members; one in
 * a group host's group leads with what joining hands that host
 * (SPACE_COPY.hostedLead: it keeps a copy, its admins decide who reads it),
 * since joining by copy makes a tracker there, unless its admins opened it
 * to anyone (`group.open`), when anyone sees you. A group host's group whose
 * row isn't known (`group` null) reads as the lead says: its admins decide.
 */
export function joinPrivacy(challenge, group = null) {
  const space = spaceOfUri(challenge?.uri)
  if (!space) return { kind: 'public', text: joinSentence(challenge) }
  if (groupKindOf(space) === 'hosted') {
    if (group?.open) return { kind: 'space', text: joinSentence(challenge, { open: true }) }
    return { kind: 'space', text: `${SPACE_COPY.hostedLead} ${joinSentence(challenge, { hosted: true })}` }
  }
  return { kind: 'space', text: joinSentence(challenge) }
}

/** A challenge's standings in a group of a group host: its kind's lead (an app-made group's surfaces keep their own words). */
export function hostedStandingsLead(row = null) {
  return groupPrivacyLead({ kind: 'hosted', open: !!row?.open })
}

/** The line on Private spaces when this sign-in's grant is the wide development form. */
export function wildcardWords() {
  return `This sign-in lets ${APP_NAME} open every private space you can, and change or delete the ones you own, whichever app made them.`
}

/**
 * Why adding this app to a group host's group didn't go through, by the
 * host's refusal (spaceStore#addAppToGroup's `refused`, `stuck`, `offline`):
 * 'forbidden' (you may not after all), 'deactivated', 'unknown-host',
 * 'not-member' (it no longer lists you), 'stuck' (the host made it, the
 * group doesn't list it), 'offline', 'error'
 * (no answer, or one that wasn't a refusal: worth trying again), or any
 * other refusal the host gave, a definite no, so nothing says to try again.
 */
export function addAppRefusedWords(code) {
  switch (code) {
    case 'forbidden':
      return `An admin of the group can add ${APP_NAME}.`
    case 'deactivated':
      return 'This group is switched off.'
    case 'unknown-host':
    case 'not-member':
      return groupRefusedWords(code)
    case 'stuck':
      return hostedStateWords({ kind: 'hosted', stuck: true }).line
    case 'offline':
      return 'Adding it needs a connection.'
    case 'error':
    case null:
    case undefined:
    case '':
      return 'Couldn’t add it to the group. Try again.'
    default:
      return 'Couldn’t add it to the group.'
  }
}

/** Toasts for a group's writes: adding this app, joining, adding people, deleting what you wrote. */
export function groupDoneWords(kind, { name = '', count = 0, who = '' } = {}) {
  const n = String(name || '').trim() || 'the group'
  if (kind === 'app') return `${APP_NAME} is in ${n} now.`
  if (kind === 'joined') return `You’re in ${n} now.`
  if (kind === 'added') return count === 1 && who ? `Added ${who} to ${n}.` : `Added ${plural(count, 'person', 'people')} to ${n}.`
  if (kind === 'cleared') return `What you wrote in ${n} is deleted.`
  return ''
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
  // A member with nothing logged yet (`current` null) is no figure and no
  // part of the leader's scale (a 0 there would empty every bar of a board
  // ranked low to high): groups.js#readingOf.
  const vals = rows.map((r) => readingOf(r.current)).filter((n) => n != null)
  const top = vals.length ? (order === 'asc' ? Math.min(...vals) : Math.max(...vals)) : 0
  const fmt = fmtFor(v, days ? 'streak' : 'reach')
  return rows.map((r) => {
    const cur = readingOf(r.current)
    const known = cur != null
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

/**
 * Your place on a group board, "2nd" "of 3"; null off the board or alone on
 * it, and null on a board some members' servers didn't answer for
 * (`partial`): a place among the members heard from isn't your place.
 */
export function groupPlace(ranked, { partial = false } = {}) {
  const rows = ranked || []
  const you = rows.find((r) => r.you)
  if (partial || !you || rows.length < 2 || you.current == null) return null
  return { strong: ordinal(you.rank), rest: `of ${rows.length}` }
}

/**
 * The line under a group's standings: the combined total where the figures
 * add up (D-9, no shared target: "103 km together"), then what they are
 * ("Totals in km, from each person’s tracker for this challenge."). On a
 * board some members' servers didn't answer for (`partial`) there is no
 * total: it would be a total over the members heard from, not the group.
 */
export function boardLine(ranked, v, { partial = false } = {}) {
  const together = partial ? '' : togetherWords(ranked, v)
  const what = boardNote(v, { days: v?.goal?.type === 'streak' })
  return together ? `${together}. ${what}` : what
}

// The opening every line about a read across a group's members that came
// back in part shares. True of every way one does: a member's server didn't
// answer (partial, timeout), the read ran out of room for someone (budget),
// or the group lists more writers than one read takes (cut), so it never
// says a server failed when none did.
const PARTIAL_OPENING = 'Not every member could be read'

/**
 * The one line under a group board read in part (a group's page and a
 * challenge's, the same words): someone may be missing, and no place is
 * given until everyone can be read.
 */
export function partialBoardWords() {
  return `${PARTIAL_OPENING}, so someone may be missing. Places show once they can be.`
}

/**
 * The line under a group's members when their read came back in part
 * (spaceStore's `membersPartialBySpace`: a member's server, or the owner's
 * list of who joined, didn't answer): the list is who was found, and
 * someone may be missing. Try again sits beside it.
 */
export function partialMembersWords() {
  return `${PARTIAL_OPENING}, so someone may be missing.`
}

/**
 * A group's challenges list when its read came back in part (with none in
 * it, never "Nothing running yet").
 */
export function partialChallengesWords() {
  return `${PARTIAL_OPENING}, so a challenge may be missing.`
}

/**
 * A group's page whose challenges list and one or more of its challenges'
 * standings came back in part: the one line for both (its Try again reads
 * all of them again), in place of partialChallengesWords under the list and
 * partialBoardWords under each board. Null unless both are partial.
 */
export function partialGroupPageWords({ list = false, boards = false } = {}) {
  if (!list || !boards) return null
  return `${PARTIAL_OPENING}, so a challenge or someone’s figures may be missing. Places show once they can be.`
}

/**
 * A group's member count where a row or a page head shows one: none from a
 * read that came back in part (`partial`), since a count of who was found
 * isn't the group's (architecture rule 9).
 */
export function shownMemberCount(count, { partial = false } = {}) {
  return partial ? null : count
}

/**
 * A group board some members' servers didn't answer for, as plain rows: the
 * members heard from and their figures, with no rank and no bar against a
 * leader (either would claim a place over everyone). Yours first, then the
 * others by name, so their order isn't read as a ranking. `days`: the
 * figures are days. `hrefFor(did, row)` links a member's row (none for
 * yours).
 *
 *   heardFromRows(ranked, v, { days, hrefFor }) → [{ id, did, name, value, you, href }]
 */
export function heardFromRows(ranked, v, { days = false, hrefFor = null } = {}) {
  const fmt = fmtFor(v, days || v?.goal?.type === 'streak' ? 'streak' : 'reach')
  const rows = (ranked || []).map((r, i) => {
    const cur = Number(r.current)
    const known = r.current != null && Number.isFinite(cur)
    return {
      id: r.id || r.did || String(i),
      did: r.did || null,
      name: r.you ? 'You' : r.name || 'A member',
      named: !!r.name,
      value: known ? fmt(cur) : '',
      you: !!r.you,
      href: r.you || !r.did || !hrefFor ? undefined : hrefFor(r.did, r),
    }
  })
  const you = rows.filter((r) => r.you)
  const others = rows
    .filter((r) => !r.you)
    .sort((a, b) => (a.named === b.named ? a.name.localeCompare(b.name) || String(a.id).localeCompare(String(b.id)) : a.named ? -1 : 1))
  return [...you, ...others].map(({ named, ...r }) => r)
}

/* ==========================================================================
   A record of yours in a space this session can't write (trackerStore's
   `held`)
   ========================================================================== */

// The refusals that close a group to you (constants/spaces.js#CLOSED_SPACE_CODES):
// a write there would reach nobody, so the store writes nothing
// (spaceStore#isSpaceClosed). Any other held code (this sign-in or your host
// doesn't cover spaces now: 'env-off', 'not-granted', 'refused', 'pds',
// 'scope'; a group's server this app can't read: 'unsupported') keeps what
// you change in the outbox until it can go.
const CLOSED_HELD = CLOSED_SPACE_CODES

/**
 * What a record's `held` code means for what a screen offers: 'closed' (its
 * group is closed to you: nothing here can be logged or changed), 'stale'
 * (it shows as this device last had it: it may be out of date, and what you
 * change waits to sync), or null (not held: read this session, or not in a
 * space).
 */
export function heldKind(code) {
  if (!code) return null
  return CLOSED_HELD.has(code) ? 'closed' : 'stale'
}

/**
 * The one line on a tracker's page (and in the log sheet) when its group is
 * closed to you, by the code, which also stands beside the controls that
 * would write ("The group it’s in is switched off, so you can’t log to it or
 * edit it."). Deleting it still works (it tidies your own copy), and so does
 * Stop on a clock already running (the foot says so beside it:
 * CLOSED_STOP_WORDS), so the line names only what is held. Only a group is
 * ever closed (spaceStore#isSpaceClosed): your own private space never is.
 */
export function closedTrackerWords(code) {
  const tail = 'so you can’t log to it or edit it.'
  switch (code) {
    case 'not-member':
      return `The group it’s in isn’t open to you any more, ${tail}`
    case 'closed-to-members':
      return `${APP_NAME} isn’t open to its group’s members right now, ${tail}`
    case 'deleted':
      return `The group it was in was deleted, ${tail}`
    case 'deactivated':
      return `The group it’s in is switched off, ${tail}`
    default:
      return `The group it’s in can’t be opened here, ${tail}`
  }
}

/** Beside a live Stop on a clock that was running when its group closed (the lock line says the rest). */
export const CLOSED_STOP_WORDS = 'Stop still works, and keeps the session on this device.'

/**
 * A held record's few words in a list row (Trackers): its group closed to
 * you ("Its group was deleted"), or 'May be out of date'; '' when it isn't
 * held.
 */
export function heldRowWords(code) {
  const kind = heldKind(code)
  if (kind === 'stale') return 'May be out of date'
  if (kind !== 'closed') return ''
  if (code === 'not-member' || code === 'closed-to-members') return 'Its group isn’t open to you'
  if (code === 'deleted') return 'Its group was deleted'
  if (code === 'deactivated') return 'Its group is switched off'
  return 'Its group can’t be opened here'
}

// The space a record is in (as trackerStore#spaceOf has it, without the store).
const spaceOfRecord = (r) => r?.space || spaceOfUri(r?.uri) || null

// Only a group is ever closed to you (spaceStore#closedCodeOf reads groups
// alone, as the store's refusal does): a closed code on anything else is
// read as nothing, so a screen never locks what the store would still write.
const closedHere = (tracker) => heldKind(tracker?.held || null) === 'closed' && !!groupKindOf(spaceOfRecord(tracker))

/**
 * A tracker of yours whose group is closed to you, for the screens that
 * would write to it: `{ code, line }` (the one line, closedTrackerWords), or
 * null when it can be written (not held, or held only until it can sync).
 */
export function closedLockOf(tracker) {
  if (!closedHere(tracker)) return null
  return { code: tracker.held, line: closedTrackerWords(tracker.held) }
}

/** More's line beside Duplicate on a tracker in a group a group host's admins opened to anyone (copyLockOf): groups.js#newTrackerGroupWords' copy form. */
export const OPEN_GROUP_COPY = newTrackerGroupWords({ open: true }, { copy: true })

/**
 * Why More's Duplicate makes no copy of a tracker of yours: `{ code, line }`,
 * or null when it can. A copy stays where its tracker is (the leak rule,
 * trackerStore#copyTracker), so none is made in a group closed to you
 * (closedLockOf, which wins), nor in a group host's group whose admins
 * opened it to anyone (`group`: spaceStore's row for its space,
 * groupRowFor, `open`; code 'open'), which is never offered as a place for
 * new data: spaceStore#writableGroups keeps private ones only, and so New
 * tracker's Which space never lists it. Nor in any other group host's group
 * the caller says writableGroups doesn't offer (`writable` false), which
 * trackerStore#createTracker refuses: the code and the line are
 * groups.js#newTrackerGroupCode's and the copy form of its toast's words
 * (newTrackerGroupWords, over `gate` and `covered`:
 * spaceStore#groupOfferWhy), as joinCopyLockOf does. Without `writable` a
 * group whose row isn't known yet holds nothing here.
 */
export function copyLockOf(tracker, group = null, { writable = true, gate = null, covered = true } = {}) {
  const closed = closedLockOf(tracker)
  if (closed) return closed
  const space = spaceOfRecord(tracker)
  if (groupKindOf(space) !== 'hosted') return null
  const row = group?.kind === 'hosted' && (!group.uri || group.uri === space) ? group : null
  if (row?.open) return { code: 'open', line: OPEN_GROUP_COPY }
  if (writable !== false) return null
  return { code: newTrackerGroupCode(row, { gate, covered }), line: newTrackerGroupWords(row, { gate, covered, copy: true }) }
}

/**
 * Why the join sheet offers no "A new tracker for this": `{ code, line }`,
 * or null when it may make one. joinChallengeByClone makes the copy in the
 * challenge's group, so none is offered in a group closed to you
 * (`closed`: spaceStore#isSpaceClosed's code, closedGroupWords), nor in a
 * group host's group that isn't one you can put new data in (`writable`
 * false: not in spaceStore#writableGroups), which trackerStore#createTracker
 * refuses, in its toast's words (groups.js#newTrackerGroupWords over
 * `group`, groupRowFor, and `gate` and `covered`, spaceStore#groupOfferWhy):
 * one its admins opened to anyone ('open'), one that hasn't added this app
 * ('not-added'), where private spaces don't work here ('spaces-off'), where
 * this sign-in doesn't cover its type ('not-covered'), one whose row doesn't
 * say yet that it is private ('unknown': it may turn out open). A public
 * challenge, a group this app made and your own space are never held here
 * (short of closed): the store takes a copy there.
 */
export function joinCopyLockOf(challenge, { group = null, writable = false, closed = null, gate = null, covered = true } = {}) {
  const space = spaceOfUri(challenge?.uri)
  if (!space) return null
  if (closed && CLOSED_SPACE_CODES.has(closed) && groupKindOf(space)) return { code: closed, line: closedGroupWords(closed) }
  if (groupKindOf(space) !== 'hosted' || writable) return null
  const row = group && (!group.uri || group.uri === space) ? group : null
  return { code: newTrackerGroupCode(row, { gate, covered }), line: newTrackerGroupWords(row, { gate, covered }) }
}

/** The join sheet's line when none of your trackers can count for a challenge there and no new one can be made (joinCopyLockOf held). */
export const JOIN_NONE_IN_GROUP = 'None of your trackers in the group can count for it.'

/** A held tracker's few words in a list row (heldRowWords); '' when it isn't held, or carries a closed code outside a group. */
export function heldRowOf(tracker) {
  const code = tracker?.held || null
  if (heldKind(code) === 'closed' && !closedHere(tracker)) return ''
  return heldRowWords(code)
}

/**
 * Private spaces' line when the store still shows trackers from spaces it
 * can't read now (held 'stale': under a definite no from the spaces check):
 * how many, where, and that they show as this device last had them. ''
 * for none. `personal`: how many are in your own private space; `groups`:
 * how many are in groups.
 */
export function heldSpacesLine({ personal = 0, groups = 0 } = {}) {
  const p = Math.max(0, Math.trunc(Number(personal) || 0))
  const g = Math.max(0, Math.trunc(Number(groups) || 0))
  const n = p + g
  if (!n) return ''
  const where = p && g ? 'in your private space and in groups' : p ? 'in your private space' : 'in groups'
  return n === 1 ? `Your tracker ${where} shows as this device last had it.` : `Your ${n} trackers ${where} show as this device last had them.`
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
 * 'missing' (read, not there), 'partial' (the owner's server didn't answer,
 * or the read was cut short),
 * 'error'; or a refusal's own code (constants/spaces.js#REFUSAL_CODES):
 * 'not-member', 'closed-to-members', 'deleted', 'deactivated', 'scope',
 * 'app-refused', 'version', 'unknown-host'. `group`: the group's kind when
 * it is in one (spaceUri.js#groupKindOf's 'own' or 'hosted'), which is never
 * called a space (groups.js#spacePlace): one this app made "a private
 * group", an Open Social group "a group" (its admins decide who reads it),
 * and a group of a kind not given (true) "a group", true of both;
 * `own` true: one of your own, in your private space.
 */
export function remoteSpaceWhy(reason, { group = null, own = false } = {}) {
  const place = group === 'own' ? 'a private group' : group ? 'a group' : own ? 'your private space' : 'a private space'
  switch (reason) {
    case 'unsupported':
      return `It’s kept in ${place}, and private spaces aren’t available on this account.`
    case 'personal':
      return 'It’s kept in someone’s own private space, which only they can open.'
    case 'offline':
      return `It’s kept in ${place}. Opening it needs a connection.`
    case 'refused':
    case 'not-member':
      return `It’s kept in ${place}, and only its members can open it. This account isn’t one of them.`
    case 'closed-to-members':
      return `It’s kept in a group, and ${APP_NAME} isn’t open to its members right now.`
    case 'deleted':
      return 'It was kept in a group that was deleted.'
    case 'deactivated':
      return 'It’s kept in a group that is switched off right now.'
    case 'scope':
      return `It’s kept in ${place}. Sign out and back in to open it.`
    case 'app-refused':
      return `It’s kept in ${place} that doesn’t let ${APP_NAME} open it.`
    case 'version':
      return `It’s kept in ${place} on a server ${APP_NAME} can’t read yet.`
    case 'unknown-host':
      return `It’s kept in a group on a server ${APP_NAME} doesn’t know.`
    case 'signin':
      return `It’s kept in ${place}. Sign in again to open it.`
    case 'signedout':
      return `It’s kept in ${place}, which only its members can open once signed in.`
    case 'missing':
      return group ? 'It isn’t in the group any more. Its owner may have deleted it.' : 'It isn’t in the private space any more. Its owner may have deleted it.'
    case 'partial':
      // useSpaceRecord's partial read: its owner's server didn't answer, or
      // the read was cut short (truncated). True of both.
      return `It’s kept in ${place}, and not all of it could be read. Try again later.`
    default:
      return `It’s kept in ${place}, and it couldn’t be read just now. Try again later.`
  }
}

/**
 * A record in a space this session doesn't read at all, by why: private
 * spaces don't work on this account (`gate`, spaceGate's result, off), or
 * this sign-in doesn't cover the space's type (`covered` false). Its page
 * says it can't be opened here, never that it is gone or that you should
 * open a group you can't read (architecture rule 9: what wasn't read proves
 * nothing); a sign-in that doesn't cover them yet ('not-granted', 'scope')
 * says to sign out and back in. `{ title, line, recheck? }`, or null when nothing stops the read
 * (`gate` ready or still checking, and the type covered). `what` names the
 * record ('tracker', 'challenge'); `group` the group's kind when it is in
 * one (groupKindOf's 'own' or 'hosted'; never called a space, and worded
 * by kind as remoteSpaceWhy does). Where the check had no answer it isn't a no:
 * it says so, with Check again (`recheck`), as a group's page does.
 */
export function unreadSpaceWords(what = 'record', { gate = null, covered = true, group = null, own = false } = {}) {
  if (gate && gate.state === 'off') {
    if (gate.reason == null) return { title: group ? 'Couldn’t check whether groups work here' : 'Couldn’t check whether private spaces work here', line: gate.line, recheck: true }
    // A sign-in that doesn't cover them yet ('not-granted', 'scope'): a new
    // one opens it, so it says that, never that spaces aren't available.
    const signIn = gate.reason === 'not-granted' || gate.reason === 'scope'
    return { title: `This ${what} can’t be opened here`, line: remoteSpaceWhy(signIn ? 'scope' : 'unsupported', { group, own }) }
  }
  if (covered === false) return { title: `This ${what} can’t be opened here`, line: remoteSpaceWhy('scope', { group, own }) }
  return null
}

/**
 * One of your own trackers at its link, not in the store after a whole
 * load (utils/trackerPage.js#missingState 'gone'), when its link names a
 * space: 'wait' while this account's spaces are still being checked (the
 * load may not have read them yet), unreadSpaceWords' answer when this
 * session reads no space or not that space's type (`covered`:
 * spaceStore#spaceTypeCovered of its type), else null (it was read: gone
 * is gone). `sp` is spaceStore's state. `listed` is whether the space is
 * one the store reads your records from (spaceStore#allSpaceUris): one
 * that isn't, while the listing of your spaces didn't come back whole
 * (`ownListing` for a group; the listing's `error` for your private
 * space), wasn't read either, so it waits while that listing is out and
 * otherwise says it didn't load (`why` 'failed', with Try again: `retry`,
 * list them again) or, offline, that it needs a connection (`why`
 * 'offline'), never gone. Once a whole listing leaves it out, gone is gone.
 */
export function ownSpaceRecordState(uri, sp = {}, { online = true, covered = true, listed = true, what = 'tracker' } = {}) {
  const space = spaceOfUri(uri)
  if (!space) return null
  const gate = spaceGate(sp, { online })
  if (gate.state === 'checking') return 'wait'
  const group = groupKindOf(space)
  const unread = unreadSpaceWords(what, { gate, covered, group, own: true })
  if (unread || listed !== false) return unread
  // Not listed yet this session ('idle': a cached answer before its refresh).
  if (sp.ownListing === 'loading' || sp.ownListing === 'idle' || sp.ownListing == null) return 'wait'
  const whole = group ? sp.ownListing === 'ready' : !sp.error
  if (whole) return null
  if (online === false) return { why: 'offline', title: `This ${what} needs a connection`, line: remoteSpaceWhy('offline', { group, own: true }) }
  return { why: 'failed', title: `This ${what} didn’t load`, line: remoteSpaceWhy('error', { group, own: true }), retry: true }
}

/**
 * A check-in (an entry's page, screens/friends/Activity) whose read came
 * back without it but not as an answer that it is gone (useActivityItem's
 * `failed`): `{ why, title, line }` for MissingRecord. Offline it waits for
 * the connection. In a group, a listing of the owner's records there that
 * stopped short of it for good (`cut`: they hold more there than one read
 * brings back, spaceService#readCutShort) says so, since reading again
 * brings the same; its Try again stays. In a space, on an account where
 * private spaces don't work (`refused` 'unsupported', useActivityItem's,
 * worded by `gate`, spaceGate's result, when it says why), it can't be
 * opened here: plain words ('unread'), no Try again; where the spaces check
 * itself had no answer (`gate` off with no reason) it says so, with Try
 * again (the hook checks again). Another refusal the read named
 * (`refused`, a code remoteSpaceWhy words) says why, with Try again; never
 * that the owner's server didn't answer. `group`: the group's kind when it
 * is in one (groupKindOf's), never called a space and worded by kind as
 * remoteSpaceWhy does. Anything else is no answer, with Try again.
 */
export function activityFailWords({ offline = false, cut = false, refused = null, gate = null, group = null } = {}) {
  if (offline) return { why: 'offline', title: 'This check-in needs a connection', line: 'It opens once you’re back online.' }
  if (refused === 'unsupported' || (gate && gate.state === 'off')) {
    const w = unreadSpaceWords('check-in', { gate: gate?.state === 'off' ? gate : null, group })
    if (w?.recheck) return { why: 'failed', title: w.title, line: w.line }
    return { why: 'unread', title: w?.title || 'This check-in can’t be opened here', line: w?.line || remoteSpaceWhy('unsupported', { group }) }
  }
  if (refused) return { why: 'failed', title: 'This check-in can’t be opened here', line: remoteSpaceWhy(refused, { group }) }
  if (cut) return { why: 'failed', title: 'This check-in can’t be opened here', line: `Its owner has more in this group than ${APP_NAME} can read at once.` }
  return { why: 'failed', title: 'This check-in didn’t load', line: 'Its owner’s server didn’t answer. Try again in a moment.' }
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
