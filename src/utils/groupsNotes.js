// Notes on a challenge (pure): merging what was read with what this device
// posted, and the words around them. hooks/useChallengeNotes reads and
// writes; screens/challenge/Notes.jsx draws.
import { rkeyOfUri } from './spaceUri.js'

/** The lexicon's limit on a comment, in graphemes. */
export const NOTE_MAX = 1500

// One record, whichever way it was read: the AppView, your repo, a space read
// and the post's own answer all name it by author and rkey.
function keyOf(n) {
  const rkey = n?.uri ? rkeyOfUri(n.uri) : null
  if (rkey && n.did) return `${n.did}|${rkey}`
  if (n?.uri) return n.uri
  return `${n?.did || ''}|${n?.createdAt || ''}|${n?.text || ''}`
}

/**
 * Read notes plus your own kept ones, each once, oldest first:
 * `[{ id, uri, did, text, createdAt, mine }]`. Notes with no words are left out.
 */
export function mergeNotes(read = [], kept = [], myDid = null) {
  const byKey = new Map()
  for (const n of [...(read || []), ...(kept || [])]) {
    if (!n || !String(n.text || '').trim()) continue
    const k = keyOf(n)
    if (!byKey.has(k)) byKey.set(k, n)
  }
  return [...byKey.entries()]
    .map(([id, n]) => ({
      id,
      uri: n.uri || null,
      did: n.did || null,
      text: String(n.text).trim(),
      createdAt: n.createdAt || '',
      mine: !!myDid && n.did === myDid,
    }))
    .sort((a, b) => String(a.createdAt).localeCompare(String(b.createdAt)) || a.id.localeCompare(b.id))
}

/**
 * Who a note is by, in words: "You", their name, their handle, or "A member"
 * (a group's) / "Someone" (a public challenge's) when nothing is known.
 */
export function noteAuthor(note, profile = null, { space = false } = {}) {
  if (note?.mine) return 'You'
  if (profile?.displayName) return profile.displayName
  if (profile?.handle) return `@${String(profile.handle).replace(/^@/, '')}`
  return space ? 'A member' : 'Someone'
}

/** The one privacy sentence under the notes field, or '' where the page already says it (a space). */
export function notesPrivacy(v, { space = false } = {}) {
  if (space) return ''
  return v?.visibility === 'unlisted' ? 'Notes show to anyone who opens the challenge.' : 'Notes are public, like the challenge.'
}
