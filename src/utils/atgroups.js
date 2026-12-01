// Atmosphere Groups, the pure part: where a group's spaces are, its profile and
// roster out of a space read, what someone's roles let them do, how they stand
// with a group (member, asked, invited, …), and the records the app writes.
// No React, no store, no network (scripts/check-atgroups.mjs asserts it).
//
// What a role allows is the host's to decide: it checks every write against the
// person's current roles and narrows every group session to them (spec §5, §6).
// `abilitiesOf` only reads the roles the way the host would, so the page offers
// what is likely to work and the host has the last word.

import {
  ADDRESS_RE,
  ATGRP,
  GROUP_COPY,
  JOIN_POLICIES,
  MEMBER_ROLE,
  ADMIN_ROLE,
  PERMISSION_SETS,
  ROLE_ID_RE,
  TRACKER_SPACE_TYPE,
} from '../constants/groups.js'
import { buildSpaceUri, parseSpaceUri } from './spaceUri.js'

const DID_RE = /^did:[a-z]+:[A-Za-z0-9._:%-]+$/
const HANDLE_RE = /^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$/

export const metaSpaceOf = (did) => (DID_RE.test(did || '') ? buildSpaceUri(did, ATGRP.meta, 'self') : null)
export const membersSpaceOf = (did) => (DID_RE.test(did || '') ? buildSpaceUri(did, ATGRP.members, 'self') : null)
export const inboxOf = (did) => (DID_RE.test(did || '') ? buildSpaceUri(did, ATGRP.inbox, 'self') : null)

/** The group a space belongs to: its authority, for a space of one of the group's types. */
export function groupDidOfSpace(uri) {
  return parseSpaceUri(uri)?.authority || null
}

/** Is this how someone could name a group (a DID, or a handle, with or without @)? */
export function isGroupRef(s) {
  const v = String(s || '').trim().replace(/^@/, '')
  return DID_RE.test(v) || HANDLE_RE.test(v)
}

