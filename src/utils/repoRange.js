// What a repo holds under one collection, told from the repo's own tree.
//
// A repo is a tree of keys, `collection/rkey` in order, each to the hash of its
// record, and each branch is named by the hash of what is in it (a Merkle
// search tree: the repository specification, atproto.com/specs/repository). So
// what a collection holds can be told from the branches it is in, without its
// records: one added, edited or taken out changes a hash, and a record of any
// other collection changes none of this one's.
//
// `com.atproto.sync.getRecord` answers for one key with the commit and the
// branches from the top down to where that key is, or would be. Asked for the
// lowest key a collection can have and for the highest (EDGES), the two
// answers hold every branch that lies across an edge of the collection. What
// is left of it is there as the hashes of whole branches.
//
// Pure, its only input the two answers (CAR files). The hashes aren't worked
// out again: the host that is asked is the one whose lists are believed
// (services/ownRepo.js).

/** The rkeys to ask for, lowest and highest: no valid rkey is below `-`, and one above `~` is beside it in the same answer. */
export const EDGES = ['-', '~']

const utf8 = new TextDecoder()
// Far deeper than any tree of a repo, which has about 4 keys to a branch.
const DEEPEST = 64

class Link {
  constructor(bytes) {
    this.id = Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('')
  }
}

// Bytes read from the front. What isn't there, or isn't what a commit and a
// branch are made of, throws.
class Bytes {
  constructor(bytes) {
    this.left = bytes
  }
  take(n) {
    if (n > this.left.length) throw new Error('The answer ends early')
    const taken = this.left.subarray(0, n)
    this.left = this.left.subarray(n)
    return taken
  }
  varint() {
    for (let n = 0, place = 1; place < 2 ** 49; place *= 128) {
      const [b] = this.take(1)
      n += (b & 127) * place
      if (b < 128) return n
    }
    throw new Error('Not a length')
  }
  // A CID as a CAR names a block: its version, what it is, which hash, how long.
  link() {
    const from = this.left
    for (let i = 0; i < 3; i++) this.varint()
    this.take(this.varint())
    return new Link(from.subarray(0, from.length - this.left.length))
  }
  // One DAG-CBOR value.
  value() {
    const [head] = this.take(1)
    const kind = head >> 5
    let n = head & 31
    if (kind === 7 && n >= 20 && n <= 22) return [false, true, null][n - 20]
    if (kind === 7 || n > 27) throw new Error('Not a value a repo’s tree has')
    if (n > 23) n = this.take(2 ** (n - 24)).reduce((sum, b) => sum * 256 + b, 0)
    if (kind === 0) return n
    if (kind === 1) return -1 - n
    if (kind === 2) return this.take(n)
    if (kind === 3) return utf8.decode(this.take(n))
    if (kind === 4) return Array.from({ length: n }, () => this.value())
    if (kind === 6) return new Link(this.value().subarray(1))
    const map = new Map()
    for (let i = 0; i < n; i++) map.set(this.value(), this.value())
    return Object.fromEntries(map)
  }
}

/**
 * What `did`'s repo holds under `collection`: `{ rev, held }`, the revision of
 * the commit the answers are from, and the collection's records and branches
 * in order, as one list of texts. Two such lists are the same only when the
 * collection is, record for record. Null where the answers aren't of one
 * commit (something was written between the two); throws where they aren't
 * answers.
 */
export function repoRange(answers, did, collection) {
  const blocks = new Map()
  let top = null
  for (const bytes of answers) {
    const car = new Bytes(bytes)
    const { id } = new Bytes(car.take(car.varint())).value().roots[0]
    if (top && top !== id) return null
    top = id
    while (car.left.length) {
      const block = new Bytes(car.take(car.varint()))
      blocks.set(block.link().id, block)
    }
  }
  const commit = new Bytes(blocks.get(top).left).value()
  if (commit.did !== did || typeof commit.rev !== 'string') throw new Error('Not that repo’s commit')

  // `/` is the character before `0`: from the one to the other is every key
  // of the collection, and nothing else.
  const [from, to] = [`${collection}/`, `${collection}0`]
  const held = []
  // A branch holds only keys between `after` and `before` (null: no end).
  const walk = (link, after, before, depth) => {
    if (!link || (before !== null && before <= from) || (after !== null && after >= to)) return
    const block = blocks.get(link.id)
    if (!block) {
      held.push(link.id)
      return
    }
    if (depth > DEEPEST) throw new Error('Not a tree')
    const { l, e } = new Bytes(block.left).value()
    // A key is written as how much of the one before it it begins with, and the rest.
    const keys = []
    for (const { p, k } of e) keys.push((keys.at(-1) || '').slice(0, p) + utf8.decode(k))
    if (keys.some((k, i) => (i ? k <= keys[i - 1] : after !== null && k <= after))) throw new Error('Not in order')
    walk(l, after, keys[0] ?? before, depth + 1)
    keys.forEach((key, i) => {
      if (key >= from && key < to) held.push(`${key} ${e[i].v.id}`)
      walk(e[i].t, key, keys[i + 1] ?? before, depth + 1)
    })
  }
  walk(commit.data, null, null, 0)
  return { rev: commit.rev, held }
}
