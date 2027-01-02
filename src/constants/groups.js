// Atmosphere Groups (atmospheregroups.org): a group is an account of its own
// on a group host, with permissioned spaces under it, so it keeps its name,
// members and roles in every app that supports the spec. These are the spec's
// names (org.atgrp.*, the commit docs/GROUPS.md cites), the app's tracker space
// inside a group, and the words the screens use.
//
// A host may serve its own versions under other names (the reference host at
// opensocial.fyi publishes fyi.opensocial.*): this app speaks only org.atgrp.*.
//
// Read docs/GROUPS.md before changing anything here.

import { SPACE_TYPES } from './spaces.js'

export const ATGRP = {
  // space types
  meta: 'org.atgrp.meta',
  members: 'org.atgrp.members',
  inbox: 'org.atgrp.inbox',
  // records
  about: 'org.atgrp.about',
  config: 'org.atgrp.config',
  rule: 'org.atgrp.rule',
  labeler: 'org.atgrp.labeler',
  space: 'org.atgrp.space',
  role: 'org.atgrp.role',
  membership: 'org.atgrp.membership',
  confirmation: 'org.atgrp.confirmation',
  invite: 'org.atgrp.invite',
  declaration: 'org.atgrp.declaration',
  // the space policy a group host implements
  policy: 'org.atgrp.policy',
  // methods
  requestJoin: 'org.atgrp.requestJoin',
  cancelJoinRequest: 'org.atgrp.cancelJoinRequest',
  leaveGroup: 'org.atgrp.leaveGroup',
  listJoinRequests: 'org.atgrp.listJoinRequests',
  denyJoinRequest: 'org.atgrp.denyJoinRequest',
  // group-host's own (org.atgrp.internal.*, outside the spec, may change)
  createGroup: 'org.atgrp.internal.createGroup',
  getJoinRequest: 'org.atgrp.internal.getJoinRequest',
  getGroup: 'org.atgrp.internal.getGroup',
  listInvites: 'org.atgrp.internal.listInvites',
  declineInvite: 'org.atgrp.internal.declineInvite',
  deleteGroup: 'org.atgrp.internal.deleteGroup',
  getActorInvites: 'org.atgrp.internal.getActorInvites',
}

export const LABEL_RECORD = 'com.atproto.label.record'
export const POLICY_RECORD = 'com.atproto.space.policy'

// The spec's permission sets, as a role's permissions name them.
export const PERMISSION_SETS = {
  admin: 'include:org.atgrp.authManageAdmin',
  basic: 'include:org.atgrp.authManageBasic',
  members: 'include:org.atgrp.authManageMembers',
  moderate: 'include:org.atgrp.authModerate',
}

// The roles hosts make by default (spec §7); apps may lean on them as a baseline.
export const ADMIN_ROLE = 'admin'
export const MEMBER_ROLE = 'member'

// The app's space inside a group: the same space type a friends group uses,
// under the group's DID, with an org.atgrp.policy granting the member role
// read and write (so members' trackers, entries and challenges sync to each
// other). Found through the group's space index.
export const TRACKER_SPACE_TYPE = SPACE_TYPES.group

export const JOIN_POLICIES = ['open', 'approval', 'invite']

// A role id, and the address New group asks for (one label under the host's
// handle domain).
export const ROLE_ID_RE = /^[a-z-]{3,64}$/
export const ADDRESS_RE = /^[a-z0-9]([a-z0-9-]{1,61}[a-z0-9])?$/

export const GROUP_NAME_MAX = 64 // org.atgrp.about#displayName maxGraphemes
export const GROUP_DESCRIPTION_MAX = 2000
export const JOIN_MESSAGE_MAX = 2000

// The words. A group's own account is what the person chooses for; the
// space words (SPACE_COPY.notEncrypted) still go beside every group surface.
export const GROUP_COPY = {
  // New group's two kinds (D-84): a group is an Atmosphere Group; a circle is
  // the code's "private group", a space on your account (utils/groupKind.js).
  kindAsk: 'What are you making?',
  kindGroup: 'A group',
  kindGroupSub: 'Has its own name, members and roles. Other apps that support Atmosphere Groups show it too.',
  kindPrivate: 'A circle',
  kindPrivateSub: 'Just the people you add. Other group apps don’t show it.',
  joinPolicy: {
    open: { label: 'Anyone can join', short: 'Open to join' },
    approval: { label: 'People ask, and an admin lets them in', short: 'Ask to join' },
    invite: { label: 'Only people it invites', short: 'Invite only' },
  },
  beta: 'Atmosphere Groups is still in beta, and parts of it may change.',
}
