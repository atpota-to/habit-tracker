// Atmosphere Groups client (docs/GROUPS.md). Two ways in, never mixed:
//
//   - As the PERSON: their inbox, their confirmation in a group's members
//     space (both through the ordinary BFF agent, `com.atproto.space.*` at
//     their own PDS), reads of a group's spaces (the backend's credentialed
//     /spaces/read: spaceService#readAcrossMembers), and the calls a person
//     makes of a group's host about their own place in it (requestJoin,
//     leaveGroup, …: the backend has their PDS sign and forward them).
//   - As the GROUP: everything a group account writes (its profile, join
//     policy, memberships, invites, the tracker space), through this person's
//     own session for the group (`oauthClient.asGroup`), which the host
//     narrowed to their roles when they approved it.
//
// Pure shapes live in utils/atgroups.js. Everything here is NET: it throws on
// failure and the store says what happened.

import { ATGRP, TRACKER_SPACE_TYPE } from '../constants/groups.js'
import { POLICY } from '../constants/spaces.js'
import { generateTid } from '../utils/tid.js'
import { AVATAR, prepareImage } from '../utils/images.js'
import { parseSpaceUri } from '../utils/spaceUri.js'
import {
  aboutRecord,
  buildRoster,
  roleRecord,
  ruleRecord,
  configRecord,
  confirmationRecord,
  inboxOf,
  inviteRecord,
  invitesFrom,
  membersSpaceOf,
  membershipRecord,
  metaSpaceOf,
  profileOf,
  trackerSpacePolicy,
} from '../utils/atgroups.js'
import { listSpaces, readAcrossMembers } from './spaceService.js'

/** Does this deployment, and this sign-in, take part in groups? */
export function groupsCapable(oauthClient) {
  const c = oauthClient?.capabilities || {}
  return c.spaces === true && c.groups === true
}

/** Does this sign-in hold the member-side grants? (One made before groups were on doesn't.) */
export function groupGrantHeld(oauthClient) {
  return oauthClient?.capabilities?.groupGrant !== false
}

// ---- as the person ----

/** The groups you're in: every group whose members space holds your repo (your confirmation). */
export async function myGroupDids(agent) {
  const spaces = await listSpaces(agent, { type: ATGRP.members })
  return [...new Set(spaces.map((s) => parseSpaceUri(s)?.authority).filter(Boolean))]
}

/**
 * Your inbox, where groups write their invites: a space of your own that any
 * group may write in (`publicWrite`) and only you read. Made once; a second
 * make answers SpaceAlreadyExists, which is the same thing.
 */
export async function ensureInbox(agent, did) {
  try {
    await agent.com.atproto.space.createSpace({ spaceType: ATGRP.inbox, skey: 'self', policy: POLICY.member({ publicWrite: true, publishPolicy: false, publishMembers: false }) })
    return inboxOf(did)
  } catch (e) {
    if (e?.code === 'SpaceAlreadyExists') return inboxOf(did)
    throw e
  }
}

/** The invites waiting in your inbox, each group's newest. */
export async function loadInvites(oauthClient, did, now = new Date()) {
  const out = await readAcrossMembers(oauthClient, inboxOf(did), [ATGRP.invite])
  return { invites: invitesFrom(out?.records || [], now), partial: !!out?.partial }
}

/**
 * What a group wrote in one of its spaces, from its own host alone. One that
 * didn't answer, or not for every collection, throws: its records with a hole
 * in them would read as a group with no name, nobody in it or no tracker space.
 */
async function ownRecords(oauthClient, groupDid, space, collections) {
  const out = await readAcrossMembers(oauthClient, space, collections, { dids: [groupDid] })
  if (out?.partial) throw new Error('The group’s host didn’t answer.')
  return out?.records || []
}

/** A group's profile, from its meta space: { about, config }. */
export async function loadProfile(oauthClient, groupDid) {
  return profileOf(await ownRecords(oauthClient, groupDid, metaSpaceOf(groupDid), [ATGRP.about, ATGRP.config]), groupDid)
}

// What a group writes in its members space.
const OWN_ROSTER = [ATGRP.role, ATGRP.membership, ATGRP.space, ATGRP.rule]

