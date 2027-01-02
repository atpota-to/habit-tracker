// What a shared space is called on screen (pure; D-84, docs/GROUPS.md "Two
// kinds"). There are two, and only one of them is a group:
//
//   'group'   an Atmosphere Group: an account of its own on a group host,
//             which other apps show too
//   'circle'  a space on one person's account with a list of the people they
//             added (docs/SPACES.md)
//
// The code, the records and the addresses go by the older words, "private
// group", `app.ethogram.group` and /friends/groups, for a circle: only what
// people read says circle.
//
//   spaceKind(space, groupState)  'group' | 'circle' | null (not in a space)
//   kindWord(kind, 'the')         "the group", "the circle"
//   kindTitle(kind)               "Group", "Circle"
//   challengeKind(kind)           "Group challenge", "Circle challenge"
//   newGroupLabel(canOwn)         the way into New group, by what it can make
//   newGroupWord(canOwn)          the same in one word, for the plus's sheet
//
// A screen asks hooks/useSpaceKind.js, which hands in the store.
import { parseSpaceUri } from './spaceUri.js'

/** A circle with no name yet. */
export const NAMELESS_CIRCLE = 'A circle'

/**
 * Which kind a space is. An Atmosphere Group's own account is its space's
 * authority, so it is one of the groups the store knows (yours, or one you
 * opened); anyone else's account is a person's, and the space their circle.
 */
export function spaceKind(space, { mine = [], groups = {} } = {}) {
  const at = parseSpaceUri(space)?.authority
  if (!at) return null
  return mine.includes(at) || groups[at] ? 'group' : 'circle'
}

/** The kind's word after an article or another word: kindWord('circle', 'the') is "the circle". */
export const kindWord = (kind, before = '') => `${before ? `${before} ` : ''}${kind === 'group' ? 'group' : 'circle'}`

/** The kind on its own, over a name: "Group", "Circle". */
export const kindTitle = (kind) => (kind === 'group' ? 'Group' : 'Circle')

/** A challenge in one: "Group challenge", "Circle challenge"; '' for one in no space. */
export const challengeKind = (kind) => (kind ? `${kindTitle(kind)} challenge` : '')

/** What a button to New group says: a circle alone where no group can be started (no group host). */
export const newGroupLabel = (canOwn = false) => (canOwn ? 'New group or circle' : 'New circle')

/** The same in one word, under a heading that says it starts something (the plus). */
export const newGroupWord = (canOwn = false) => kindTitle(canOwn ? 'group' : 'circle')