/** A typed group reference, tidied ("@crew.groups.example " -> "crew.groups.example"). */
export function cleanGroupRef(s) {
  return String(s || '')
    .trim()
    .replace(/^@/, '')
    .replace(/^https?:\/\/[^?#]*[?&]group=([^&#]+).*$/, (_, g) => decodeURIComponent(g))
    .toLowerCase()
}

// ---- the profile (meta space) ----

/**
 * The group's about and config out of a read of its meta space. Only the
 * group's own records count: anyone could write a record of the same type in
 * their own repo, and only the authority's copy is the group's.
 */
export function profileOf(records, groupDid) {
  const own = (records || []).filter((r) => r?.did === groupDid && r.rkey === 'self')
  const about = own.find((r) => r.collection === ATGRP.about)?.value || null
  const config = own.find((r) => r.collection === ATGRP.config)?.value || null
  return {
    about: about
      ? {
          displayName: String(about.displayName || '').trim(),
          description: String(about.description || '').trim(),
          website: typeof about.website === 'string' && /^https?:\/\//i.test(about.website) ? about.website : '',
          avatar: about.avatar || null,
        }
      : null,
    config: config ? { joinPolicy: JOIN_POLICIES.includes(config.joinPolicy) ? config.joinPolicy : config.joinPolicy || null } : null,
  }
}

/** The group's name: its about record's, else its handle, else a stand-in that never pretends. */
export function groupName(profile, handle) {
  return profile?.about?.displayName || (handle ? `@${handle}` : 'A group')
}

// ---- the roster (members space) ----

const ROLE_ORDER = (id) => (id === ADMIN_ROLE ? 0 : id === MEMBER_ROLE ? 2 : 1)

/** "admin" -> "Admin"; a role's displayName wins (spec: it defaults to the role ID). */
export function roleName(role) {
  if (!role) return ''
  const name = String(role.displayName || '').trim()
  if (name) return name
  const id = String(role.id || '')
  return id ? id[0].toUpperCase() + id.slice(1).replace(/-/g, ' ') : ''
}

/**
 * The roster out of a read of the members space.
 *
 *   { roles: [{ id, displayName, description, permissions, canAssign, default }],
 *     members: [{ did, roles: [id], createdAt, confirmed }],   confirmed first, then waiting
 *     spaces: [{ space, type, createdAt }],         the group's space index
 *     rules: [{ uri, title, text, order }] }
 *
 * Memberships, roles, the index and rules count only from the group's repo; a
 * confirmation only from its member's own repo, at `self`, and only beside a
 * membership (spec §5: apps ignore a confirmation without one).
 */
export function buildRoster(records, groupDid) {
  const list = records || []
  const fromGroup = list.filter((r) => r?.did === groupDid)
  const roles = fromGroup
    .filter((r) => r.collection === ATGRP.role && ROLE_ID_RE.test(r.rkey || ''))
    .map((r) => ({
      id: r.rkey,
      displayName: String(r.value?.displayName || '').trim(),
      description: String(r.value?.description || '').trim(),
      permissions: Array.isArray(r.value?.permissions) ? r.value.permissions.filter((p) => typeof p === 'string') : [],
      canAssign: Array.isArray(r.value?.canAssign) ? r.value.canAssign.filter((p) => typeof p === 'string') : [],
      default: r.value?.default === true,
    }))
    .sort((a, b) => ROLE_ORDER(a.id) - ROLE_ORDER(b.id) || a.id.localeCompare(b.id))
  const memberships = new Map()
  for (const r of fromGroup) {
    if (r.collection !== ATGRP.membership || !DID_RE.test(r.rkey || '')) continue
    memberships.set(r.rkey, {
      roles: Array.isArray(r.value?.roles) ? r.value.roles.filter((x) => typeof x === 'string') : [],
      createdAt: typeof r.value?.createdAt === 'string' ? r.value.createdAt : null,
    })
  }
  const confirmed = new Set(list.filter((r) => r?.collection === ATGRP.confirmation && r.rkey === 'self' && r.did && r.did !== groupDid).map((r) => r.did))
  const members = [...memberships]
    .map(([did, m]) => ({ did, roles: m.roles, createdAt: m.createdAt, confirmed: confirmed.has(did) }))
    .sort((a, b) => Number(b.confirmed) - Number(a.confirmed))
  const spaces = fromGroup
    .filter((r) => r.collection === ATGRP.space && typeof r.value?.space === 'string' && parseSpaceUri(r.value.space)?.authority === groupDid)
    .map((r) => ({ space: r.value.space, type: parseSpaceUri(r.value.space).type, createdAt: r.value.createdAt || null }))
    .sort((a, b) => String(a.createdAt || '').localeCompare(String(b.createdAt || '')))
  const rules = fromGroup
    .filter((r) => r.collection === ATGRP.rule && String(r.value?.title || '').trim())
    .map((r) => ({ uri: r.uri, title: String(r.value.title).trim(), text: String(r.value.text || '').trim(), order: Number.isInteger(r.value.order) ? r.value.order : null, rkey: r.rkey }))
    .sort((a, b) => (a.order ?? Infinity) - (b.order ?? Infinity) || String(a.rkey).localeCompare(String(b.rkey)))
  return { roles, members, spaces, rules }
}

/** The app's tracker space in the group: the oldest the index lists. */
export function trackerSpaceOf(roster) {
  return (roster?.spaces || []).find((s) => s.type === TRACKER_SPACE_TYPE)?.space || null
}

/** A member of the roster, or null. */
export function memberOf(roster, did) {
  return (roster?.members || []).find((m) => m.did === did) || null
}

// ---- what someone's roles allow ----

function parsePermission(p) {
  const s = String(p || '')
  const colon = s.indexOf(':')
  if (colon < 0) return null
  const resource = s.slice(0, colon)
  const rest = s.slice(colon + 1)
  const q = rest.indexOf('?')
  const target = q < 0 ? rest : rest.slice(0, q)
  const params = new URLSearchParams(q < 0 ? '' : rest.slice(q + 1))
  return { resource, target, params }
}

const DEFAULT_COLLECTIONS = {
  [ATGRP.meta]: [ATGRP.about, ATGRP.config],
  [ATGRP.members]: [ATGRP.membership, ATGRP.role, ATGRP.rule, ATGRP.labeler],
}

/** Does this permission grant `action` on `collection` in a space of `type`? */
function grantsWrite(p, type, collection, action) {
  if (p?.resource !== 'space' || (p.target !== type && p.target !== '*')) return false
  const collections = p.params.getAll('collection')
  const okCollection = collections.length ? collections.includes(collection) || collections.includes('*') : (DEFAULT_COLLECTIONS[type] || []).includes(collection)
  const actions = p.params.getAll('action')
  const okAction = actions.length ? actions.includes(action) : true
  return okCollection && okAction
}

function grantsManage(p, type, op) {
  if (p?.resource !== 'space' || (p.target !== type && p.target !== '*')) return false
  return p.params.getAll('manage').includes(op)
}

const hasSet = (perms, set) => perms.some((x) => x === set || x.startsWith(`${set}?`))

/** Every role this member holds, as role objects. */
function heldRoles(roster, did) {
  const m = memberOf(roster, did)
  if (!m) return []
  return m.roles.map((id) => (roster.roles || []).find((r) => r.id === id)).filter(Boolean)
}

/**
 * What `did`'s roles let them do as the group, read the way the host reads
 * them: a union over their roles, no denies (spec §5). The group account
 * itself may do everything. `assignable` is the role ids they may give or
 * take ('*' covers every role, those made later too).
 */
export function abilitiesOf(roster, did, groupDid = null) {
  if (did && did === groupDid) {
    return { admin: true, editProfile: true, editJoinPolicy: true, admit: true, invite: true, assignRoles: true, remove: true, createSpace: true, assignable: '*' }
  }
  const roles = heldRoles(roster, did)
  const perms = roles.flatMap((r) => r.permissions)
  const parsed = perms.map(parsePermission).filter(Boolean)
  const admin = hasSet(perms, PERMISSION_SETS.admin)
  const membersSet = hasSet(perms, PERMISSION_SETS.members)
  const write = (type, collection, action) => parsed.some((p) => grantsWrite(p, type, collection, action))
  const canAssign = roles.flatMap((r) => r.canAssign)
  const assignable = canAssign.includes('*') ? '*' : [...new Set(canAssign)]
  const admit = admin || membersSet || write(ATGRP.members, ATGRP.membership, 'create')
  const update = admin || membersSet || write(ATGRP.members, ATGRP.membership, 'update')
  return {
    admin,
    editProfile: admin || hasSet(perms, PERMISSION_SETS.basic) || write(ATGRP.meta, ATGRP.about, 'update'),
    editJoinPolicy: admin || write(ATGRP.meta, ATGRP.config, 'update'),
    admit,
    invite: admin || membersSet || parsed.some((p) => grantsWrite(p, ATGRP.inbox, ATGRP.invite, 'create')),
    assignRoles: update && (assignable === '*' || assignable.length > 0),
    remove: admin || membersSet || hasSet(perms, PERMISSION_SETS.moderate) || write(ATGRP.members, ATGRP.membership, 'delete'),
    createSpace: parsed.some((p) => grantsManage(p, TRACKER_SPACE_TYPE, 'create')),
    assignable,
  }
}

/** Does anything here call for the group's own session (managing it)? */
export function managesAnything(ab) {
  return !!ab && (ab.admin || ab.editProfile || ab.editJoinPolicy || ab.admit || ab.invite || ab.assignRoles || ab.remove || ab.createSpace)
}

/**
 * May this person change `target`'s roles from `from` to `to`? Every role
 * added or taken away must be one they may assign (spec §5, canAssign).
 * Taking `member` away is refused: hosts keep it on every membership.
 */
export function canChangeRoles(assignable, from = [], to = []) {
  if (!to.includes(MEMBER_ROLE) && from.includes(MEMBER_ROLE)) return false
  const changed = [...from.filter((r) => !to.includes(r)), ...to.filter((r) => !from.includes(r))]
  if (assignable === '*') return true
  return changed.every((r) => (assignable || []).includes(r))
}

/** May this person put `target` out of the group? Every role they hold must be one this person may assign. */
export function canRemove(ab, target) {
  if (!ab?.remove || !target) return false
  if (ab.assignable === '*') return true
  return (target.roles || []).every((r) => (ab.assignable || []).includes(r))
}

/** The roles a member wears, in words ("Admin, Member"): the plain `member` alone says nothing. */
export function rolesWords(roster, member) {
  const ids = (member?.roles || []).filter((r) => r !== MEMBER_ROLE)
  return ids.map((id) => roleName((roster?.roles || []).find((r) => r.id === id) || { id })).join(', ')
}

// ---- how someone stands with a group ----

/**
 *   member     in it, and confirmed
 *   confirm    the group let them in; their confirmation isn't written yet
 *   pending    they asked, and are waiting
 *   invited    an invite from the group is in their inbox
 *   open | approval | closed   not in it: how they could join (closed: invite only)
 *   unknown    the group's join policy couldn't be read
 */
export function joinState({ member = false, confirmed = false, pending = false, invited = false, joinPolicy = null } = {}) {
  if (member) return confirmed ? 'member' : 'confirm'
  if (pending) return 'pending'
  if (invited) return 'invited'
  if (joinPolicy === 'open') return 'open'
  if (joinPolicy === 'approval') return 'approval'
  if (joinPolicy === 'invite') return 'closed'
  return 'unknown'
}

/** The button and the line for a join state. `action` null: nothing to press. */
export function joinWords(state) {
  switch (state) {
    case 'member':
      return { action: null, line: '' }
    case 'confirm':
      return { action: 'Confirm', line: 'The group let you in. Confirm, and you show in its member list.' }
    case 'pending':
      return { action: 'Withdraw the request', line: 'You asked to join. An admin lets you in.' }
    case 'invited':
      return { action: 'Join', line: 'The group invited you.' }
    case 'open':
      return { action: 'Join', line: '' }
    case 'approval':
      return { action: 'Ask to join', line: 'An admin lets people in.' }
    case 'closed':
      return { action: null, line: 'Only people it invites can join.' }
    default:
      return { action: 'Ask to join', line: '' }
  }
}

/** A join request's answer from the host, as what happened. */
export function joinOutcome(out) {
  if (out?.status === 'admitted') return 'admitted'
  if (out?.status === 'pending') return 'pending'
  return 'unknown'
}

// ---- invites (the person's inbox) ----

/**
 * The invites in a read of your inbox: each group's newest unexpired one.
 * An invite counts only from the group that wrote it, in its own repo.
 */
export function invitesFrom(records, now = new Date()) {
  const t = now.getTime()
  const byGroup = new Map()
  for (const r of records || []) {
    if (r?.collection !== ATGRP.invite || !DID_RE.test(r.did || '')) continue
    const v = r.value || {}
    const exp = v.expiresAt ? Date.parse(v.expiresAt) : NaN
    if (Number.isFinite(exp) && exp <= t) continue
    const prev = byGroup.get(r.did)
    if (!prev || String(v.createdAt || '') > String(prev.createdAt || '')) {
      byGroup.set(r.did, { group: r.did, uri: r.uri, message: String(v.message || '').trim(), createdAt: v.createdAt || null, expiresAt: v.expiresAt || null })
    }
  }
  return [...byGroup.values()].sort((a, b) => String(b.createdAt || '').localeCompare(String(a.createdAt || '')))
}

// ---- the records the app writes ----

export function confirmationRecord(now = new Date()) {
  return { $type: ATGRP.confirmation, createdAt: now.toISOString() }
}

export function membershipRecord(roles, createdAt = new Date().toISOString()) {
  const list = [...new Set([MEMBER_ROLE, ...(roles || [])])].filter((r) => ROLE_ID_RE.test(r))
  return { $type: ATGRP.membership, roles: list, createdAt }
}

export function inviteRecord({ message, expiresAt } = {}, now = new Date()) {
  const m = String(message || '').trim()
  return { $type: ATGRP.invite, createdAt: now.toISOString(), ...(m ? { message: m.slice(0, 2000) } : {}), ...(expiresAt ? { expiresAt } : {}) }
}

/** The about record with `patch` applied; an empty description or website is left out. */
export function aboutRecord(prev, patch = {}) {
  const next = { ...(prev || {}), ...patch }
  const out = { $type: ATGRP.about, displayName: String(next.displayName || '').trim() }
  const description = String(next.description || '').trim()
  if (description) out.description = description
  const website = String(next.website || '').trim()
  if (website) out.website = website
  if (next.avatar) out.avatar = next.avatar
  return out
}

export function configRecord(joinPolicy) {
  return { $type: ATGRP.config, joinPolicy }
}

/** The tracker space's policy: every member reads it and writes to it as themselves. */
export function trackerSpacePolicy() {
  return { $type: ATGRP.policy, grants: [{ role: MEMBER_ROLE, read: true, write: true }] }
}

// ---- words ----

export function memberCountWords(n) {
  if (!Number.isFinite(n)) return ''
  return `${n} ${n === 1 ? 'member' : 'members'}`
}

/** A group's row: your role, then how many are in it ("Admin · 12 members"). */
export function groupRowLine({ roles = '', count = null, state = 'member' } = {}) {
  if (state === 'pending') return 'Asked to join'
  if (state === 'invited') return 'Invited you'
  if (state === 'confirm') return 'Let you in: confirm it'
  return [roles, memberCountWords(count)].filter(Boolean).join(' · ')
}

export function joinPolicyWords(policy) {
  return GROUP_COPY.joinPolicy[policy]?.label || ''
}

/** A problem with the address New group asks for, or null. */
export function addressProblem(label) {
  const v = String(label || '').trim()
  if (!v) return 'Give the group an address.'
  if (v.length < 3) return 'At least 3 letters or numbers.'
  if (!ADDRESS_RE.test(v)) return 'Lowercase letters, numbers and hyphens only, not at either end.'
  return null
}

/** A typed name for the group's address ("Morning Run Crew!" -> "morning-run-crew"). */
export function suggestAddress(name) {
  return String(name || '')
    .normalize('NFKD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 40)
    .replace(/-+$/, '')
}

/** A failure from the host or the backend, in words, by its code. */
export function groupErrorWords(err, fallback = 'That didn’t work.') {
  const code = err?.code || ''
  switch (code) {
    case 'GROUP_SESSION_MISSING':
      return 'Sign in as the group first.'
    case 'Forbidden':
    case 'NotAuthorized':
    case 'ScopeMissing':
    case 'ScopeMissingError':
    case 'NotAssignable':
    case 'ScopeNotHeld':
      return 'Your roles in the group don’t allow that.'
    case 'LastConfigurer':
      return 'The group needs someone who can run it. Make someone else an admin first.'
    case 'MemberRole':
      return 'Everyone in the group keeps the member role.'
    case 'JoinClosed':
      return 'Only people it invites can join this group.'
    case 'GroupNotFound':
      return 'That group couldn’t be found.'
    case 'HandleTaken':
      return 'That address is taken. Try another.'
    case 'InvalidHandle':
      return 'That address can’t be used here.'
    case 'NotAllowed':
      return 'This group host doesn’t let you start groups.'
    case 'NoGroupHost':
      return 'This app has no group host to start groups on.'
    case 'GroupsDisabled':
      return 'Groups are off on this server.'
    case 'JoinRequestNotFound':
      return 'That request is gone.'
    case 'InvalidInvite':
      return 'That invite isn’t valid any more.'
    default:
      return fallback
  }
}
