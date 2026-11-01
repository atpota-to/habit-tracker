// atproto Spaces (permissioned data, proposal 0016; the October 29 2026
// alpha): the app's three space types and the vocabulary around them.
// Mirrors lexicons/to.atpota.tracker.{personal,group,hostedGroup}.json; those
// declarations are the source of truth and this file is the in-app copy of
// them, the way TRACKER_COLLECTIONS mirrors the record lexicons
// (scripts/check-spaces.mjs asserts the two agree, byte for byte).
//
//   personal     skey 'self'   only you              you made it here
//   group        skey a TID    the people its owner  you, or whoever made it,
//                              adds                  here
//   hostedGroup  skey 'self'   whoever the group's   a group on a group host
//                              admins choose         (Open Social), its own DID
//
// Read docs/SPACES.md before changing anything here.

import { APP_NAME } from './app.js'
import { NS, TRACKER_COLLECTIONS } from '../services/trackerService.js'

export const SPACE_TYPES = {
  personal: `${NS}.personal`,
  group: `${NS}.group`,
  hostedGroup: `${NS}.hostedGroup`,
}

// The two kinds of group: one this app made (its authority is the person who
// made it) and one an Open Social group added (its authority is the group).
export const GROUP_SPACE_TYPES = [SPACE_TYPES.group, SPACE_TYPES.hostedGroup]

/** Is this a group's space type (either kind)? */
export function isGroupSpaceType(type) {
  return GROUP_SPACE_TYPES.includes(type)
}

/** Is this one of this app's three space types? */
export function isAppSpaceType(type) {
  return type === SPACE_TYPES.personal || isGroupSpaceType(type)
}

// The personal space is a singleton per account, like `preferences`/`progress`;
// a group host's space for this app is one per group.
export const PERSONAL_SKEY = 'self'
export const HOSTED_SKEY = 'self'

// The member list a group's owner publishes (POLICY.group's publishMembers):
// one record per member in the authority's own repo in the space, rkey = the
// member's DID (utils/spaceUri.js#recordKeyToDid). Only the PDS writes it.
export const MEMBER_COLLECTION = 'com.atproto.memberspace.member'

// What a group of either kind holds.
const GROUP_COLLECTIONS = [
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
]

// Kept byte-identical to each lexicon's `collections`. A bare `space:<type>`
// OAuth grant is given the declaration's collections when the token is
// issued, so a collection missing there is one the app cannot write into
// that space.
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
  ],
  // Only an app-made group has a membership record: joining one is a write of
  // your own (state/spaceStore.js#joinGroup); a hosted group's members are
  // the group host's to say.
  [SPACE_TYPES.group]: [...GROUP_COLLECTIONS, TRACKER_COLLECTIONS.membership],
  [SPACE_TYPES.hostedGroup]: [...GROUP_COLLECTIONS],
}

/** Can this collection be written into a space of this type? */
export function spaceAcceptsCollection(spaceType, collection) {
  return (SPACE_COLLECTIONS[spaceType] || []).includes(collection)
}

// ---- policies (com.atproto.space.createSpace's `policy`, an open union) ----
// The authority of a space can always read and write it, so neither policy
// lists its owner. A group publishes its member list, so everyone in it can
// see who else is (getSpace and listMembers are the owner's alone).
export const POLICY = {
  personal: { $type: 'com.atproto.personalspace.policy' },
  group: { $type: 'com.atproto.memberspace.policy', publishMembers: true },
}

// The refusal codes the backend gives for a space read or a group host call
// (backend/lib/spaces.js, lib/groupHost.js; docs/SPACES.md), never the
// host's own words. Only the first three mean the group is gone for you; the
// rest are "can't reach it now".
export const REFUSAL_CODES = ['not-member', 'deleted', 'deactivated', 'unsupported', 'scope', 'app-refused', 'version', 'unknown-host']
export const GONE_REFUSALS = new Set(['not-member', 'deleted', 'deactivated'])

// The refusals that close a group to you: a write there reaches nobody (the
// alpha takes it on your PDS and the group's authority drops it), so the
// store writes nothing and a screen offers no log or change. 'scope' and
// 'unsupported' are about this sign-in or your host, not the group: a write
// then waits in the outbox, not lost. 'closed-to-members' is the client's own
// code (a host that lists you but refused the read), not one the backend
// sends. One list for spaceStore#isSpaceClosed and spacesView#heldKind.
export const CLOSED_SPACE_CODES = new Set(['not-member', 'closed-to-members', 'deleted', 'deactivated', 'unknown-host', 'app-refused', 'version'])

// The group host the copy names when the backend doesn't say (its
// GROUP_HOSTS default).
export const GROUP_HOST_DEFAULT = 'opensocial.fyi'

// User-facing copy. The honesty rule from CLAUDE.md applies doubly here: a space
// is an access perimeter, NOT encryption. Every one of these strings has to be
// true of a system where the PDS and any authorized app read the data in clear.
// One privacy note per screen: where a group is shown or picked as a place
// for data, the lead for its kind, then `notEncrypted`.
export const SPACE_COPY = {
  // The one sentence that must appear wherever "private" is offered (D-8).
  notEncrypted:
    'A space limits who can ask for the data. It isn’t encrypted: the server that hosts your account, and any app you sign in to, can still read it.',
  alpha:
    'Spaces are alpha software on the AT Protocol side. Treat anything you put in one as testable, not durable.',
  // A group this app made: its lead in the privacy note.
  ownGroupLead: 'Whoever made this group decides who’s in it, and anyone in it can read everything here, through any app they use.',
  // An Open Social group's space for this app: its lead in the privacy note.
  hostedLead: 'The group’s host keeps a copy, and the group’s admins decide who can read it. They can open it to anyone.',
  // Beside Look them up: what turning the lookup on tells the host
  // (utils/spacesView.js#hostedLookUpWords names another host).
  hostedLookUp: `This asks ${GROUP_HOST_DEFAULT} which groups you’re in.`,
  // In place of hostedLead once its admins have opened it (readableBy public).
  hostedOpen: `Anyone can read this group’s ${APP_NAME} data.`,
  // Beside Copy invite link, after adding people to a group you made.
  inviteSend: 'Adding someone doesn’t tell them. Send them the link privately.',
  // A group link that isn't one of yours, before anything is read.
  openUnknown: 'Opening it tells whoever runs the group who you are.',
}
