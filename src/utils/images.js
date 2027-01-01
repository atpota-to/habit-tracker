// Pictures for a record: each is drawn again before upload (the lexicons cap a
// blob at 1MB), then sent through the OAuth agent; and public getBlob URLs for
// display (a public record's blobs are world-readable on the owner's PDS; one
// only a record in a space names isn't: services/privatePhotos.js).

import { resolvePdsEndpoint } from './didResolver.js'
import { keptPictureUrl } from './keptPictures.js'

export const MAX_ENTRY_IMAGES = 4
const MAX_EDGE = 2048
// A see-through picture stops shrinking here, and goes on white instead.
const MIN_EDGE = 512
const MAX_BYTES = 950_000 // headroom under the lexicon's 1MB cap
// A person's or a group's face, for prepareImage: drawn at 76px at most, and a
// host gives nothing but the file it was sent, to everyone who sees it.
export const AVATAR = { edge: 512, bytes: 150_000 }
const QUALITIES = [0.85, 0.7, 0.55, 0.4]
// Formats that hold drawings and screenshots exactly, which stay exact as a PNG.
const EXACT = new Set(['image/png', 'image/gif'])

/** The file as a picture, the right way up; `<img>` reads what createImageBitmap won't (SVG). */
async function readPicture(file) {
  try {
    const bitmap = await createImageBitmap(file, { imageOrientation: 'from-image' })
    return { source: bitmap, width: bitmap.width, height: bitmap.height, done: () => bitmap.close?.() }
  } catch {}
  const url = URL.createObjectURL(file)
  const done = () => URL.revokeObjectURL(url)
  try {
    const img = new Image()
    img.src = url
    await img.decode()
    return { source: img, width: img.naturalWidth || MIN_EDGE, height: img.naturalHeight || MIN_EDGE, done }
  } catch {
    done()
    throw new Error('That image couldn’t be read. Try another.')
  }
}

/**
 * The picture on a canvas of its own, its long edge at most `edge`. Chrome
 * skips pixels when it shrinks one to less than half, which turns fine detail
 * into patterns that aren't there: `high` has it read them all.
 */
function draw({ source, width, height }, edge, quality = 'low') {
  const scale = Math.min(1, edge / Math.max(width, height))
  const canvas = document.createElement('canvas')
  canvas.width = Math.max(1, Math.round(width * scale))
  canvas.height = Math.max(1, Math.round(height * scale))
  const ctx = canvas.getContext('2d')
  ctx.imageSmoothingQuality = quality
  ctx.drawImage(source, 0, 0, canvas.width, canvas.height)
  return canvas
}

/** Does anything show through it? */
function isSeeThrough(canvas) {
  const { data } = canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height)
  for (let i = 3; i < data.length; i += 4) if (data[i] < 255) return true
  return false
}

/** The canvas as `type`, or null when it is too big or this browser can't write one (it answers with a PNG). */
async function encode(canvas, type, quality, bytes = MAX_BYTES) {
  const blob = await new Promise((resolve) => canvas.toBlob(resolve, type, quality))
  return blob && blob.type === type && blob.size <= bytes ? blob : null
}

async function firstThatFits(canvas, type, bytes) {
  for (const q of QUALITIES) {
    const blob = await encode(canvas, type, q, bytes)
    if (blob) return blob
  }
  return null
}

/**
 * A picked file ready to upload. Every picture is drawn again, a small one
 * too, so nothing the camera wrote goes up with it: a blob may be public, and a
 * photo's file says where it was taken. The long edge is at most 2048px and the
 * size under the cap. A PNG or GIF stays exact while it fits, one you can see
 * through stays see-through, and the rest are JPEGs, their quality stepped down
 * until they fit. Of an animation, its first frame is kept. `edge` and `bytes`
 * ask for less (AVATAR), so a photo kept as a PNG becomes a JPEG too; one you
 * can see through only has to fit under the cap, since a browser that writes no
 * WebP would put it on white to make it smaller.
 */
