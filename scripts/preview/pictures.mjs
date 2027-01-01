// The picture servers the app asks by an address it puts together itself, so
// that an address the real server wouldn't know fails the run rather than
// drawing something. Each picture is one flat colour of its own, a real PNG:
// the same pixels whatever size is asked for, so a shot doesn't change with it.
//
//   i.gr-assets.com   Goodreads' image server, where Bookhive's catalogue keeps
//     its covers (shoot.mjs's fake search): a cover at its own address, at 75 px
//     tall (`._SY75_`), and at the sizes a new book's is uploaded at
//     (services/libraryService.js#sizedCovers)
//
// and, under --pictures, where everyone has a Bluesky picture, Alex's profile
// here the same one (imported) and Mira's one of her own, and the library
// variant's books and films have their covers, all but one (addPictures):
//
//   cdn.bsky.app      Bluesky's picture host, at the sizes it has (PRESETS), of a
//     picture its owner's Bluesky profile or repo names
//   com.atproto.sync.getBlob   the whole file, on the host its owner's DID
//     document names: Alex's is then one of Bluesky's (socialNet.mjs#OWN_BSKY_PDS),
//     everyone else's isn't
//
// shoot.mjs asks makePictures()'s answer first; anything that isn't 200 is a
// problem.
import { createHash } from 'node:crypto'
import { crc32, deflateSync } from 'node:zlib'

import { OWN_BSKY_PDS, didDoc } from './socialNet.mjs'
import { SOCIAL_PDS } from './socialFixture.mjs'

const COVERS = 'https://i.gr-assets.com/images/S/compressed.photo.goodreads.com/books/1609095173i/'

/** A cover's two addresses, as the catalogue gives them; `n` is the harness's own number for the book. */
export const coverOf = (n) => ({ thumbnail: `${COVERS}${50000000 + n}._SY75_.jpg`, cover: `${COVERS}${50000000 + n}.jpg` })

const chunk = (type, data) => {
  const body = Buffer.concat([Buffer.from(type, 'latin1'), data])
  const out = Buffer.alloc(body.length + 8)
  out.writeUInt32BE(data.length, 0)
  body.copy(out, 4)
  out.writeUInt32BE(crc32(body), body.length + 4)
  return out
}

/** A PNG of one colour, told by `seed`. */
function flat(seed, width, height) {
  const head = Buffer.alloc(13)
  head.writeUInt32BE(width, 0)
  head.writeUInt32BE(height, 4)
  head.set([8, 3, 0, 0, 0], 8) // 8 bits a pixel, a palette
  // A mid tone, so it shows on both themes.
  const colour = Buffer.from([...createHash('sha1').update(seed).digest().subarray(0, 3)].map((b) => 70 + (b % 120)))
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', head),
    chunk('PLTE', colour),
    chunk('IDAT', deflateSync(Buffer.alloc((width + 1) * height))),
    chunk('IEND', Buffer.alloc(0)),
  ])
}

const picture = (seed, width, height) => ({
  status: 200,
  contentType: 'image/png',
  headers: { 'access-control-allow-origin': '*', 'cache-control': 'public, max-age=604800' },
  body: flat(seed, width, height),
})
const unknown = (status) => ({ status, contentType: 'text/plain', headers: { 'access-control-allow-origin': '*' }, body: '' })

/** What Goodreads' image server answers at `url`. */
function coverAnswer(url) {
  const m = /^(\d+)(?:\._(SY75|SY800|SX318)_)?\.jpg$/.exec(url.href.startsWith(COVERS) ? url.href.slice(COVERS.length) : '')
  if (!m) return unknown(404)
  const [w, h] = { SY75: [50, 75], SY800: [533, 800], SX318: [318, 477] }[m[2]] || [1600, 2400]
  return picture(m[1], w, h)
}

// ------------------------------------------------------------ --pictures

// The long edge of each size Bluesky's picture host has; a face is square.
const PRESETS = { avatar: 1000, avatar_thumbnail: 128, feed_thumbnail: 1000 }
const cidOf = (seed) => `bafkreipreview${createHash('sha1').update(seed).digest('hex')}`
const blobOf = (seed) => ({ $type: 'blob', ref: { $link: cidOf(seed) }, mimeType: 'image/jpeg', size: 182000 })

/** Someone's Bluesky picture, as the AppView and the session give it. */
export const faceOf = (did) => `https://cdn.bsky.app/img/avatar/plain/${did}/${cidOf(did)}`

/** Puts pictures in the records: Alex's (`fixture`, whose repo and snapshot share them) and the people's (`social`). */
export function addPictures(fixture, social = null) {
  const rows = (records, collection) => records?.[collection] || []
  for (const r of rows(fixture.records, 'app.ethogram.profile')) r.value.avatar = blobOf(fixture.did)
  for (const r of rows(fixture.records, 'buzz.bookhive.book')) if (r.value.title !== 'Infinite Jest') r.value.cover = blobOf(r.value.title)
  for (const c of ['social.popfeed.feed.log', 'social.popfeed.feed.listItem']) for (const r of rows(fixture.records, c)) r.value.poster = blobOf(r.value.title)
  const mira = [...(social?.directory.values() || [])].find((p) => p.key === 'mira')
  for (const r of rows(social?.repos[mira?.did], 'app.ethogram.profile')) r.value.avatar = blobOf('a picture of her own')
}

/**
 * What the picture servers answer: `(url) -> answer | null`, null where `url`
 * is none of theirs. `faces`: --pictures is on. `did`: the signed-in account,
 * `recordsOf(did)`: what a repo holds now, for the pictures it names.
 */
export function makePictures({ faces = false, did = null, recordsOf = () => [] } = {}) {
  const knows = (who, cid) => cid === cidOf(who) || JSON.stringify(recordsOf(who)).includes(`"${cid}"`)
  const shape = (who, cid, edge) => picture(cid, cid === cidOf(who) ? edge : Math.round((edge * 2) / 3), edge)
  return (url) => {
    if (url.hostname === 'i.gr-assets.com') return coverAnswer(url)
    if (!faces) return null
    if (url.hostname === 'cdn.bsky.app') {
      const [, , preset, plain, who, cid, ...rest] = url.pathname.split('/')
      if (!url.pathname.startsWith('/img/') || !PRESETS[preset] || plain !== 'plain' || rest.length || !cid || !knows(who, cid)) return unknown(400)
      return shape(who, cid, PRESETS[preset])
    }
    if (url.pathname === '/xrpc/com.atproto.sync.getBlob') {
      const who = url.searchParams.get('did')
      const cid = url.searchParams.get('cid')
      return url.origin === (who === did ? OWN_BSKY_PDS : SOCIAL_PDS) && knows(who, cid) ? shape(who, cid, 2048) : unknown(400)
    }
    if (did && url.hostname === 'plc.directory' && decodeURIComponent(url.pathname) === `/${did}`) return { status: 200, contentType: 'application/json', headers: { 'access-control-allow-origin': '*' }, body: JSON.stringify(didDoc({ did, handle: 'alexrivera.bsky.social' }, OWN_BSKY_PDS)) }
    return null
  }
}
