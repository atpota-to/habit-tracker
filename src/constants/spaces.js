// atproto Spaces (permissioned data, proposal 0016) — the app's two space types
// and the vocabulary around them. Mirrors lexicons/app.ethogram.{personal,
// group}.json; those declarations are the source of truth and this file is the
// in-app copy of them, the way TRACKER_COLLECTIONS mirrors the record lexicons.
//
// Read docs/SPACES.md before changing anything here.

import { NS, TRACKER_COLLECTIONS } from '../services/trackerService.js'

export const SPACE_TYPES = {
  personal: `${NS}.personal`,
  group: `${NS}.group`,
}

// The personal space is a singleton per account, like `preferences`/`progress`.
export const PERSONAL_SKEY = 'self'

// Kept byte-identical to each lexicon's `collections`. The OAuth `space:` grant
// defaults to this set, so a collection missing here is a collection the app
// cannot write into that space.
export const SPACE_COLLECTIONS = {
  [SPACE_TYPES.personal]: [
    TRACKER_COLLECTIONS.number,
    TRACKER_COLLECTIONS.time,
    TRACKER_COLLECTIONS.list,
    TRACKER_COLLECTIONS.dataset,
    TRACKER_COLLECTIONS.game,
    TRACKER_COLLECTIONS.project,
    TRACKER_COLLECTIONS.entry,
    TRACKER_COLLECTIONS.folder,
    // The private parts of public dataset rows (D-26, P8.3). Personal only:
    // a group space never holds one.
    TRACKER_COLLECTIONS.entryPart,
    // The private parts of areas (D-27, P8.4): a public folder's whole order
    // when it holds trackers kept here. Personal only, like entryPart.
    TRACKER_COLLECTIONS.folderPart,
    // D-49: private check-ins and their occurrences, the clock of a tracker
    // kept here, boards and their charts, and the private settings. Personal
    // only. Each is written here only once the sign-in's grant lists it
    // (state/spaceStore.js#personalKeeps).
    TRACKER_COLLECTIONS.checkins,
    TRACKER_COLLECTIONS.checkin,
    TRACKER_COLLECTIONS.timer,
    TRACKER_COLLECTIONS.dashboard,
    TRACKER_COLLECTIONS.dashboardWidget,
    TRACKER_COLLECTIONS.privateSettings,
  ],
  [SPACE_TYPES.group]: [
    TRACKER_COLLECTIONS.challenge,
    TRACKER_COLLECTIONS.challengeParticipant,
    TRACKER_COLLECTIONS.number,
    TRACKER_COLLECTIONS.time,
    TRACKER_COLLECTIONS.list,
    TRACKER_COLLECTIONS.dataset,
    TRACKER_COLLECTIONS.game,
    TRACKER_COLLECTIONS.project,
    TRACKER_COLLECTIONS.entry,
    TRACKER_COLLECTIONS.folder,
    TRACKER_COLLECTIONS.comment,
  ],
}

/** Can this collection be written into a space of this type? */
export function spaceAcceptsCollection(spaceType, collection) {
  return (SPACE_COLLECTIONS[spaceType] || []).includes(collection)
}

// ---- space policies ----
// A space's policy decides who may read it and whose writes it tracks. Every
// PDS supports the three baseline policies (proposal 0016, "Baseline
// policies"); a group host adds its own, `org.atgrp.policy` (see
// constants/groups.js). Policies are an open union, so each is a $type'd object.
//
// The personal space is `personalspace`: only you, through the apps you
// authorize. A friends group anchored on your account is a `memberspace` that
// publishes its policy and member list into the space, so members (not just
// the authority) can see who is in it.
export const POLICY_TYPES = {
  personal: 'com.atproto.personalspace.policy',
  member: 'com.atproto.memberspace.policy',
  managed: 'com.atproto.managedspace.policy',
}
export const POLICY = {
  personal: () => ({ $type: POLICY_TYPES.personal }),
  member: ({ publicRead = false, publicWrite = false, allowedApps, publishPolicy = true, publishMembers = true } = {}) => ({
    $type: POLICY_TYPES.member,
    publicRead,
    publicWrite,
    ...(Array.isArray(allowedApps) && allowedApps.length ? { allowedApps } : {}),
    publishPolicy,
    publishMembers,
  }),
  managed: (managingApp, { publishPolicy = false } = {}) => ({ $type: POLICY_TYPES.managed, managingApp, publishPolicy }),
}

// Records a space host publishes into the authority's own repo in the space
// when its policy says so. Only authoritative in the authority's repo.
export const PUBLISHED = {
  policy: 'com.atproto.space.policy',
  member: 'com.atproto.memberspace.member',
}

/** The readable name of a policy object, for the spec/settings rows. */
export function policyLabel(policy) {
  const t = policy?.$type || ''
  if (t === POLICY_TYPES.personal) return 'Only you'
  if (t === POLICY_TYPES.member) return policy.publicRead ? 'Anyone' : 'Members only'
  if (t === POLICY_TYPES.managed) return 'App-decided'
  if (t === 'org.atgrp.policy') return policy.publicRead ? 'Anyone' : 'By role'
  return 'Unknown'
}

// ---- where a tracker lives ----
// The default is and stays the public network. A tracker's destination is fixed
// at create: moving one would rewrite its own at:// URI and every URI that
// references it (folder members, widgets, challenge templates, milestone links).
export const DESTINATION = {
  public: 'public',
  personal: 'personal',
  group: 'group',
}

// User-facing copy. The honesty rule from CLAUDE.md applies doubly here: a space
// is an access perimeter, NOT encryption. Every one of these strings has to be
// true of a system where the PDS and any authorized app read the data in clear.
export const SPACE_COPY = {
  publicLabel: 'Public network',
  publicSub: 'Saved to your public repo. On the firehose, like a Bluesky post.',
  personalLabel: 'Private space',
  personalSub: 'Saved to a permissioned repo on your PDS. Off the firehose.',
  groupLabel: 'Group space',
  groupSub: 'Only members of the group can read it.',
  // The one sentence that must appear wherever "private" is offered.
  notEncrypted:
    'A space limits who can ask for the data. It isn’t encrypted: the server that hosts your account, and any app you sign in to, can still read it.',
  beta: 'Spaces are new across the Atmosphere and may still change.',
  unsupported:
    'Your PDS doesn’t serve spaces yet. Everything still works on the public network; this turns on by itself once your host ships support.',
}
