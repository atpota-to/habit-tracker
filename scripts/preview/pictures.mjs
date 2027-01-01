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
// shoot.mjs asks pictureAnswer() first; anything that isn't 200 is a problem.
import { createHash } from 'node:crypto'
import { crc32, deflateSync } from 'node:zlib'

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

/** What the picture server at `url` answers, or null where it isn't one of them. */
export function pictureAnswer(url) {
  if (url.hostname === 'i.gr-assets.com') {
    const m = /^(\d+)(?:\._(SY75|SY800|SX318)_)?\.jpg$/.exec(url.href.startsWith(COVERS) ? url.href.slice(COVERS.length) : '')
    if (!m) return unknown(404)
    const [w, h] = { SY75: [50, 75], SY800: [533, 800], SX318: [318, 477] }[m[2]] || [1600, 2400]
    return picture(m[1], w, h)
  }
  return null
}
