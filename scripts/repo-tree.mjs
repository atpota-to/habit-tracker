// A repo's tree, for the checks that fake a host: what
// `com.atproto.sync.getRecord` answers, as the reference host builds it (a
// Merkle search tree in DAG-CBOR, in a CAR). Only what a tree and a commit are
// made of can be encoded; a signature is a few zeros, since nobody here looks
// at one.
import { createHash } from 'node:crypto'

const sha256 = (bytes) => createHash('sha256').update(bytes).digest()
const concat = (parts) => Buffer.concat(parts.map((p) => Buffer.from(p)))

const head = (kind, n) => {
  if (n < 24) return [(kind << 5) | n]
  if (n < 256) return [(kind << 5) | 24, n]
  if (n < 65536) return [(kind << 5) | 25, n >> 8, n & 255]
  return [(kind << 5) | 26, (n >>> 24) & 255, (n >>> 16) & 255, (n >>> 8) & 255, n & 255]
}
class Cid {
  constructor(bytes) {
    this.bytes = bytes
  }
}
const cidOf = (block) => new Cid(concat([[1, 0x71, 0x12, 0x20], sha256(block)]))
const cbor = (v) => {
  if (v === null) return Buffer.from([0xf6])
  if (typeof v === 'number') return Buffer.from(head(0, v))
  if (typeof v === 'string') return concat([head(3, Buffer.byteLength(v)), Buffer.from(v)])
  if (v instanceof Cid) return concat([[0xd8, 42], head(2, v.bytes.length + 1), [0], v.bytes])
  if (v instanceof Uint8Array) return concat([head(2, v.length), v])
  if (Array.isArray(v)) return concat([head(4, v.length), ...v.map(cbor)])
  const keys = Object.keys(v).sort((a, b) => a.length - b.length || (a < b ? -1 : 1))
  return concat([head(5, keys.length), ...keys.flatMap((k) => [cbor(k), cbor(v[k])])])
}
const varint = (n) => (n < 128 ? [n] : [(n & 127) | 128, ...varint(Math.floor(n / 128))])
const section = (bytes) => concat([varint(bytes.length), bytes])

// How high a key stands: the pairs of zero bits its hash begins with.
const heights = new Map()
const heightOf = (key) => {
  if (!heights.has(key)) {
    const bits = [...sha256(key)].map((b) => b.toString(2).padStart(8, '0')).join('')
    heights.set(key, Math.floor((bits.match(/^0*/)[0].length) / 2))
  }
  return heights.get(key)
}

/**
 * The repo of `did` at `rev`, holding `records`: [[`collection/rkey`, anything
 * that says which version], …]. `proof(key)` is the host's answer for one key,
 * there or not.
 */
export function repoTree(did, rev, records) {
  const all = records.map(([key, version]) => [key, cidOf(Buffer.from(`${key} ${version}`))]).sort((a, b) => (a[0] < b[0] ? -1 : 1))
  // A branch of these records at this height: its block, and the branches in it.
  const branch = (list, height) => {
    if (!list.length) return null
    const at = list.map(([key], i) => (heightOf(key) === height ? i : -1)).filter((i) => i >= 0)
    const gaps = [-1, ...at].map((i, n) => branch(list.slice(i + 1, at[n] ?? list.length), height - 1))
    let before = ''
    const e = at.map((i, n) => {
      const [key, v] = list[i]
      let p = 0
      while (p < before.length && before[p] === key[p]) p++
      before = key
      return { p, k: Buffer.from(key.slice(p)), v, t: gaps[n + 1]?.cid ?? null }
    })
    const block = cbor({ l: gaps[0]?.cid ?? null, e })
    return { cid: cidOf(block), block, keys: at.map((i) => list[i][0]), gaps }
  }
  const top = branch(all, Math.max(0, ...all.map(([key]) => heightOf(key)))) || { cid: cidOf(cbor({ l: null, e: [] })), block: cbor({ l: null, e: [] }), keys: [], gaps: [null] }
  const commit = cbor({ did, rev, data: top.cid, prev: null, version: 3, sig: Buffer.alloc(8) })
  const root = cidOf(commit)
  return {
    data: top.cid.bytes,
    proof(key) {
      const blocks = [[root, commit]]
      for (let b = top; b; b = b.keys.includes(key) ? null : b.gaps[b.keys.filter((k) => k < key).length]) blocks.push([b.cid, b.block])
      return concat([section(cbor({ roots: [root], version: 1 })), ...blocks.map(([cid, block]) => section(concat([cid.bytes, block])))])
    },
  }
}