export async function prepareImage(file, { edge: longest = MAX_EDGE, bytes = MAX_BYTES } = {}) {
  const picture = await readPicture(file)
  try {
    const canvas = draw(picture, longest, longest < MAX_EDGE ? 'high' : 'low')
    const seeThrough = file.type !== 'image/jpeg' && isSeeThrough(canvas)
    if (seeThrough || EXACT.has(file.type)) {
      const exact = await encode(canvas, 'image/png', undefined, seeThrough ? MAX_BYTES : bytes)
      if (exact) return exact
    }
    if (seeThrough) {
      const webp = await firstThatFits(canvas, 'image/webp')
      if (webp) return webp
      for (let edge = longest; edge > MIN_EDGE; ) {
        edge = Math.round(edge / Math.SQRT2)
        const smaller = await encode(draw(picture, edge), 'image/png')
        if (smaller) return smaller
      }
      const ctx = canvas.getContext('2d')
      ctx.globalCompositeOperation = 'destination-over'
      ctx.fillStyle = 'white'
      ctx.fillRect(0, 0, canvas.width, canvas.height)
    }
    const jpeg = (await firstThatFits(canvas, 'image/jpeg', bytes)) || (await firstThatFits(canvas, 'image/jpeg', MAX_BYTES))
    if (jpeg) return jpeg
    throw new Error('That image is too large even after resizing.')
  } finally {
    picture.done()
  }
}

// Upload prepared images and return the lexicon-shaped array for the entry
// record: [{ image: <blob ref>, alt? }]. Requires a live connection — blob
// uploads can't ride the offline outbox (the record needs the server's ref).
export async function uploadEntryImages(oauthClient, drafts) {
  const agent = oauthClient?.agent
  if (!agent?.uploadBlob) throw new Error('Not signed in.')
  const out = []
  for (const d of drafts) {
    const prepared = await prepareImage(d.file)
    const bytes = new Uint8Array(await prepared.arrayBuffer())
    const res = await agent.uploadBlob(bytes, { encoding: prepared.type })
    const blob = res?.data?.blob
    if (!blob) throw new Error('Upload failed.')
    const img = { image: blob }
    const alt = String(d.alt || '').trim()
    if (alt) img.alt = alt
    out.push(img)
  }
  return out
}

// Upload a single prepared image and return its raw blob ref (for profile
// avatar/banner and anything else that embeds one blob directly), at `size`
// (AVATAR) where it is a small one. Like
// uploadEntryImages this needs a live connection — the record can only be
// written once we hold the server's blob ref.
export async function uploadBlobImage(oauthClient, file, size) {
  const agent = oauthClient?.agent
  if (!agent?.uploadBlob) throw new Error('Not signed in.')
  const prepared = await prepareImage(file, size)
  const bytes = new Uint8Array(await prepared.arrayBuffer())
  const res = await agent.uploadBlob(bytes, { encoding: prepared.type })
  const blob = res?.data?.blob
  if (!blob) throw new Error('Upload failed.')
  return blob
}

// The CID string inside a blob ref, tolerating both the JSON wire shape
// ({ ref: { $link } }) and typed refs.
export function imageCid(img) {
  const ref = img?.image?.ref
  if (!ref) return null
  if (typeof ref === 'string') return ref
  if (ref.$link) return ref.$link
  return ref.toString?.() || null
}

// did -> PDS endpoint, cached (profile timelines resolve the same DID a lot).
// A lookup that failed is not kept: the next picture of theirs asks again.
const _pdsCache = new Map()
async function pdsFor(did) {
  if (_pdsCache.has(did)) return _pdsCache.get(did)
  const p = resolvePdsEndpoint(did)
    .then(({ pdsEndpoint }) => pdsEndpoint)
    .catch(() => {
      _pdsCache.delete(did)
      return null
    })
  _pdsCache.set(did, p)
  return p
}

// Public, unauthenticated display URL for an attached image. Where its host
// can't be found (offline), the one this device keeps of it, or null.
export async function resolveImageUrl(did, img) {
  const cid = imageCid(img)
  if (!did || !cid) return null
  const pds = await pdsFor(did)
  if (!pds) return keptPictureUrl(did, cid)
  return `${pds}/xrpc/com.atproto.sync.getBlob?did=${encodeURIComponent(did)}&cid=${encodeURIComponent(cid)}`
}