/**
 * What the group wrote in its members space (roles, memberships, the space
 * index, rules), from its own repo, and one person's confirmation from theirs:
 * two hosts, whatever the group's size. A group's repo read in part would be a
 * group with something missing, so that is a failed read.
 */
export async function loadRoster(oauthClient, groupDid, me) {
  const out = await readAcrossMembers(oauthClient, membersSpaceOf(groupDid), [...OWN_ROSTER, ATGRP.confirmation], { dids: [...new Set([groupDid, me].filter(Boolean))] })
  const failed = (out?.failures || []).find((f) => f.did === groupDid && f.collection !== ATGRP.confirmation)
  if (failed) throw new Error(failed.error || 'The group’s host didn’t answer.')
  return out
}

/** Every member's confirmation, each from their own repo: as many hosts as the group has members on. */
export async function loadConfirmations(oauthClient, groupDid) {
  return readAcrossMembers(oauthClient, membersSpaceOf(groupDid), [ATGRP.confirmation])
}

/**
 * The roster as the group's own repo has it, nobody's confirmation known: for
 * a write over a record in it. It asks one host, the group's.
 */
export async function loadOwnRoster(oauthClient, groupDid) {
  return buildRoster(await ownRecords(oauthClient, groupDid, membersSpaceOf(groupDid), OWN_ROSTER), groupDid)
}

/** Ask to join, or redeem an invite. Resolves the host's { status, request?, membership? }. */
export async function requestJoin(oauthClient, groupDid, { message, invite } = {}) {
  const m = String(message || '').trim()
  return oauthClient.groupRpc(ATGRP.requestJoin, { group: groupDid, input: { group: groupDid, ...(m ? { message: m } : {}), ...(invite ? { invite } : {}) } })
}

export async function cancelJoinRequest(oauthClient, groupDid) {
  return oauthClient.groupRpc(ATGRP.cancelJoinRequest, { group: groupDid, input: { group: groupDid } })
}

/**
 * Your request to join that's waiting, or null. group-host's own method
 * (org.atgrp.internal.getJoinRequest); a host without it, or any failure,
 * reads as "not known", never as "no request".
 */
export async function myJoinRequest(oauthClient, groupDid) {
  try {
    const out = await oauthClient.groupRpc(ATGRP.getJoinRequest, { group: groupDid, params: { group: groupDid } })
    return out?.request || out || null
  } catch (e) {
    if (e?.code === 'JoinRequestNotFound' || e?.status === 404) return null
    return undefined
  }
}

/** Your side of a membership: a confirmation in your own repo in the group's members space. */
export async function confirmMembership(agent, did, groupDid) {
  await agent.com.atproto.space.putRecord({ space: membersSpaceOf(groupDid), repo: did, collection: ATGRP.confirmation, rkey: 'self', record: confirmationRecord() })
}

export async function removeConfirmation(agent, did, groupDid) {
  await agent.com.atproto.space.deleteRecord({ space: membersSpaceOf(groupDid), repo: did, collection: ATGRP.confirmation, rkey: 'self' })
}

/** Leave: the host deletes your membership; then your confirmation goes (spec §5). */
export async function leaveGroup(oauthClient, agent, did, groupDid) {
  await oauthClient.groupRpc(ATGRP.leaveGroup, { group: groupDid, input: { group: groupDid } })
  await removeConfirmation(agent, did, groupDid).catch(() => {})
}

/**
 * Start a group on the app's group host, with you as its founder and first
 * admin. group-host's own method (org.atgrp.internal.createGroup): the spec's
 * way, OAuth with prompt=create, isn't one group-host takes. Resolves
 * { did, meta, members }.
 */
export async function createGroup(oauthClient, { handle, displayName, description, joinPolicy, metaPublicRead = true }) {
  return oauthClient.groupRpc(ATGRP.createGroup, {
    input: {
      handle,
      displayName,
      ...(description ? { description } : {}),
      ...(joinPolicy ? { joinPolicy } : {}),
      metaPublicRead,
    },
  })
}

// ---- as the group ----

const act = (oauthClient, groupDid, method, opts) => oauthClient.asGroup(groupDid, method, opts)

export function groupSession(oauthClient, groupDid) {
  return oauthClient.groupSession(groupDid)
}

