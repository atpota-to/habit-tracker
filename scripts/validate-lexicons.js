// Lightweight sanity check for the to.atpota.tracker.* lexicons.
// Not a full lexicon validator — just catches obvious mistakes before commit.
import { readdirSync, readFileSync } from 'node:fs'
import { join, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const dir = join(root, 'lexicons')

let errors = 0
const files = readdirSync(dir).filter((f) => f.endsWith('.json'))
for (const f of files) {
  const path = join(dir, f)
  let doc
  try {
    doc = JSON.parse(readFileSync(path, 'utf8'))
  } catch (e) {
    console.error(`✗ ${f}: invalid JSON — ${e.message}`)
    errors++
    continue
  }
  const problems = []
  if (doc.lexicon !== 1) problems.push('lexicon must be 1')
  if (!doc.id || !doc.id.startsWith('to.atpota.tracker.')) problems.push('id must start with to.atpota.tracker.')
  if (`${doc.id}.json` !== f) problems.push(`filename should match id (${doc.id}.json)`)
  const main = doc.defs && doc.defs.main
  // Two shapes live in this directory: record lexicons (the tracker data model)
  // and `space` type declarations (atproto Spaces, proposal 0016 — the NSID a
  // permissioned space is addressed by). They validate differently.
  if (!main || (main.type !== 'record' && main.type !== 'space')) {
    problems.push('defs.main.type must be "record" or "space"')
  } else if (main.type === 'space') {
    if (!main.key) problems.push('defs.main.key is required')
    if (typeof main.name !== 'string' || !main.name.trim()) {
      problems.push('space declarations need a human-readable `name` (shown on the OAuth consent screen)')
    }
    if (!Array.isArray(main.collections) || main.collections.length === 0) {
      problems.push('space declarations need a non-empty `collections` array')
    } else if (main.collections.includes('*')) {
      problems.push('`collections` may not contain a wildcard')
    } else {
      const bad = main.collections.filter((c) => typeof c !== 'string' || c.split('.').length < 3)
      if (bad.length) problems.push(`collections must be NSIDs (bad: ${bad.join(', ')})`)
    }
  } else {
    if (!main.key) problems.push('defs.main.key is required')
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

// Parity: shared defs that must be byte-identical across the trackers that
// carry them (a convention until now; asserted here). #goal and #cadence on
// every substrate with a goal; #metric (D-26, P8.2) on number, time and
// dataset only, with `metrics` (at most 8) on those three records.
function readLexicon(name) {
  try {
    return JSON.parse(readFileSync(join(dir, `to.atpota.tracker.${name}.json`), 'utf8'))
  } catch {
    return null
  }
}
function parity(def, names) {
  const seen = names.map((n) => [n, JSON.stringify(readLexicon(n)?.defs?.[def] ?? null)])
  const [first] = seen
  const off = seen.filter(([, s]) => s !== first[1] || s === 'null').map(([n]) => n)
  if (off.length) {
    console.error(`✗ #${def} differs or is missing in: ${off.join(', ')} (it must be identical across ${names.join(', ')})`)
    errors += off.length
  } else console.log(`✓ #${def} identical across ${names.join(', ')}`)
}
parity('goal', ['number', 'time', 'list', 'dataset', 'game'])
parity('cadence', ['number', 'time', 'list', 'dataset', 'game'])
parity('metric', ['number', 'time', 'dataset'])
for (const n of ['number', 'time', 'dataset']) {
  const m = readLexicon(n)?.defs?.main?.record?.properties?.metrics
  if (!m || m.type !== 'array' || m.maxLength !== 8 || m.items?.ref !== '#metric') {
    console.error(`✗ ${n}: record.properties.metrics must be an array of #metric, at most 8`)
    errors++
  }
}
for (const n of ['list', 'game', 'project']) {
  const doc = readLexicon(n)
  if (doc?.defs?.metric || doc?.defs?.main?.record?.properties?.metrics) {
    console.error(`✗ ${n}: carries metrics, which only number, time and dataset take`)
    errors++
  }
}

if (errors) {
  console.error(`\n${errors} problem(s) found.`)
  process.exit(1)
}
console.log(`\nAll ${files.length} lexicons OK.`)
