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

// A GIF's blocks (GIF89a). Only these go up: the frames, each frame's
// graphic control block (its delay, disposal and transparent colour) and
// the loop count. A comment block, a plain-text block and every other
// application block can hold anything: XMP (which can carry the photo's
// location, the author and the software that wrote it), a colour profile
// naming the device, free text.
const GIF_TRAILER = 0x3b
const GIF_IMAGE = 0x2c
const GIF_EXTENSION = 0x21
const GIF_GRAPHIC_CONTROL = 0xf9
const GIF_PLAIN_TEXT = 0x01
const GIF_APPLICATION = 0xff
const GIF_LOOP_APPS = new Set(['NETSCAPE2.0', 'ANIMEXTS1.0'])

const ascii = (b, from, to) => String.fromCharCode(...b.subarray(from, to))
const colourTable = (packed) => (packed & 0x80 ? 3 * (1 << ((packed & 7) + 1)) : 0)

// The index past a run of sub-blocks starting at `at` (past the zero-length
// one that ends them), or -1 when the bytes run out first.
function pastSubBlocks(b, at) {
  for (let i = at; i < b.length; i += 1 + b[i]) if (b[i] === 0) return i + 1
  return -1
}

// A GIF's bytes with every block but the pixels, the timing and the loop
// count cut out, byte for byte otherwise, so an animation keeps its frames:
// the same `bytes` when there is nothing to cut, a new array when there was,
// and null for anything that does not read as a whole GIF (a missing
// trailer, a block that is not a GIF block), which is redrawn instead. A
// loop block keeps only its count; a plain-text block goes with the graphic
// control block that was for it; bytes after the trailer go.
export function gifWithoutMetadata(bytes) {
  const b = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes || [])
  if (b.length < 13 || !/^GIF8[79]a$/.test(ascii(b, 0, 6))) return null
  const head = 13 + colourTable(b[10])
  if (head > b.length) return null
  const out = [b.subarray(0, head)]
  let cut = false
  let control = null // a graphic control block, until the image it is for
  for (let at = head; at < b.length; ) {
    const tag = b[at]
    if (tag === GIF_TRAILER) {
      if (control || at + 1 < b.length) cut = true
      if (!cut) return b
      out.push(b.subarray(at, at + 1))
      const all = new Uint8Array(out.reduce((n, p) => n + p.length, 0))
      let i = 0
      for (const p of out) {
        all.set(p, i)
        i += p.length
      }
      return all
    }
    if (tag === GIF_IMAGE) {
      const data = at + 10 + colourTable(b[at + 9]) + 1 // the descriptor, its colour table, the LZW code size
      const end = data <= b.length ? pastSubBlocks(b, data) : -1
      if (end < 0) return null
      if (control) out.push(control)
      control = null
      out.push(b.subarray(at, end))
      at = end
      continue
    }
    if (tag !== GIF_EXTENSION || at + 2 > b.length) return null
    const label = b[at + 1]
    const end = pastSubBlocks(b, at + 2)
    if (end < 0) return null
    if (label === GIF_GRAPHIC_CONTROL) {
      // Four bytes, one sub-block; anything more is kept out.
      if (control) cut = true
      if (b[at + 2] >= 4 && at + 7 <= b.length) {
        control = end === at + 8 && b[at + 2] === 4 ? b.subarray(at, end) : Uint8Array.of(GIF_EXTENSION, GIF_GRAPHIC_CONTROL, 4, ...b.subarray(at + 3, at + 7), 0)
        if (control.length !== end - at) cut = true
      } else {
        control = null
        cut = true
      }
    } else if (label === GIF_APPLICATION && b[at + 2] === 11 && GIF_LOOP_APPS.has(ascii(b, at + 3, at + 14)) && b[at + 14] === 3 && b[at + 15] === 1) {
      // The loop count (one sub-block: 1, then the count) and nothing after it.
      if (end === at + 19) out.push(b.subarray(at, end))
      else {
        out.push(Uint8Array.of(...b.subarray(at, at + 18), 0))
        cut = true
      }
    } else {
      if (label === GIF_PLAIN_TEXT) control = null
      cut = true
    }
    at = end
  }
  return null
}

// May a small file keep its format? Blobs are public, so it goes up only
// without its metadata: a PNG with no metadata chunk (`bytes`, its
// contents) as it is, and a GIF as gifWithoutMetadata cuts it, which keeps
// its frames (one whose bytes don't read as a GIF is redrawn). A JPEG, HEIC
// or WebP can carry EXIF (a GPS location, the device, the time) and is
// always redrawn, which keeps the pixels only.
export function keepsOriginal(type, bytes) {
  if (type === 'image/gif') return bytes == null || gifWithoutMetadata(bytes) !== null
  if (type === 'image/png') return !pngHasMetadata(bytes)
  return false
}

// Downscale/re-encode a picked file so it fits the blob cap and carries no
// metadata. Photos become JPEG (long edge ≤2048px, quality stepped down
// until it fits); a PNG, a WebP or a GIF is first tried as a PNG, so one
// with transparency keeps it when it still fits (a redrawn GIF is its first
// frame); a small PNG with no metadata passes through untouched, and a
// small GIF goes up without its metadata blocks, every frame kept
// (keepsOriginal).
export async function prepareImage(file) {
  if (file.size <= MAX_BYTES && (file.type === 'image/png' || file.type === 'image/gif')) {
    const bytes = new Uint8Array(await file.arrayBuffer())
    if (file.type === 'image/gif') {
      const clean = gifWithoutMetadata(bytes)
      if (clean === bytes) return file
      if (clean) return new Blob([clean], { type: 'image/gif' })
    } else if (keepsOriginal(file.type, bytes)) return file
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
  if (file.type === 'image/png' || file.type === 'image/webp' || file.type === 'image/gif') {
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
