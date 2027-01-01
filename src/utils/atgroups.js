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
 * Who has confirmed, as far as this app has read: a confirmation is in its
 * member's own repo, at `self`, so each is one more host to ask.
 *
 *   { said: { [did]: true | false | null }, rest }
 *
 * `rest` is the word on anyone not in `said`: null (nobody knows) until every
 * writer of the members space has been asked, false (they never wrote one)
 * from then on. Null is never told as "hasn't confirmed": it only means that
 * nobody asked, or that a host didn't answer.
 */
export const NOT_ASKED = { said: {}, rest: null }

export function confirmedOf(known, did) {
  const { said, rest } = known || NOT_ASKED
  return did in said ? said[did] : rest
}

/**
 * What is known once a read of the confirmations came back, of everyone
 * (`dids` null) or of these people. Somebody whose host didn't answer stays as
 * they were known by an answer of their own: `rest` was said of whoever had
 * written nothing then, and they are among the writers now.
 */
export function withConfirmations(known, { records, failures } = {}, dids = null) {
  const from = (list) => (list || []).filter((r) => r?.did && r.collection === ATGRP.confirmation)
  const wrote = new Set(from(records).filter((r) => r.rkey === 'self').map((r) => r.did))
  const unread = new Set(from(failures).map((f) => f.did))
  const said = dids ? { ...(known || NOT_ASKED).said } : {}
  for (const did of dids || [...wrote, ...unread]) said[did] = wrote.has(did) || (unread.has(did) ? (known?.said[did] ?? null) : false)
  return { said, rest: dids ? (known || NOT_ASKED).rest : false }
}

/** What is known, once the group let these people in since everyone was asked: nobody has asked them. */
export function withNewcomers(known, dids) {
  return { ...(known || NOT_ASKED), said: { ...Object.fromEntries(dids.map((d) => [d, null])), ...known?.said } }
}

/** A roster with what is known now of who confirmed. */
export function withConfirmed(roster, known) {
  return roster && { ...roster, members: roster.members.map((m) => ({ ...m, confirmed: confirmedOf(known, m.did) })) }
}

/** Has everyone in the group been asked whether they confirmed? */
export const membersRead = (entry) => !!entry?.roster && entry.confirmations?.rest === false

/**
 * How many are in the group: everyone who confirmed. While some aren't known,
 * the count last read (`lastCount`) stands as far as it can still be true;
 * with none, it is how many were found once everyone was asked, and null, no
 * count at all, before that.
 */
export function memberCount(entry) {
  const last = entry?.lastCount ?? null
  if (!entry?.roster) return last
  const found = entry.roster.members.filter((m) => m.confirmed).length
  const unknown = entry.roster.members.filter((m) => m.confirmed == null).length
  if (!unknown) return found
  if (last != null) return Math.min(Math.max(last, found), found + unknown)
  return membersRead(entry) ? found : null
}

/**
 * The roster out of a read of the group's own repo in its members space.
 *
 *   { roles: [{ id, displayName, description, permissions, canAssign, default }],
 *     members: [{ did, roles: [id], createdAt, confirmed }],   in the group's order
 *     spaces: [{ space, type, createdAt }],         the group's space index
 *     rules: [{ uri, title, text, order }] }
 *
 * Memberships, roles, the index and rules count only from the group's repo.
 * `known` is who confirmed (above): true, false, or null where that isn't
 * known; a confirmation beside no membership is nobody's (spec §5: apps
 * ignore a confirmation without one).
 */
