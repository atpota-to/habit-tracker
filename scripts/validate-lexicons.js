// Lightweight sanity check for the app.ethogram.* lexicons.
// Not a full lexicon validator — just catches obvious mistakes before commit.
//
//   node scripts/validate-lexicons.js [folder]   (lexicons/ unless one is given)
import { readdirSync, readFileSync } from 'node:fs'
import { join, dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const dir = process.argv[2] ? resolve(process.argv[2]) : join(root, 'lexicons')

// What a field may be. atproto has no float: a decimal is an integer with its
// `scale` beside it (src/utils/scale.js), and a schema saying "float" or
// "number" describes a record no host would take.
const FIELD_TYPES = new Set(['boolean', 'integer', 'string', 'bytes', 'cid-link', 'blob', 'array', 'object', 'ref', 'union', 'unknown', 'token'])
const FLOATS = new Set(['float', 'double', 'decimal', 'number'])
// Everything wrong with the types under a definition, at any depth.
function typeProblems(node, where) {
  const type = node?.type
  if (!FIELD_TYPES.has(type)) return [`${where}: ${type === undefined ? 'has no type' : `"${type}" is not a lexicon type`}${FLOATS.has(type) ? ' (atproto has no floats: use an integer, with its scale beside it)' : ''}`]
  if (type === 'object') return Object.entries(node.properties || {}).flatMap(([key, v]) => typeProblems(v, `${where}.${key}`))
  if (type === 'array') return typeProblems(node.items, `${where}[]`)
  if (type !== 'integer') return []
  return ['minimum', 'maximum', 'default', 'const', 'enum'].filter((k) => k in node && ![node[k]].flat().every(Number.isSafeInteger)).map((k) => `${where}: ${k} must be a whole number`)
}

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
  if (!doc.id || !doc.id.startsWith('app.ethogram.')) problems.push('id must start with app.ethogram.')
  if (`${doc.id}.json` !== f) problems.push(`filename should match id (${doc.id}.json)`)
  const main = doc.defs && doc.defs.main
  // Three shapes live in this directory: record lexicons (the tracker data
  // model), `space` type declarations (atproto Spaces, proposal 0016 — the NSID
  // a permissioned space is addressed by) and permission sets (what a sign-in
  // asks for, as one titled line). They validate differently.
  if (!main || !['record', 'space', 'permission-set'].includes(main.type)) {
    problems.push('defs.main.type must be "record", "space" or "permission-set"')
  } else if (main.type === 'permission-set') {
    if (!main.title?.trim() || !main.detail?.trim()) problems.push('a permission set needs a `title` and a `detail` (the consent page shows them)')
    if (!Array.isArray(main.permissions) || !main.permissions.length) problems.push('a permission set needs `permissions`')
    for (const p of main.permissions || []) {
      if (p.type !== 'permission' || !['repo', 'space'].includes(p.resource)) problems.push('each permission is of type "permission", for "repo" or "space"')
      // The namespace rule: a set names only what is under its own group.
      const names = p.resource === 'space' ? [p.spaceType] : p.collection || []
      if (!names.length || names.some((n) => !String(n).startsWith('app.ethogram.'))) problems.push('a permission may only name app.ethogram.* (no wildcards)')
    }
  } else if (main.type === 'space') {
    if (!main.key) problems.push('defs.main.key is required')
    if (typeof main.title !== 'string' || !main.title.trim() || main.title.length > 64) {
      problems.push('space declarations need a human-readable `title` of at most 64 characters (shown on the OAuth consent screen)')
    }
    if ('name' in main) problems.push('space declarations have a `title`, not a `name` (the lexicon spec, "Space Type")')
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
    problems.push(...typeProblems(main.record, 'record'))
  }
  for (const [name, def] of Object.entries(doc.defs || {})) if (name !== 'main') problems.push(...typeProblems(def, `#${name}`))
  if (problems.length) {
    console.error(`✗ ${f}: ${problems.join('; ')}`)
    errors += problems.length
  } else {
    console.log(`✓ ${f}`)
  }
}

