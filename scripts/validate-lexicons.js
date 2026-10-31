// Lightweight sanity check for the to.atpota.tracker.* lexicons.
// Not a full lexicon validator, just catches obvious mistakes before commit.
import { readdirSync, readFileSync } from 'node:fs'
import { join, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const dir = join(root, 'lexicons')

// A record key type a lexicon may declare (atproto's record-key types).
const RECORD_KEYS = /^(tid|nsid|any|literal:[A-Za-z0-9._:~-]+)$/
// A space's skey takes record-key syntax too; this app declares 'tid' (a group
// made here) or 'literal:self' (one per authority: your own, or a group host's).
const SPACE_KEYS = new Set(['tid', 'literal:self'])

let errors = 0
const files = readdirSync(dir).filter((f) => f.endsWith('.json'))
const docs = []
for (const f of files) {
  const path = join(dir, f)
  try {
    docs.push({ f, doc: JSON.parse(readFileSync(path, 'utf8')) })
  } catch (e) {
    console.error(`✗ ${f}: invalid JSON (${e.message})`)
    errors++
  }
}
// The record lexicons here, by id: a space may only declare collections that
// are records of this app (a typo would be a collection nothing can write).
const records = new Set(docs.filter(({ doc }) => doc?.defs?.main?.type === 'record').map(({ doc }) => doc.id))

for (const { f, doc } of docs) {
  const problems = []
  if (doc.lexicon !== 1) problems.push('lexicon must be 1')
  if (!doc.id || !doc.id.startsWith('to.atpota.tracker.')) problems.push('id must start with to.atpota.tracker.')
  if (`${doc.id}.json` !== f) problems.push(`filename should match id (${doc.id}.json)`)
  const main = doc.defs && doc.defs.main
  // Two shapes live in this directory: record lexicons (the tracker data model)
  // and `space` type declarations (atproto Spaces, proposal 0016: the NSID a
  // permissioned space is addressed by). They validate differently.
  if (!main || (main.type !== 'record' && main.type !== 'space')) {
    problems.push('defs.main.type must be "record" or "space"')
  } else if (main.type === 'space') {
    if (!main.key) problems.push('defs.main.key is required')
    else if (!SPACE_KEYS.has(main.key)) problems.push(`a space's key is "tid" or "literal:self" (got ${main.key})`)
    if (typeof main.name !== 'string' || !main.name.trim()) {
      problems.push('space declarations need a human-readable `name` (shown on the OAuth consent screen)')
    } else if (main.name.length > 64) {
      problems.push('a space `name` is a short label on the consent screen (64 characters at most)')
    }
    if (typeof main.description !== 'string' || !/not encryption/i.test(main.description)) {
      problems.push('a space `description` must say plainly that it is an access perimeter, not encryption')
    }
    if (!Array.isArray(main.collections) || main.collections.length === 0) {
      problems.push('space declarations need a non-empty `collections` array')
    } else if (main.collections.includes('*')) {
      problems.push('`collections` may not contain a wildcard')
    } else {
      const bad = main.collections.filter((c) => typeof c !== 'string' || c.split('.').length < 3)
      if (bad.length) problems.push(`collections must be NSIDs (bad: ${bad.join(', ')})`)
      const unknown = main.collections.filter((c) => typeof c === 'string' && !records.has(c))
      if (unknown.length) problems.push(`collections must be record lexicons in lexicons/ (unknown: ${unknown.join(', ')})`)
      const dupes = main.collections.filter((c, i) => main.collections.indexOf(c) !== i)
      if (dupes.length) problems.push(`a collection is listed twice (${dupes.join(', ')})`)
    }
  } else {
    if (!main.key) problems.push('defs.main.key is required')
    else if (!RECORD_KEYS.test(main.key)) problems.push(`defs.main.key is not a record key type (got ${main.key})`)
    const req = (main.record && main.record.required) || []
    if (!req.includes('createdAt')) problems.push('record.required must include createdAt')
  }
  if (problems.length) {
    console.error(`✗ ${f}: ${problems.join('; ')}`)
    errors += problems.length
  } else {
    console.log(`✓ ${f}`)
  }
}

if (errors) {
  console.error(`\n${errors} problem(s) found.`)
  process.exit(1)
}
console.log(`\nAll ${files.length} lexicons OK.`)
