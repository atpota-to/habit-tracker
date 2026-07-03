// Image handling for logbook entries: client-side downscale before upload (the
// entry lexicon caps each blob at 1MB), blob upload through the OAuth agent,
// and public getBlob URLs for display (blobs are world-readable on the owner's
// PDS, like every other record).

import { resolvePdsEndpoint } from './didResolver.js'

export const MAX_ENTRY_IMAGES = 4
const MAX_EDGE = 2048
const MAX_BYTES = 950_000 // headroom under the lexicon's 1MB cap
const JPEG_QUALITIES = [0.85, 0.7, 0.55, 0.4]

// Downscale/re-encode a picked file so it fits the blob cap. Photos become
// JPEG (long edge ≤2048px, quality stepped down until it fits); files already
// small enough pass through untouched so GIFs/PNGs keep their format.
export async function prepareImage(file) {
  if (file.size <= MAX_BYTES && file.type !== 'image/heic' && file.type !== 'image/heif') {
    return file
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
  for (const q of JPEG_QUALITIES) {
    const blob = await new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', q))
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
const _pdsCache = new Map()
async function pdsFor(did) {
  if (_pdsCache.has(did)) return _pdsCache.get(did)
  const p = resolvePdsEndpoint(did)
    .then(({ pdsEndpoint }) => pdsEndpoint)
    .catch(() => null)
  _pdsCache.set(did, p)
  return p
}

// Public, unauthenticated display URL for an attached image.
export async function resolveImageUrl(did, img) {
  const cid = imageCid(img)
  if (!did || !cid) return null
  const pds = await pdsFor(did)
  if (!pds) return null
  return `${pds}/xrpc/com.atproto.sync.getBlob?did=${encodeURIComponent(did)}&cid=${encodeURIComponent(cid)}`
}
