// atproto Spaces (permissioned data, proposal 0016) — the app's two space types
// and the vocabulary around them. Mirrors lexicons/to.atpota.tracker.{personal,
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

// ---- simplespace policy objects ----
// `com.atproto.simplespace` is the space-management implementation every PDS
// must support. Policies are open unions, so each value is a $type'd object.
export const POLICY = {
  public: { $type: 'com.atproto.simplespace.defs#publicPolicy' },
  memberList: { $type: 'com.atproto.simplespace.defs#memberListPolicy' },
  managingApp: (managingApp) => ({ $type: 'com.atproto.simplespace.defs#managingAppPolicy', managingApp }),
}
export const APP_ACCESS = {
  open: { $type: 'com.atproto.simplespace.defs#open' },
  allowList: (allowed) => ({ $type: 'com.atproto.simplespace.defs#allowList', allowed }),
}

/** The readable name of a policy object, for the spec/settings rows. */
export function policyLabel(policy) {
  const t = policy?.$type || ''
  if (t.endsWith('#publicPolicy')) return 'Anyone'
  if (t.endsWith('#memberListPolicy')) return 'Members only'
  if (t.endsWith('#managingAppPolicy')) return 'App-decided'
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
  alpha:
    'Spaces are alpha software on the AT Protocol side. Treat anything you put in one as testable, not durable.',
  unsupported:
    'Your PDS doesn’t serve spaces yet. Everything still works on the public network; this turns on by itself once your host ships support.',
}