export function signInAsGroup(oauthClient, groupDid, returnTo) {
  return oauthClient.groupSignIn(groupDid, returnTo)
}

export function signOutOfGroup(oauthClient, groupDid) {
  return oauthClient.groupSignOut(groupDid)
}

// A record is written whole. `others`, in these, is what the one it goes over
// holds that the app doesn't know, from the read just before
// (utils/atgroups.js, and groupStore's "over what someone else changed").

/** Write the group's about record: `prev` (aboutOf) with `patch` applied (its picture kept unless replaced). */
export async function saveAbout(oauthClient, groupDid, prev, patch) {
  const record = aboutRecord(prev, patch)
  await act(oauthClient, groupDid, 'com.atproto.space.putRecord', {
    input: { space: metaSpaceOf(groupDid), repo: groupDid, collection: ATGRP.about, rkey: 'self', record },
  })
  return record
}

export async function saveJoinPolicy(oauthClient, groupDid, joinPolicy, others = null) {
  const record = configRecord(joinPolicy, others)
  await act(oauthClient, groupDid, 'com.atproto.space.putRecord', {
    input: { space: metaSpaceOf(groupDid), repo: groupDid, collection: ATGRP.config, rkey: 'self', record },
  })
  return record
}

/** The requests waiting, newest first (the host's private list). */
export async function listJoinRequests(oauthClient, groupDid) {
  const out = []
  let cursor
  let pages = 0
  do {
    const page = await act(oauthClient, groupDid, ATGRP.listJoinRequests, { params: { limit: 100, ...(cursor ? { cursor } : {}) } })
    out.push(...(page?.requests || []))
    if (page?.cursor === cursor) break
    cursor = page?.cursor
  } while (cursor && ++pages < 5)
  return out
}

export async function denyJoinRequest(oauthClient, groupDid, member) {
  await act(oauthClient, groupDid, ATGRP.denyJoinRequest, { input: { member } })
}

/** Let someone in, or change their roles: the membership record, keyed by their DID. */
export async function putMembership(oauthClient, groupDid, member, roles, createdAt, others = null) {
  const record = membershipRecord(roles, createdAt || undefined, others)
  await act(oauthClient, groupDid, 'com.atproto.space.putRecord', {
    input: { space: membersSpaceOf(groupDid), repo: groupDid, collection: ATGRP.membership, rkey: member, record },
  })
  return record
}

/** Put someone out: their membership goes. */
export async function removeMembership(oauthClient, groupDid, member) {
  await act(oauthClient, groupDid, 'com.atproto.space.deleteRecord', {
    input: { space: membersSpaceOf(groupDid), repo: groupDid, collection: ATGRP.membership, rkey: member },
  })
}

/** Invite someone: an invite record written into their inbox. Resolves its URI. */
export async function sendInvite(oauthClient, groupDid, inviteeDid, { message } = {}) {
  const out = await act(oauthClient, groupDid, 'com.atproto.space.createRecord', {
    input: { space: inboxOf(inviteeDid), repo: groupDid, collection: ATGRP.invite, record: inviteRecord({ message }) },
  })
  return out?.uri || null
}

/** Take an invite back: deleting it revokes it. */
export async function revokeInvite(oauthClient, groupDid, inviteUri) {
  const p = parseSpaceUri(inviteUri)
  if (!p?.rkey) return
  await act(oauthClient, groupDid, 'com.atproto.space.deleteRecord', {
    input: { space: p.spaceUri, repo: groupDid, collection: ATGRP.invite, rkey: p.rkey },
  })
}

/** The app's space in the group, made as the group, for every member to read and write. Resolves its URI. */
export async function createTrackerSpace(oauthClient, groupDid) {
  const out = await act(oauthClient, groupDid, 'com.atproto.space.createSpace', {
    input: { spaceType: TRACKER_SPACE_TYPE, skey: generateTid(), policy: trackerSpacePolicy() },
  })
  return out?.space || null
}

const AVATAR_TYPES = ['image/png', 'image/jpeg', 'image/webp']

