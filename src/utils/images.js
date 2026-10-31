// Image handling for logbook entries: client-side downscale before upload (the
// entry lexicon caps each blob at 1MB), blob upload through the OAuth agent,
// and public getBlob URLs for display (blobs are world-readable on the owner's
// PDS, like every other record).

import { resolvePdsEndpoint } from './didResolver.js'

export const MAX_ENTRY_IMAGES = 4
const MAX_EDGE = 2048
const MAX_BYTES = 950_000 // headroom under the lexicon's 1MB cap
const JPEG_QUALITIES = [0.85, 0.7, 0.55, 0.4]

// PNG chunks that hold more than pixels: EXIF (which can carry a location),
// the text chunks (where XMP sits), the time it was saved, and C2PA content
// credentials (which can name who made it).
const PNG_METADATA = new Set(['eXIf', 'tEXt', 'iTXt', 'zTXt', 'tIME', 'caBX'])
const PNG_SIGNATURE = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]

// Does a PNG's bytes hold a metadata chunk? True for anything that does not
// read as a whole PNG (no signature, or no IEND reached), so a file we cannot
// vouch for is redrawn.
export function pngHasMetadata(bytes) {
  const b = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes || [])
  if (b.length < 8 || PNG_SIGNATURE.some((x, i) => b[i] !== x)) return true
  for (let at = 8; at + 8 <= b.length; ) {
    const len = ((b[at] << 24) | (b[at + 1] << 16) | (b[at + 2] << 8) | b[at + 3]) >>> 0
    const type = String.fromCharCode(b[at + 4], b[at + 5], b[at + 6], b[at + 7])
    if (PNG_METADATA.has(type)) return true
    if (type === 'IEND') return false
    at += 12 + len
  }
  return true
}

// May a small file go up as it is? Blobs are public, so only a format that
// carries no metadata does: a GIF, or a PNG with no metadata chunk (`bytes`,
// its contents). A JPEG, HEIC or WebP can carry EXIF (a GPS location, the
// device, the time) and is always redrawn, which keeps the pixels only.
export function keepsOriginal(type, bytes) {
  if (type === 'image/gif') return true
  if (type === 'image/png') return !pngHasMetadata(bytes)
  return false
}

// Downscale/re-encode a picked file so it fits the blob cap and carries no
// metadata. Photos become JPEG (long edge ≤2048px, quality stepped down
// until it fits); a PNG or a WebP is first tried as a PNG, so one with
// transparency keeps it when it still fits; a small GIF, or a small PNG
// with no metadata, passes through untouched (keepsOriginal).
export async function prepareImage(file) {
  if (file.size <= MAX_BYTES) {
    const bytes = file.type === 'image/png' ? new Uint8Array(await file.arrayBuffer()) : null
    if (keepsOriginal(file.type, bytes)) return file
  }
  // imageOrientation honors EXIF rotation so re-encoded photos don't flip.
  const bitmap = await createImageBitmap(file, { imageOrientation: 'from-image' })
  const scale = Math.min(1, MAX_EDGE / Math.max(bitmap.width, bitmap.height))
  const w = Math.max(1, Math.round(bitmap.width * scale))
  const h = Math.max(1, Math.round(bitmap.height * scale))
  const canvas = document.createElement('canvas')
  canvas.width = w
  canvas.height = h
  canvas.getContext('2d').drawImage(bitmap, 0, 0, w, h)
  bitmap.close?.()
  const encode = (type, q) => new Promise((resolve) => canvas.toBlob(resolve, type, q))
  if (file.type === 'image/png' || file.type === 'image/webp') {
    const png = await encode('image/png')
    if (png && png.size <= MAX_BYTES) return png
  }
  for (const q of JPEG_QUALITIES) {
    const blob = await encode('image/jpeg', q)
    if (blob && blob.size <= MAX_BYTES) return blob
  }
  throw new Error('That image is too large even after resizing.')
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
    const res = await agent.uploadBlob(bytes, { encoding: prepared.type || 'image/jpeg' })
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
// avatar/banner and anything else that embeds one blob directly). Like
// uploadEntryImages this needs a live connection — the record can only be
// written once we hold the server's blob ref.
export async function uploadBlobImage(oauthClient, file) {
  const agent = oauthClient?.agent
  if (!agent?.uploadBlob) throw new Error('Not signed in.')
  const prepared = await prepareImage(file)
  const bytes = new Uint8Array(await prepared.arrayBuffer())
  const res = await agent.uploadBlob(bytes, { encoding: prepared.type || 'image/jpeg' })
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
// A failed resolution (offline, a PLC directory blip) is kept only briefly,
// so that person's photos load once the network is back.
const _pdsCache = new Map()
const PDS_RETRY_MS = 30_000
async function pdsFor(did) {
  const hit = _pdsCache.get(did)
  if (hit && !(hit.failedAt && Date.now() - hit.failedAt >= PDS_RETRY_MS)) return hit.p
  const entry = { p: null, failedAt: 0 }
  entry.p = resolvePdsEndpoint(did)
    .then(({ pdsEndpoint }) => pdsEndpoint || null)
    .catch(() => null)
    .then((pds) => {
      if (!pds) entry.failedAt = Date.now()
      return pds
    })
  _pdsCache.set(did, entry)
  return entry.p
}

// Public, unauthenticated display URL for an attached image.
export async function resolveImageUrl(did, img) {
  const cid = imageCid(img)
  if (!did || !cid) return null
  const pds = await pdsFor(did)
  if (!pds) return null
  return `${pds}/xrpc/com.atproto.sync.getBlob?did=${encodeURIComponent(did)}&cid=${encodeURIComponent(cid)}`
}