export function buildRoster(records, groupDid, known = NOT_ASKED) {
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
  const members = [...memberships].map(([did, m]) => ({ did, roles: m.roles, createdAt: m.createdAt, confirmed: confirmedOf(known, did) }))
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
    return {
      admin: true,
      editProfile: true,
      editJoinPolicy: true,
      editRules: true,
      editRoles: true,
      editVisibility: true,
      configureTracking: true,
      deleteGroup: true,
      admit: true,
      invite: true,
      assignRoles: true,
      remove: true,
      createSpace: true,
      assignable: '*',
    }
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
  const manage = (type, op) => parsed.some((p) => grantsManage(p, type, op))
  return {
    admin,
    editProfile: admin || hasSet(perms, PERMISSION_SETS.basic) || write(ATGRP.meta, ATGRP.about, 'update'),
    editJoinPolicy: admin || write(ATGRP.meta, ATGRP.config, 'update'),
    editRules: admin || hasSet(perms, PERMISSION_SETS.basic) || write(ATGRP.members, ATGRP.rule, 'create'),
    // Writing role records is in the admin set; a role's grant changes only
    // for roles the writer may assign (canEditRole).
    editRoles: admin || write(ATGRP.members, ATGRP.role, 'update'),
    // The meta space's policy (who reads its profile): the admin set holds
    // manage=update on meta and members.
    editVisibility: admin || manage(ATGRP.meta, 'update'),
    configureTracking: manage(TRACKER_SPACE_TYPE, 'update'),
    // group-host's group.configure, which only the admin set grants.
    deleteGroup: admin,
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
  return (
    !!ab &&
    (ab.admin ||
      ab.editProfile ||
      ab.editJoinPolicy ||
      ab.editRules ||
      ab.editRoles ||
      ab.editVisibility ||
      ab.configureTracking ||
      ab.admit ||
      ab.invite ||
      ab.assignRoles ||
      ab.remove ||
      ab.createSpace)
  )
}

// ---- roles: what one can do, in words ----

/**
 * The things a role can let its holders do, each one permission string
 * exactly as group-host's actions read it (its docs/reference/api.md), or one
 * of the spec's permission sets. The role editor offers these as checkboxes;
 * any other permission a role holds is kept as it is when the role is saved.
 */
export const ROLE_CAPABILITIES = [
  { id: 'admin', permission: PERMISSION_SETS.admin, label: 'Run the group', description: 'Everything below that the group’s own records hold: its settings, roles, rules and who can join.' },
  { id: 'basic', permission: PERMISSION_SETS.basic, label: 'Edit its profile and rules' },
  { id: 'members', permission: PERMISSION_SETS.members, label: 'Manage members', description: 'Let people in, invite them, change their roles and remove them.' },
  { id: 'moderate', permission: PERMISSION_SETS.moderate, label: 'Moderate', description: 'Label content, remove members and review reports, in the group host’s own tools.' },
  { id: 'admit', permission: 'space:org.atgrp.members?skey=self&collection=org.atgrp.membership&action=create', label: 'Let people in' },
  {
    id: 'invite',
    permission: 'space:org.atgrp.inbox?authority=*&skey=self&collection=org.atgrp.invite&action=read_self&action=create&action=update&action=delete',
    label: 'Invite people',
  },
  { id: 'spaces', permission: 'space:*?manage=create&manage=delete', label: 'Set up and remove spaces', description: 'Tracking in this app, and spaces other apps use.' },
  { id: 'configure', permission: 'space:*?manage=update', label: 'Change who can use each space' },
]

/** A permission in one canonical spelling, so two that mean the same compare equal. */
export function normalPermission(p) {
  const parsed = parsePermission(p)
  if (!parsed) return String(p || '')
  const pairs = [...parsed.params.entries()].sort((a, b) => (a[0] + '=' + a[1]).localeCompare(b[0] + '=' + b[1]))
  const qs = pairs.map(([k, v]) => `${k}=${v}`).join('&')
  return `${parsed.resource}:${parsed.target}${qs ? `?${qs}` : ''}`
}

/** Split a role's permissions into the capabilities the app names and the rest, kept as they are. */
export function capabilitiesOf(permissions = []) {
  const known = new Map(ROLE_CAPABILITIES.map((c) => [normalPermission(c.permission), c.id]))
  const ids = []
  const other = []
  for (const p of permissions) {
    const id = known.get(normalPermission(p))
    if (id) {
      if (!ids.includes(id)) ids.push(id)
    } else other.push(p)
  }
  return { ids, other }
}

/**
 * Which capabilities this person may put on a role. The host is the judge
 * (nobody gives away more than they hold); `grantable`, where the host says
 * (group-host's getGroup `viewer.grantable`, scopes), settles it. Without it,
 * a capability is offered when their own roles hold it as written, or hold
 * the admin set and it is one of the sets or narrow grants inside that set.
 */
export function grantableCapabilities(roster, did, grantable = null) {
  if (Array.isArray(grantable)) {
    const held = new Set(grantable.map((g) => normalPermission(typeof g === 'string' ? g : g?.scope)))
    return ROLE_CAPABILITIES.filter((c) => held.has(normalPermission(c.permission))).map((c) => c.id)
  }
  const perms = heldRoles(roster, did).flatMap((r) => r.permissions)
  const held = new Set(perms.map(normalPermission))
  const admin = hasSet(perms, PERMISSION_SETS.admin)
  const insideAdmin = new Set(['admin', 'basic', 'members', 'moderate', 'admit', 'invite'])
  return ROLE_CAPABILITIES.filter((c) => held.has(normalPermission(c.permission)) || (admin && insideAdmin.has(c.id))).map((c) => c.id)
}

/** May this person change this role's grant? It takes the right to assign the role (group-host). */
export function canEditRole(ab, roleId) {
  if (!ab?.editRoles) return false
  return ab.assignable === '*' || (ab.assignable || []).includes(roleId)
}

/**
 * Why a role can't go, or null: nobody may still hold it (RoleInUse), and
 * `member` stays (every membership carries it).
 */
export function roleDeleteProblem(roster, roleId) {
  if (roleId === MEMBER_ROLE) return 'Everyone in the group has the member role, so it stays.'
  const n = (roster?.members || []).filter((m) => m.roles.includes(roleId)).length
  if (n) return n === 1 ? 'One person has this role. Take it off them first.' : `${n} people have this role. Take it off them first.`
  return null
}

/** A role id from a name: lowercase letters and hyphens ("Pace setter" -> "pace-setter"). */
export function roleIdFrom(name) {
  return String(name || '')
    .normalize('NFKD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/[^a-z]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 64)
    .replace(/-+$/, '')
}

/** A problem with a role draft, or null. `isNew`: its id must be free and valid. */
export function roleProblem(draft, roster, { isNew = false } = {}) {
  const name = String(draft?.displayName || '').trim()
  if (!name) return { field: 'name', message: 'Give the role a name.' }
  if (isNew) {
    const id = roleIdFrom(draft?.id || name)
    if (!ROLE_ID_RE.test(id)) return { field: 'name', message: 'A role’s name needs at least 3 letters.' }
    if ((roster?.roles || []).some((r) => r.id === id)) return { field: 'name', message: 'There’s a role with that name already.' }
  }
  return null
}

/**
 * The role record for a draft: its name and description, whether new
 * members get it, the capabilities ticked plus every permission it held that
 * the app doesn't name, and the roles it may give ('*' for every role).
 */
export function roleRecord({ displayName, description, isDefault = false, capabilities = [], other = [], canAssign = [] } = {}) {
  const perms = [...ROLE_CAPABILITIES.filter((c) => capabilities.includes(c.id)).map((c) => c.permission), ...other]
  const assign = canAssign.includes('*') ? ['*'] : [...new Set(canAssign)].filter((r) => ROLE_ID_RE.test(r))
  const out = { $type: ATGRP.role }
  const name = String(displayName || '').trim()
  if (name) out.displayName = name.slice(0, 64)
  const desc = String(description || '').trim()
  if (desc) out.description = desc.slice(0, 2000)
  if (isDefault) out.default = true
  out.permissions = [...new Set(perms)].slice(0, 100)
  out.canAssign = assign.slice(0, 100)
  return out
}

/** What a role lets its holders do, in a few words ("Run the group", "Let people in, Invite people"). */
export function roleSummary(role) {
  const { ids, other } = capabilitiesOf(role?.permissions || [])
  if (ids.includes('admin')) return 'Runs the group'
  const words = ROLE_CAPABILITIES.filter((c) => ids.includes(c.id)).map((c, i) => (i ? c.label.charAt(0).toLowerCase() + c.label.slice(1) : c.label))
  if (other.length) words.push(other.length === 1 ? 'one more permission' : `${other.length} more permissions`)
  if (!words.length) return 'Takes part'
  if (words.length === 1) return words[0].charAt(0).toUpperCase() + words[0].slice(1)
  return `${words.slice(0, -1).join(', ')} and ${words[words.length - 1]}`
}

// ---- rules ----

/** A problem with a rule draft, or null. */
export function ruleProblem(draft) {
  if (!String(draft?.title || '').trim()) return { field: 'title', message: 'Give the rule a title.' }
  return null
}

/** The rule record (org.atgrp.rule): title, text, and where it sits. */
export function ruleRecord({ title, text, order } = {}) {
  const out = { $type: ATGRP.rule, title: String(title || '').trim().slice(0, 64), text: String(text || '').trim().slice(0, 2000) }
  if (Number.isInteger(order) && order >= 0) out.order = order
  return out
}

/**
 * The rules in the order of `rkeys`, as Change the order draws them: a rule
 * they don't name (another admin's, made meanwhile) comes after the others in
 * its own order, and a rkey that is no rule any more is passed over.
 */
export function rulesInOrder(rules, rkeys) {
  const all = rules || []
  const byKey = new Map(all.map((r) => [r.rkey, r]))
  const named = new Set((rkeys || []).map((k) => byKey.get(k)).filter(Boolean))
  return [...named, ...all.filter((r) => !named.has(r))]
}

/** The writes that put the rules in the order of `rkeys`: numbered 0..n, only those whose `order` changes. */
export function orderRules(rules, rkeys) {
  return rulesInOrder(rules, rkeys)
    .map((rule, order) => ({ rule, order }))
    .filter(({ rule, order }) => rule.order !== order)
}

// ---- space policies (org.atgrp.policy) ----

/** The policy with `publicRead` set; grants and the rest untouched. */
export function withPublicRead(policy, publicRead) {
  return { ...(policy || { $type: ATGRP.policy, grants: [] }), $type: ATGRP.policy, publicRead: !!publicRead }
}

/** The role ids that read and write in a space, from its policy. */
export function rolesTakingPart(policy) {
  return (policy?.grants || []).filter((g) => g.read && g.write).map((g) => g.role)
}

/**
 * The tracker space's policy with exactly `roles` reading and writing as
 * themselves; any grant's `permissions` (acting as the group there) kept, and
 * a role taken out keeps its permissions with read and write off.
 */
export function withRolesTakingPart(policy, roles) {
  const want = new Set(roles)
  const grants = []
  const seen = new Set()
  for (const g of policy?.grants || []) {
    seen.add(g.role)
    const on = want.has(g.role)
    if (!on && !(g.permissions || []).length) continue
    grants.push({ ...g, read: on, write: on })
  }
  for (const r of roles) if (!seen.has(r)) grants.push({ role: r, read: true, write: true })
  return { ...(policy || {}), $type: ATGRP.policy, grants }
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
 *   member     in it, and confirmed (or nobody knows: `confirmed` null)
 *   confirm    the group let them in; their confirmation isn't written yet
 *   pending    they asked, and are waiting
 *   invited    an invite from the group is in their inbox
 *   open | approval | closed   not in it: how they could join (closed: invite only)
 *   unknown    the group's join policy couldn't be read
 */
export function joinState({ member = false, confirmed = null, pending = false, invited = false, joinPolicy = null } = {}) {
  if (member) return confirmed === false ? 'confirm' : 'member'
  if (pending) return 'pending'
  if (invited) return 'invited'
  if (joinPolicy === 'open') return 'open'
  if (joinPolicy === 'approval') return 'approval'
  if (joinPolicy === 'invite') return 'closed'
  return 'unknown'
}

/**
 * Whether the group's page draws you as one of its members. The member list
 * says, once it is read. Until then a group among your own (`mine`) is one
 * you're in, so Join is never offered to somebody already inside; a group that
 * answered that its list isn't yours to read is one you aren't in any more.
 */
export function countsAsMember({ member = null, mine = false, roster = null, rosterState = 'idle' } = {}) {
  if (member) return true
  return mine && !roster && rosterState !== 'closed'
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
      return 'That address can’t be used here. Try another.'
    case 'NameNotAllowed':
      return 'That name can’t be used here. Try another.'
    case 'RateLimitExceeded':
      return 'That’s too many for now. Try again later.'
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

// ---- notifications ----

/**
 * The rows the Notifications page lists for groups, in the shape of an
 * AppView notification row (utils/notifications.js), newest first. Nothing
 * here comes from the AppView (a group's records are in spaces, off the
 * firehose): they are read from this person's own inbox and the groups they
 * run, each time the groups refresh.
 *
 *   group_invite     a group invited you (its message as `record.message`)
 *   group_admitted   a group you asked to join let you in
 *   group_requests   people are waiting to join a group you let people in to
 *                    (one row a group, `record.count`)
 *
 * `actor_did` is the group's DID, so a row's avatar and link are the group's.
 */
export function groupNotifications({ invites = [], events = [], groups = {}, mine = [] } = {}) {
  const nameOf = (did) => groupName(groups[did]?.profile, groups[did]?.handle)
  const base = (type, did, at) => ({ type, actor_did: did, actor_handle: groups[did]?.handle || null, group_name: nameOf(did), created_at: at || null })
  const rows = []
  for (const i of invites || []) {
    if (!i?.group) continue
    rows.push({ ...base('group_invite', i.group, i.createdAt), key: `group_invite:${i.group}:${i.createdAt || ''}`, record: { message: i.message || '' } })
  }
  for (const e of events || []) {
    if (e?.type !== 'group_admitted' || !e.group) continue
    rows.push({ ...base('group_admitted', e.group, e.at), key: `group_admitted:${e.group}:${e.at || ''}` })
  }
  for (const did of mine || []) {
    const waiting = groups[did]?.requests
    if (!Array.isArray(waiting) || !waiting.length) continue
    const newest = waiting.map((r) => r?.createdAt || '').sort().pop() || null
    rows.push({ ...base('group_requests', did, newest), key: `group_requests:${did}:${waiting.length}:${newest || ''}`, record: { count: waiting.length } })
  }
  const at = (r) => Date.parse(r.created_at || '') || 0
  return rows.sort((a, b) => at(b) - at(a))
}

// ---- finding groups ----

/** How many rows Find a group draws, so how many profiles are worth reading. */
export const FOUND_SHOWN = 8

/**
 * The rows "Find a group" lists: the groups that published a declaration
 * (newest first), less the ones you're in, the ones that invited you (the
 * invites list already has them), and accounts you blocked; only those whose
 * profile came back (a meta space only members read never does, so the group
 * stays out). Each: { did, handle, name, avatar, line } with `line` the join
 * policy and the start of its about.
 */
export function findGroupRows({ list = [], groups = {}, mine = [], invites = [], blocked = [] } = {}) {
  const skip = new Set([...(mine || []), ...(invites || []).map((i) => i?.group), ...(blocked || [])])
  const out = []
  for (const d of list || []) {
    if (skip.has(d)) continue
    const e = groups[d]
    if (e?.profileState !== 'ready' || !e.profile?.about) continue
    const name = String(e.profile.about.displayName || '').trim()
    if (!name) continue
    const policy = GROUP_COPY.joinPolicy[e.profile.config?.joinPolicy]?.short || ''
    const about = String(e.profile.about.description || '').replace(/\s+/g, ' ').trim()
    // Cut at a word, never inside one.
    const cut = about.slice(0, 90).replace(/\s+\S*$/, '').replace(/[,.;:·-]+$/, '')
    const short = about.length > 90 ? `${cut}…` : about
    out.push({ did: d, handle: e.handle || null, name, avatar: e.profile.about.avatar || null, line: [policy, short].filter(Boolean).join(' · ') })
  }
  return out
}