/** Upload a picture for the group, as the group. Resolves the blob ref for its about record. */
export async function uploadGroupAvatar(oauthClient, groupDid, file) {
  let prepared = await prepareImage(file, AVATAR)
  if (!AVATAR_TYPES.includes(prepared.type)) {
    // A small GIF or HEIC passes prepareImage as it is; org.atgrp.about takes three types.
    const bitmap = await createImageBitmap(prepared)
    const canvas = document.createElement('canvas')
    canvas.width = bitmap.width
    canvas.height = bitmap.height
    canvas.getContext('2d').drawImage(bitmap, 0, 0)
    bitmap.close?.()
    prepared = await new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.85))
  }
  const bytes = new Uint8Array(await prepared.arrayBuffer())
  const out = await oauthClient.uploadGroupBlob(groupDid, bytes, prepared.type || 'image/jpeg')
  if (!out?.blob) throw new Error('Upload failed.')
  return out.blob
}

const avatarUrls = new Map()

/** The group's picture as an object URL (read with your space credential), cached per image. */
export async function groupAvatarUrl(oauthClient, groupDid, avatar) {
  const cid = avatar?.ref?.$link || (typeof avatar?.ref === 'string' ? avatar.ref : null) || null
  if (!cid) return null
  const key = `${groupDid}/${cid}`
  if (!avatarUrls.has(key)) avatarUrls.set(key, oauthClient.groupBlobUrl(metaSpaceOf(groupDid), groupDid, cid).catch(() => null))
  return avatarUrls.get(key)
}

// ---- the group's own detail, from its host (group-host's getGroup) ----

/**
 * What the host says about the group to this person: `viewer.grantable` (the
 * permissions they hold enough of to put on a role) and `viewer.actions`.
 * group-host's own method; null when the host doesn't answer it.
 */
export async function groupDetail(oauthClient, groupDid) {
  try {
    const out = await oauthClient.groupRpc(ATGRP.getGroup, { group: groupDid, params: { group: groupDid } })
    const viewer = out?.group?.viewer || {}
    return {
      grantable: Array.isArray(viewer.grantable) ? viewer.grantable.map((g) => g?.scope).filter(Boolean) : null,
      actions: Array.isArray(viewer.actions) ? viewer.actions : null,
    }
  } catch {
    return null
  }
}

// ---- roles and rules, as the group ----

/** Make or change a role (keyed by its id). `draft` as utils/atgroups.js#roleRecord takes it. */
export async function putRole(oauthClient, groupDid, roleId, draft, others = null) {
  const record = roleRecord(draft, others)
  await act(oauthClient, groupDid, 'com.atproto.space.putRecord', {
    input: { space: membersSpaceOf(groupDid), repo: groupDid, collection: ATGRP.role, rkey: roleId, record },
  })
  return record
}

export async function deleteRole(oauthClient, groupDid, roleId) {
  await act(oauthClient, groupDid, 'com.atproto.space.deleteRecord', {
    input: { space: membersSpaceOf(groupDid), repo: groupDid, collection: ATGRP.role, rkey: roleId },
  })
}

/** Make or change a rule (a new one gets a TID, so a report citing it keeps its URI). Resolves { rkey, record }. */
export async function putRule(oauthClient, groupDid, draft, rkey = null, others = null) {
  const key = rkey || generateTid()
  const record = ruleRecord(draft, others)
  await act(oauthClient, groupDid, 'com.atproto.space.putRecord', {
    input: { space: membersSpaceOf(groupDid), repo: groupDid, collection: ATGRP.rule, rkey: key, record },
  })
  return { rkey: key, record }
}

export async function deleteRule(oauthClient, groupDid, rkey) {
  await act(oauthClient, groupDid, 'com.atproto.space.deleteRecord', {
    input: { space: membersSpaceOf(groupDid), repo: groupDid, collection: ATGRP.rule, rkey },
  })
}

// ---- space policies, as the group ----

/** A space's policy (org.atgrp.policy), as the group sees it. */
export async function getSpacePolicy(oauthClient, groupDid, space) {
  const out = await act(oauthClient, groupDid, 'com.atproto.space.getSpace', { params: { space } })
  return out?.policy || null
}

/** Replace a space's policy; the host publishes it and checks every grant against the person's roles. */
export async function setSpacePolicy(oauthClient, groupDid, space, policy) {
  await act(oauthClient, groupDid, 'com.atproto.space.updateSpace', { input: { space, policy } })
}

