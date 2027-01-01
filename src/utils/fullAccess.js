// People with full access (D-55): what the page where an admin keeps the list
// says, and what the server's answers read as. Pure: the service
// (services/accessService.js), the page (screens/settings/Access.jsx), its row
// in Settings and scripts/check-full-access.mjs all go by it. Who is on the
// list, and who may change it, is the server's alone (backend/api/admin/access.js).

export const ACCESS_ROW = 'People with full access'

/** The two things someone can be given, in the order they are offered. */
export const ACCESS_ROLES = Object.freeze(['member', 'admin'])
export const isAccessRole = (v) => ACCESS_ROLES.includes(v)

/** The choices, for a radio group. */
export const roleChoices = () => [
  { value: 'member', title: 'Full access', description: 'Everything a supporter has, without paying.' },
  { value: 'admin', title: 'Admin', description: 'The same, and can add and remove people here.' },
]

/** A row's value: only an admin's says anything, since the page is the list of everyone with full access. */
export const roleWord = (role) => (role === 'admin' ? 'Admin' : '')

/** The server's answer as `{ people: [{ did, role }], anisota }`, or null for one that isn't a list. */
export function readAccess(data) {
  if (!data || typeof data !== 'object' || data.success !== true || !Array.isArray(data.people)) return null
  const people = data.people.filter((p) => typeof p?.did === 'string' && p.did.startsWith('did:') && isAccessRole(p.role)).map(({ did, role }) => ({ did, role }))
  return { people, anisota: Number.isInteger(data.anisota) && data.anisota >= 0 ? data.anisota : null }
}

/** Admins first, then the rest, each by name as it reads (`nameOf(did)`), whoever has none last, and by address where two read alike. */
export function sortPeople(people, nameOf = () => '') {
  const key = (p) => String(nameOf(p.did) || p.did).replace(/^@/, '')
  const unnamed = (p) => Number(key(p).startsWith('did:'))
  return [...(people || [])].sort((a, b) => (a.role === b.role ? unnamed(a) - unnamed(b) || key(a).localeCompare(key(b), 'en', { sensitivity: 'base' }) || (a.did < b.did ? -1 : 1) : a.role === 'admin' ? -1 : 1))
}

/** Is this the only admin there is? */
export const isLastAdmin = (people, did) => (people || []).filter((p) => p.role === 'admin').every((p) => p.did === did) && (people || []).some((p) => p.did === did && p.role === 'admin')
export const LAST_ADMIN_WORDS = 'The only admin can’t be changed. Make someone else an admin first.'

/** Under the list: who has the same without being on it. '' where it couldn't be counted, or there is nobody. */
export function anisotaLine(n) {
  if (!Number.isInteger(n) || n < 1) return ''
  return n === 1 ? 'One Anisota member has full access too, for as long as they’re a member.' : `${n} Anisota members have full access too, for as long as they’re members.`
}

/** The add sheet's line: what being added does that its choices don't say. */
export const ADD_WORDS = 'A supporter badge shows beside their name. They aren’t told.'
export const OFFLINE_WORDS = 'You’re offline. Changing who has access needs a connection.'

/** On the sheet of someone who is on the list: what taking them off does. */
export const REMOVE_WORDS = 'Their badge goes at once and the free limits come back after 30 days, unless they support the app themselves.'
/** The same on your own, where a change can't be taken back from here. */
export const SELF_WORDS = 'If you stop being an admin, this page closes to you, and only another admin can put you back.'

/** "Mira Okafor", "Mira Okafor and Jonas Weber", "Mira Okafor and 2 others". */
function together(names) {
  const [a, b] = names
  if (names.length < 2) return a || ''
  return names.length === 2 ? `${a} and ${b}` : `${a} and ${names.length - 1} others`
}
/** Once people were added as `role`. */
export const addedWords = (names, role) =>
  role === 'admin' ? `${together(names)} ${names.length > 1 ? 'are now admins' : 'is now an admin'}.` : `${together(names)} ${names.length > 1 ? 'have' : 'has'} full access.`
/** Once someone already on the list was given another role. */
export const changedWords = (name, role) => (role === 'admin' ? `${name} is now an admin.` : `${name} is no longer an admin, and keeps full access.`)
export const removedWords = (name) => `${name} no longer has full access.`
/** The same about yourself. */
export const selfChangedWords = (role) => (role ? 'You’re no longer an admin. You keep full access.' : 'You no longer have full access.')

/** Why a change wasn't made, from the server's word for it. */
export function accessErrorWords(error) {
  if (error === 'LAST_ADMIN') return LAST_ADMIN_WORDS
  if (error === 'NOT_ADMIN') return 'You’re no longer an admin, so nothing was changed.'
  if (error === 'FRONTEND_SESSION_INVALID' || error === 'SIGNED_OUT') return 'Sign in again to change who has access.'
  return 'Couldn’t change that. Try again.'
}
