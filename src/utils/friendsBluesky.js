// DD5's "You follow them on Bluesky" card (data-map §6.9): people you follow
// on Bluesky who use this app and whom you don't follow here yet, each with
// what they track ("Tracks climbing, sleep") and Follow.
//
// PURE. The screen hands in your Bluesky follows (the public Bluesky
// AppView's getFollows, newest first: services/friendsService.js) and their
// public trackers from the AppView (someone with one uses the app); this
// file picks and words them. Nobody is coloured or scored (spec §2.3, §2.5).

/** How many people the card lists at most. */
export const SUGGEST_MAX = 3

/**
 * A tracker's name as it reads mid-sentence: "Sleep" → "sleep", "Guitar
 * practice" → "guitar practice"; a name that starts with an acronym or a
 * capitalised word inside ("BJJ", "MyFitnessPal") keeps its case.
 */
export function midSentence(name) {
  const n = String(name || '').trim()
  if (!n) return ''
  const first = n.split(/\s+/)[0]
  const rest = first.slice(1)
  if (rest && rest !== rest.toLowerCase()) return n
  return n.charAt(0).toLowerCase() + n.slice(1)
}

/**
 * "Tracks climbing, sleep" from their public tracker names, oldest first as
 * the AppView gives them, a name only once (case aside), the first `max`
 * (a line, not an inventory: their profile lists the rest); '' with none.
 */
export function tracksLine(names = [], max = 2) {
  const seen = new Set()
  const list = []
  for (const raw of names || []) {
    const w = midSentence(typeof raw === 'string' ? raw : raw?.name)
    const key = w.toLowerCase()
    if (!w || seen.has(key)) continue
    seen.add(key)
    list.push(w)
  }
  return list.length ? `Tracks ${list.slice(0, max).join(', ')}` : ''
}

/**
 * The people the card lists: `[{ did, handle, displayName, avatar, line }]`,
 * the ones with the most public trackers first (the most to see), then in
 * your Bluesky follow order (newest first). Left out: you, anyone you
 * already follow here (`following`, a Set of DIDs), anyone either side of a
 * block (`blocked`), and anyone with no public tracker (they don't use the
 * app, as far as anyone can tell). `trackersByDid` is a Map of DID →
 * `[{ name }]`.
 */
export function blueskySuggestions({ follows = [], trackersByDid = new Map(), viewerDid = null, following = new Set(), blocked = new Set(), max = SUGGEST_MAX } = {}) {
  const out = []
  const seen = new Set()
  for (const p of follows || []) {
    const did = p?.did
    if (!did || seen.has(did) || did === viewerDid || following.has(did) || blocked.has(did)) continue
    seen.add(did)
    const trackers = trackersByDid.get(did) || []
    const line = tracksLine(trackers)
    if (!line) continue
    out.push({ did, handle: p.handle || '', displayName: p.displayName || '', avatar: p.avatar || '', line, n: trackers.length, at: out.length })
  }
  return out
    .sort((a, b) => b.n - a.n || a.at - b.at)
    .slice(0, max)
    .map(({ n, at, ...p }) => p)
}