// ---- the declaration: listed where apps find groups (spec §8) ----

/** Whether the group published its org.atgrp.declaration (its public repo, rkey self). */
export async function getDeclaration(oauthClient, groupDid) {
  try {
    const out = await act(oauthClient, groupDid, 'com.atproto.repo.getRecord', { params: { repo: groupDid, collection: ATGRP.declaration, rkey: 'self' } })
    return !!out?.value
  } catch (e) {
    if (e?.code === 'RecordNotFound') return false
    throw e
  }
}

/** Publish the (empty) declaration, or take it down. A public record: on the firehose either way. */
export async function setDeclaration(oauthClient, groupDid, listed) {
  const where = { repo: groupDid, collection: ATGRP.declaration, rkey: 'self' }
  if (listed) await act(oauthClient, groupDid, 'com.atproto.repo.putRecord', { input: { ...where, record: { $type: ATGRP.declaration } } })
  else await act(oauthClient, groupDid, 'com.atproto.repo.deleteRecord', { input: where })
}

// ---- invites and the group itself, through the host (group-host's own) ----

/** The group's invites still out: [{ uri, invitee, message, createdAt, expiresAt }]. */
export async function invitesSent(oauthClient, groupDid) {
  const out = await oauthClient.groupRpc(ATGRP.listInvites, { group: groupDid, params: { group: groupDid, limit: 100 } })
  return (out?.invites || []).map((i) => ({
    uri: i.uri,
    invitee: typeof i.invitee === 'string' ? i.invitee : i.invitee?.did || null,
    message: i.message || '',
    createdAt: i.createdAt || null,
    expiresAt: i.expiresAt || null,
  }))
}

/** Turn an invite down: it leaves your inbox and the group's list, and the group may invite again. */
export async function declineInvite(oauthClient, groupDid) {
  await oauthClient.groupRpc(ATGRP.declineInvite, { group: groupDid, input: { group: groupDid } })
}

/** Your invites waiting on the app's group host (for when your inbox can't be read). Null when unknown. */
export async function hostInvites(oauthClient) {
  try {
    const out = await oauthClient.groupRpc(ATGRP.getActorInvites, { params: {} })
    return (out?.invites || [])
      .filter((i) => i?.group?.did)
      .map((i) => ({ group: i.group.did, handle: i.group.handle || null, name: i.group.displayName || '', uri: null, message: i.message || '', createdAt: i.createdAt || null, expiresAt: null }))
  } catch {
    return null
  }
}

/** End the group for good: its account, repo and spaces on its host. Members' own records stay on their PDSes. */
export async function deleteGroup(oauthClient, groupDid) {
  return oauthClient.groupRpc(ATGRP.deleteGroup, { group: groupDid, input: { group: groupDid } })
}

/**
 * Ask the backend to register for this person's inbox, so a group's invite
 * reaches their browsers as a push (backend/lib/space-notify.js). Only where
 * the session says it can (`capabilities.groupNotify`); null otherwise.
 */
export async function registerInviteNotify(oauthClient) {
  if (!oauthClient?.capabilities?.groupNotify || !oauthClient.groupInviteNotify) return null
  return oauthClient.groupInviteNotify()
}

/**
 * Groups that asked to be found: the AppView's index of org.atgrp.declaration
 * records (sql/030, newest first), [{ did, handle, indexedAt }]. Null with no
 * AppView here. Only DIDs: a group's name and about come from its meta space.
 */
export async function loadDeclaredGroups({ limit = 40 } = {}) {
  // Imported here, not at the top: the check scripts load this module in plain
  // Node, where the Supabase client's import.meta.env isn't there.
  const { supabase } = await import('./supabase.js')
  if (!supabase) return null
  const { data, error } = await supabase.from('trackerapp_group_declarations').select('did, handle, indexed_at').order('indexed_at', { ascending: false }).limit(limit)
  if (error) throw error
  return (data || []).filter((r) => typeof r?.did === 'string' && r.did.startsWith('did:')).map((r) => ({ did: r.did, handle: r.handle || null, indexedAt: r.indexed_at || null }))
}
