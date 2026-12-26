// Writes app.bsky.feed.post records to the signed-in user's own Bluesky account,
// through the same BFF-proxied agent the rest of the app uses
// (oauthClient.agent.com.atproto.repo.*). Sign-in's base scope grants
// `repo:app.bsky.feed.post` for create and update (backend/lib/scopes.js):
// putRecord needs both, and the app never deletes a post.
//
// Posts do NOT ride the offline-first outbox: the outbox coalesces by
// did::collection::rkey (last-write-wins) and retries transparently, which is
// wrong for feed posts (each is a distinct record and a blind retry could
// double-post). Instead we generate our own TID rkey and putRecord it, so a
// retry with the same rkey is idempotent (overwrites the same post) rather than
// creating a duplicate. Callers await the result and surface their own toast.

import { generateRkey } from '../utils/tid.js'
import { buildRichText, clampPostText } from '../utils/richtext.js'

const BSKY_POST = 'app.bsky.feed.post'
// Bluesky PDS blob limit is ~1 MB; stay comfortably under it.
const MAX_THUMB_BYTES = 976 * 1024
// The card image is best effort: a slow or missing OG function never holds a
// post back longer than this.
const THUMB_WAIT_MS = 5000

// Best-effort: fetch a (same-origin) OG image and upload it as a blob so it can
// be a card thumbnail. Returns a blob ref or null (any failure → no thumb).
async function uploadImageFromUrl(agent, url) {
  try {
    const res = await fetch(url)
    if (!res.ok) return null
    const type = res.headers.get('content-type') || 'image/png'
    if (!/^image\//.test(type)) return null
    const bytes = new Uint8Array(await res.arrayBuffer())
    if (!bytes.length || bytes.length > MAX_THUMB_BYTES) return null
    const up = await agent.uploadBlob(bytes, { encoding: type })
    return up?.data?.blob || null
  } catch {
    return null
  }
}

// Low-level: create one post. `text` is plain; `facets`/`embed` are optional
// pre-built objects (see utils/richtext.js); `rkey` is the one an earlier try
// of the same post had. Returns { uri, rkey, cid }.
export async function createBskyPost(agent, did, { text, facets, embed, langs, rkey = generateRkey() } = {}) {
  if (!agent || !did) throw new Error('not signed in')
  const body = String(text || '').trim()
  if (!body) throw new Error('empty post')
  const record = {
    $type: BSKY_POST,
    text: body,
    createdAt: new Date().toISOString(),
    langs: langs && langs.length ? langs : ['en'],
  }
  if (facets && facets.length) record.facets = facets
  if (embed) record.embed = embed
  const res = await agent.com.atproto.repo.putRecord({ repo: did, collection: BSKY_POST, rkey, record })
  return { uri: res?.data?.uri || `at://${did}/${BSKY_POST}/${rkey}`, cid: res?.data?.cid || null, rkey }
}

// High-level: assemble a composed post from an editable plain-text `message`
// plus an appended list of `mentions` ({ did, handle }) and an optional link
// `embed`. The message stays a single plain segment and mentions are appended
// after it, so facet byte-offsets are computed exactly regardless of what the
// user typed. Clamps the message to leave room for the mention line. If
// `ogImageUrl` is given (and the embed has no thumb yet), the OG card is fetched
// and uploaded as the card image — best-effort, never blocks the post.
export async function sendComposedPost(agent, did, { message, mentions = [], embed, ogImageUrl, langs, rkey } = {}) {
  const clean = (mentions || []).filter((m) => m && m.did && m.handle)
  // The mention line as utils/richtext.js#postBudget counts it (the
  // composer's "N left"), so a message the composer accepts is never cut.
  const reserve = clean.length ? 2 + clean.reduce((n, m) => n + m.handle.length + 2, 0) : 0
  const body = clampPostText(String(message || '').trim(), Math.max(60, 300 - reserve))
  const segments = []
  if (clean.length) {
    segments.push({ text: body ? `${body}\n\n` : '' })
    // The space between mentions is plain text, so each facet spans exactly "@handle".
    clean.forEach((m, i) => {
      if (i) segments.push(' ')
      segments.push({ text: `@${m.handle}`, mention: m.did })
    })
  } else {
    segments.push({ text: body })
  }
  const { text, facets } = buildRichText(segments)
  let finalEmbed = embed
  if (ogImageUrl && embed?.external && !embed.external.thumb) {
    const thumb = await Promise.race([uploadImageFromUrl(agent, ogImageUrl), new Promise((r) => setTimeout(() => r(null), THUMB_WAIT_MS))])
    if (thumb) finalEmbed = { ...embed, external: { ...embed.external, thumb } }
  }
  return createBskyPost(agent, did, { text, facets, embed: finalEmbed, langs, rkey })
}