// Parity: shared defs that must be byte-identical across the trackers that
// carry them (a convention until now; asserted here). #goal, #cadence and
// #checkpoint on every substrate with a goal; #metric (D-26, P8.2) on number, time and
// dataset only, with `metrics` (at most 8) on those three records.
function readLexicon(name) {
  try {
    return JSON.parse(readFileSync(join(dir, `app.ethogram.${name}.json`), 'utf8'))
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
// A goal's checkpoints (D-30, P9.2) on every substrate with a goal; the
// challenge's own #goal takes none.
parity('checkpoint', ['number', 'time', 'list', 'dataset', 'game'])
if (readLexicon('challenge')?.defs?.goal?.properties?.checkpoints || readLexicon('challenge')?.defs?.checkpoint) {
  console.error('✗ challenge: its #goal takes no checkpoints (D-30)')
  errors++
}
// What a tracker counts from another app's records, which a challenge made from
// one carries in its template (D-57).
parity('connection', ['number', 'challenge'])
parity('connectionFilter', ['number', 'challenge'])
// What a total counts from (D-30): 'all' or 'start', never on a challenge,
// whose own days decide what it counts.
{
  const cf = readLexicon('number')?.defs?.goal?.properties?.countFrom
  if (!cf || cf.type !== 'string' || JSON.stringify(cf.knownValues) !== JSON.stringify(['all', 'start'])) {
    console.error("✗ #goal.countFrom: a string, knownValues ['all', 'start'] (D-30)")
    errors++
  }
  if (readLexicon('challenge')?.defs?.goal?.properties?.countFrom) {
    console.error('✗ challenge: its #goal takes no countFrom (D-30)')
    errors++
  }
}
// What was reached and when (D-46), on every tracker lexicon and nowhere else.
parity('reached', ['number', 'time', 'list', 'dataset', 'game', 'project'])
for (const n of ['number', 'time', 'list', 'dataset', 'game', 'project']) {
  const r = readLexicon(n)?.defs?.main?.record?.properties?.reached
  if (r?.type !== 'array' || r.items?.ref !== '#reached') {
    console.error(`✗ ${n}: record.properties.reached must be an array of #reached`)
    errors++
  }
}
if (JSON.stringify(readLexicon('challenge') || {}).includes('"reached"')) {
  console.error('✗ challenge: its template never carries what a tracker reached (D-46)')
  errors++
}
// How a tracker's tile is displayed (D-58), and where its owner put it (D-79):
// a field each, the same on every tracker lexicon, and nowhere else.
for (const [field, type, d, says] of [
  ['tile', 'string', 'D-58', 'how a tile is displayed'],
  ['position', 'integer', 'D-79', 'where its owner put a tracker'],
]) {
  const fieldOf = (n) => readLexicon(n)?.defs?.main?.record?.properties?.[field]
  const first = JSON.stringify(fieldOf('number'))
  for (const n of ['number', 'time', 'list', 'dataset', 'game', 'project']) {
    if (fieldOf(n)?.type !== type || JSON.stringify(fieldOf(n)) !== first) {
      console.error(`✗ ${n}: record.properties.${field} must be there, the same on every tracker lexicon (${d})`)
      errors++
    }
  }
  if (JSON.stringify(readLexicon('challenge') || {}).includes(`"${field}"`)) {
    console.error(`✗ challenge: its template never carries ${says} (${d})`)
    errors++
  }
}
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

// Private fields (D-26, P8.3): a form column's `visibility`, the private part
// of a row (`entryPart`, only in the personal space), and the space
// declarations against their in-app copy, constants/spaces.js SPACE_COLLECTIONS.
function fail(what) {
  console.error(`✗ ${what}`)
  errors++
}
{
  const part = readLexicon('entryPart')?.defs?.main
  const rec = part?.record || {}
  const req = rec.required || []
  const props = rec.properties || {}
  if (part?.type !== 'record') fail('entryPart: defs.main must be a record')
  else {
    for (const k of ['entry', 'tracker', 'fields', 'createdAt']) {
      if (!req.includes(k)) fail(`entryPart: record.required must include ${k}`)
    }
    for (const k of ['entry', 'tracker']) {
      if (props[k]?.type !== 'string' || props[k]?.format !== 'at-uri') fail(`entryPart: ${k} must be an at-uri string`)
    }
    if (props.fields?.type !== 'array' || props.fields?.items?.ref !== 'app.ethogram.entry#fieldValue') {
      fail('entryPart: fields must be an array of app.ethogram.entry#fieldValue')
    }
    const entryMax = readLexicon('entry')?.defs?.main?.record?.properties?.fields?.maxLength
    if (props.fields?.maxLength !== entryMax) fail(`entryPart: fields.maxLength must match the entry's (${entryMax})`)
    if (part.key !== readLexicon('entry')?.defs?.main?.key) fail('entryPart: key must match the entry\'s (its rkey is the entry\'s rkey)')
    if (!readLexicon('entry')?.defs?.fieldValue) fail('entry: #fieldValue, which entryPart refs, is missing')
  }
  const personal = readLexicon('personal')?.defs?.main?.collections || []
  const groupList = readLexicon('group')?.defs?.main?.collections || []
  if (!personal.includes('app.ethogram.entryPart')) fail('personal: collections must include app.ethogram.entryPart')
  if (groupList.includes('app.ethogram.entryPart')) fail('group: collections must not include app.ethogram.entryPart (parts live only in the personal space)')
  const vis = readLexicon('dataset')?.defs?.field?.properties?.visibility
  if (JSON.stringify(vis?.knownValues) !== JSON.stringify(['public', 'unlisted', 'private']) || vis?.type !== 'string') {
    fail('dataset: #field.visibility must be a string with knownValues public, unlisted, private')
  } else if (vis.default !== undefined || vis.enum !== undefined) {
    fail('dataset: #field.visibility takes no default and no enum (absent means public; knownValues stays open)')
  } else console.log('✓ dataset #field.visibility (public, unlisted, private; absent = public)')
  for (const n of ['challenge', 'game']) {
    const doc = readLexicon(n)
    const defs = doc?.defs || {}
    const carries = Object.values(defs).some((d) => d?.properties?.visibility && d?.properties?.key && d?.properties?.label && d?.properties?.type)
    if (carries) fail(`${n}: its #field copy carries visibility, which only the dataset's #field takes`)
  }
}
// Workouts (D-28, P8.5): a form's `entryMode` (generic, workout) and a
// workout's `sport`, open sets (knownValues, never an enum); the challenge's
// #template carries the same two so a challenge made from a workout clones a
// workout. No other tracker takes a sport, and only the dataset and the game
// an entryMode (the game's is its own closed set: generic, cricket).
{
  const MODES = ['generic', 'workout']
  const SPORTS = ['run', 'ride', 'swim', 'walk', 'hike', 'row']
  const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)
  const open = (where, prop, values, { def = undefined } = {}) => {
    if (prop?.type !== 'string' || !same(prop?.knownValues, values)) fail(`${where} must be a string with knownValues ${values.join(', ')}`)
    else if (prop.enum !== undefined) fail(`${where} takes no enum (knownValues stays open)`)
    else if (prop.default !== def) fail(`${where} default must be ${def === undefined ? 'absent' : def}`)
    else return true
    return false
  }
  const ds = readLexicon('dataset')?.defs?.main?.record?.properties || {}
  const tpl = readLexicon('challenge')?.defs?.template?.properties || {}
  let ok = open('dataset: record.properties.entryMode', ds.entryMode, MODES, { def: 'generic' })
  ok = open('dataset: record.properties.sport', ds.sport, SPORTS) && ok
  ok = open('challenge: #template.entryMode', tpl.entryMode, MODES) && ok
  ok = open('challenge: #template.sport', tpl.sport, SPORTS) && ok
  for (const n of ['number', 'time', 'list', 'game', 'project']) {
    const props = readLexicon(n)?.defs?.main?.record?.properties || {}
    if (props.sport) fail(`${n}: carries sport, which only a dataset (and a challenge's template) takes`)
    if (n !== 'game' && props.entryMode) fail(`${n}: carries entryMode, which only the dataset and the game take`)
  }
  const game = readLexicon('game')?.defs?.main?.record?.properties?.entryMode
  if (!same(game?.enum, ['generic', 'cricket'])) fail('game: entryMode must stay its own enum (generic, cricket)')
  if (ok) console.log('✓ dataset entryMode (generic, workout) and sport (run, ride, swim, walk, hike, row); the challenge template matches')
}
// Routes (D-28, P8.6): a workout's `routes` setting (#routeSettings, absent =
// off) on the dataset alone; the entry's #route, a simplified line and the
// metres trimmed, NOTHING else (never the full track); the private part's
// route refs the entry's; the challenge's #template never carries routes, so
// a clone starts with them off.
{
  let ok = true
  const bad = (what) => {
    fail(what)
    ok = false
  }
  const entry = readLexicon('entry')?.defs || {}
  const route = entry.route
  const rp = route?.properties || {}
  if (route?.type !== 'object' || !(route.required || []).includes('polyline')) bad('entry: #route must be an object requiring polyline')
  if (rp.polyline?.type !== 'string' || !(rp.polyline?.maxLength >= 7200)) bad('entry: #route.polyline must be a string with maxLength at least 7200 (600 points at 12 characters)')
  if (rp.trimmed?.type !== 'integer' || rp.trimmed?.minimum !== 0) bad('entry: #route.trimmed must be an integer with minimum 0')
  if (JSON.stringify(Object.keys(rp).sort()) !== JSON.stringify(['polyline', 'trimmed'])) bad(`entry: #route takes only polyline and trimmed, never the full track: no times, elevation or heart rate (found ${Object.keys(rp).join(', ')})`)
  const er = entry.main?.record?.properties?.route
  if (er?.type !== 'ref' || er?.ref !== '#route') bad('entry: record.properties.route must be a ref to #route')
  if ((entry.main?.record?.required || []).includes('route')) bad('entry: route is optional (only a workout whose routes are Public carries one)')
  const part = readLexicon('entryPart')?.defs?.main?.record || {}
  if (part.properties?.route?.type !== 'ref' || part.properties?.route?.ref !== 'app.ethogram.entry#route') bad('entryPart: record.properties.route must be a ref to app.ethogram.entry#route')
  if (!(part.required || []).includes('fields')) bad('entryPart: fields stays required (a part holding only a route writes fields: [])')
  if ((part.required || []).includes('route')) bad('entryPart: route is optional')
  const ds = readLexicon('dataset')?.defs || {}
  const dr = ds.main?.record?.properties?.routes
  if (dr?.type !== 'ref' || dr?.ref !== '#routeSettings') bad('dataset: record.properties.routes must be a ref to #routeSettings')
  if ((ds.main?.record?.required || []).includes('routes')) bad('dataset: routes is optional (absent = off)')
  const rs = ds.routeSettings
  const vis = rs?.properties?.visibility
  if (rs?.type !== 'object' || !(rs.required || []).includes('visibility')) bad('dataset: #routeSettings must be an object requiring visibility')
  if (vis?.type !== 'string' || JSON.stringify(vis?.knownValues) !== JSON.stringify(['public', 'private'])) bad('dataset: #routeSettings.visibility must be a string with knownValues public, private')
  else if (vis.enum !== undefined || vis.default !== undefined) bad('dataset: #routeSettings.visibility takes no enum and no default (absent routes = off; knownValues stays open)')
  const props = Object.keys(ds.main?.record?.properties || {})
  if (props.indexOf('routes') !== props.indexOf('sport') + 1) bad('dataset: routes sits right after sport')
  for (const n of ['number', 'time', 'list', 'game', 'project']) {
    const doc = readLexicon(n)
    if (doc?.defs?.main?.record?.properties?.routes || doc?.defs?.routeSettings) bad(`${n}: carries routes, which only a workout (a dataset) takes`)
  }
  for (const n of ['number', 'time', 'list', 'dataset', 'game', 'project', 'challenge']) {
    if (readLexicon(n)?.defs?.route) bad(`${n}: defines #route, which only the entry defines`)
  }
  const tpl = readLexicon('challenge')?.defs?.template?.properties || {}
  if (tpl.routes || tpl.route) bad('challenge: #template never carries routes (a clone starts with them off)')
  if (ok) console.log('✓ routes: dataset #routeSettings (public, private; absent = off), entry #route (polyline, trimmed; nothing else), the part refs it, no template carries it')
}
// Areas (D-27, P8.4): an area's private part (`folderPart`, only in the
// personal space) holds its whole order; the public folder never names it.
{
  const part = readLexicon('folderPart')?.defs?.main
  const rec = part?.record || {}
  const req = rec.required || []
  const props = rec.properties || {}
  const folder = readLexicon('folder')?.defs?.main
  if (part?.type !== 'record') fail('folderPart: defs.main must be a record')
  else {
    for (const k of ['folder', 'members', 'createdAt']) {
      if (!req.includes(k)) fail(`folderPart: record.required must include ${k}`)
    }
    if (props.folder?.type !== 'string' || props.folder?.format !== 'at-uri') fail('folderPart: folder must be an at-uri string')
    if (props.members?.type !== 'array' || props.members?.items?.type !== 'string' || props.members?.items?.format !== 'at-uri') {
      fail('folderPart: members must be an array of at-uri strings')
    }
    const folderMax = folder?.record?.properties?.members?.maxLength
    if (props.members?.maxLength !== folderMax) fail(`folderPart: members.maxLength must match the folder's (${folderMax})`)
    for (const k of ['createdAt', 'updatedAt']) {
      if (props[k]?.type !== 'string' || props[k]?.format !== 'datetime') fail(`folderPart: ${k} must be a datetime`)
    }
    // Its rkey is its folder's, whatever key that folder was written under.
    if (part.key !== 'any') fail('folderPart: key must be "any" (its rkey is its folder\'s rkey)')
    else console.log('✓ folderPart (folder, members, createdAt; the folder\'s rkey)')
  }
  const folderProps = Object.keys(folder?.record?.properties || {})
  const names = folderProps.filter((k) => /part/i.test(k))
  if (names.length) fail(`folder: a public folder never names its part (found ${names.join(', ')})`)
  const personal = readLexicon('personal')?.defs?.main?.collections || []
  const groupList = readLexicon('group')?.defs?.main?.collections || []
  if (!personal.includes('app.ethogram.folderPart')) fail('personal: collections must include app.ethogram.folderPart')
  if (groupList.includes('app.ethogram.folderPart')) fail('group: collections must not include app.ethogram.folderPart (parts live only in the personal space)')
}
// The in-app copy of the space declarations (constants/spaces.js) agrees with
// the lexicons, item for item and in order. Read as text so this script stays
// free of the app's module graph.
{
  const src = readFileSync(join(root, 'src/constants/spaces.js'), 'utf8')
  const svc = readFileSync(join(root, 'src/services/trackerService.js'), 'utf8')
  const ns = (svc.match(/export const NS = '([^']+)'/) || [])[1]
  const keys = {}
  const block = (svc.match(/export const TRACKER_COLLECTIONS = \{([\s\S]*?)\n\}/) || [])[1] || ''
  for (const m of block.matchAll(/^\s*(\w+): `\$\{NS\}\.([\w.]+)`/gm)) keys[m[1]] = `${ns}.${m[2]}`
  for (const type of ['personal', 'group']) {
    const re = new RegExp(`\\[SPACE_TYPES\\.${type}\\]: \\[([\\s\\S]*?)\\]`)
    const list = [...((src.match(re) || [])[1] || '').matchAll(/TRACKER_COLLECTIONS\.(\w+)/g)].map((m) => keys[m[1]] || `?${m[1]}`)
    const lex = readLexicon(type)?.defs?.main?.collections || []
    if (JSON.stringify(list) !== JSON.stringify(lex)) {
      fail(`${type}: SPACE_COLLECTIONS (${list.join(', ')}) differs from the lexicon's collections (${lex.join(', ')})`)
    } else console.log(`✓ ${type}: SPACE_COLLECTIONS matches the declaration (${lex.length})`)
  }
}

if (errors) {
  console.error(`\n${errors} problem(s) found.`)
  process.exit(1)
}
console.log(`\nAll ${files.length} lexicons OK.`)
