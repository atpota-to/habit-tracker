/**
 * ios/Tools/preview-fixtures.mjs: the app's preview fixtures (A4.3), the
 * `preview` and `preview-west` parts of export-trackerkit-data.mjs. Not run
 * on its own.
 *
 * `previewPart` writes, under ios/Tracker/Resources/Preview/, what the web's
 * harness (scripts/preview/shoot.mjs) answers the app from:
 *
 *   fixture-default.json      the sample account: its repo, its spaces and
 *                             their members' repos (fixture.mjs, the artboard
 *                             variant), and the device's check-in times.
 *   fixture-<variant>.json    one per variant: what differs from the default's.
 *   fixture-people.json       everyone else (socialFixture.mjs): the
 *                             directory, their repos, what --social adds to
 *                             the account's own, the supporters.
 *   fixture-catalogues.json   the books and films searches answer, the image
 *                             every image is, and each AppView table's columns.
 *   fixture-groups.json       the Atmosphere Groups (groups.mjs, --groups): the
 *                             host, what it keeps of each group, their spaces'
 *                             repos, the people only they bring, what they
 *                             declared, and the picture every one of theirs is.
 *
 * Every one is built at ARTBOARD_NOW in Europe/London. A launch at another
 * moment (`-now`) moves it there: PreviewShift moves every date by whole
 * local days, and the files name what that alone gets wrong (`soon`: rows a
 * build before their moment leaves out; `minutes`: figures counted back from
 * the moment itself; `days`: rows another weekday changes; `fixed`: dates
 * that are facts and never move).
 *
 * A repo's rows are `[rkey, value]` in the harness's order, the URI being
 * their place; a row's cid is left out (the app reads it as opaque, and
 * PreviewWorld makes one). The rows most of the crowd share are written once,
 * in `shapes`.
 *
 * `previewChecks` returns what the web's own build says at a list of
 * variants and moments, as hashes, for PreviewWorldTests: the snapshot slice
 * by slice, the AppView's tables and views, and the answers of the fakes
 * (appview.mjs, socialNet.mjs, shoot.mjs's catalogues) to a list of requests.
 */

import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const NS = 'app.ethogram'
const PARTS_OF_A_RECORD = [`${NS}.entryPart`, `${NS}.folderPart`]
const DAY = 864e5

// What only the web has, and why below.
const WEB_ONLY = ['followers', 'times', 'publications', 'coffee', 'coffee-new']

/**
 * Every variant fixture.mjs has, one file each, and the pairs the web's screens are shot with.
 * `only:<names>` is left out: it names trackers, so it is no one account, and what the web
 * draws with it (Home with none to log day by day) isn't carried (00's I-152).
 * `followers` is too: only the web counts the records that name you (00's I-172),
 * `times`: only the web draws a goal of so many times a month by the time (00's I-177),
 * `publications`: it is for the web's picker, which the app hasn't got (00's I-182),
 * and the two of Coffee: only the web keeps brews in Arabica (00's I-184).
 */
export function previewVariants(F) {
  const each = F.FIXTURE_VARIANTS.filter((v) => v !== 'artboard' && !WEB_ONLY.includes(v) && !v.startsWith('only:')).flatMap((v) => (v === 'evening:<0-6>' ? [0, 1, 2, 3, 4, 5, 6].map((k) => `evening:${k}`) : [v]))
  const pairs = ['measured,metrics', 'legacy-extra,metrics', 'evening:6,workouts', 'evening:done,workouts', 'evening:6,private-fields', 'evening:done,private-fields', 'evening:done,routes', 'first-run,bluesky', 'first-run,other-apps']
  return [...each, ...pairs]
}

/** `evening:done,workouts` -> `fixture-evening-done+workouts.json`. */
export const previewFile = (variant) => `fixture-${variant === 'artboard' ? 'default' : variant.split(',').sort().join('+').replaceAll(':', '-')}.json`

// ---------------------------------------------------------------- the world

/** What an address in a space begins with; a public one begins `at://` (src/utils/spaceUri.js). */
const SPACE = 'at:space/'
const isAddress = (s) => s.startsWith('at://') || s.startsWith(SPACE)

const splitUri = (uri) => {
  if (uri.startsWith(SPACE)) {
    const [authority, type, skey, did, nsid, rkey] = uri.slice(SPACE.length).split('/')
    return { space: `${SPACE}${authority}/${type}/${skey}`, did, nsid, rkey }
  }
  const [did, nsid, rkey] = uri.slice('at://'.length).split('/')
  return { space: null, did, nsid, rkey }
}

/** Repos in order, each its collections in order, each its rows: Map key -> { did, space, collections: Map nsid -> Map rkey -> value }. */
function repoMap() {
  const repos = new Map()
  const rows = (did, space, nsid) => {
    const key = `${space || ''}|${did}`
    if (!repos.has(key)) repos.set(key, { did, space, collections: new Map() })
    const { collections } = repos.get(key)
    if (!collections.has(nsid)) collections.set(nsid, new Map())
    return collections.get(nsid)
  }
  return { repos, rows, put: (did, space, nsid, rkey, value) => void rows(did, space, nsid).set(rkey, value) }
}

function eachRow(map, visit) {
  for (const { did, space, collections } of map.repos.values()) {
    for (const [nsid, rows] of collections) for (const [rkey, value] of rows) visit({ did, space, nsid, rkey, value, uri: `${space || 'at:/'}/${did}/${nsid}/${rkey}` })
  }
}

/** `empty`: the collections with nothing in them too, which keep their place for what a variant or --social puts there (the AppView indexes in this order). */
const written = (map, { empty = false } = {}) =>
  [...map.repos.values()].map(({ did, space, collections }) => ({
    did,
    ...(space ? { space } : {}),
    collections: [...collections].filter(([, rows]) => empty || rows.size).map(([nsid, rows]) => ({ nsid, rows: [...rows] })),
  }))

/** The account's repo as fixture.mjs builds it, then its spaces' repos. */
function accountWorld(F, now, variant) {
  const map = repoMap()
  const f = F.buildFixture(F.PREVIEW_DID, now, { variant })
  for (const [nsid, rows] of Object.entries(f.records)) {
    map.rows(f.did, null, nsid)
    for (const r of rows) map.put(f.did, null, nsid, splitUri(r.uri).rkey, r.value)
  }
  const s = F.buildSpaceFixture(F.PREVIEW_DID, now, { variant })
  for (const [space, repos] of Object.entries(s.repos)) {
    for (const [did, collections] of Object.entries(repos)) for (const [nsid, rows] of Object.entries(collections)) for (const r of rows) map.put(did, space, nsid, r.rkey, r.value)
  }
  return { map, fixture: f, spaces: s }
}

/** Everyone else's repos, and what --social adds to the account's own. */
function peopleWorld(F, SF, fixture, now) {
  const social = SF.buildSocialFixture(fixture, now, {})
  const people = repoMap()
  for (const [did, collections] of Object.entries(social.repos)) {
    if (did === fixture.did) continue
    for (const [nsid, rows] of Object.entries(collections)) for (const r of rows) people.put(did, null, nsid, splitUri(r.uri).rkey, r.value)
  }
  const own = repoMap()
  for (const o of social.own) own.put(fixture.did, null, o.collection, o.rkey, o.value)
  return { people, own, social }
}

/** The Atmosphere Groups over the default account's spaces: what addGroupFixture adds to them, and nothing it changes. */
function groupsWorld(F, G, now) {
  const spaces = F.buildSpaceFixture(F.PREVIEW_DID, now, {})
  const before = structuredClone(spaces)
  G.addGroupFixture(spaces, now)
  const map = repoMap()
  for (const [space, repos] of Object.entries(spaces.repos)) {
    if (before.repos[space]) {
      if (!same(repos, before.repos[space])) throw new Error(`the groups change ${space}`)
      continue
    }
    for (const [did, collections] of Object.entries(repos)) for (const [nsid, rows] of Object.entries(collections)) for (const r of rows) map.put(did, space, nsid, r.rkey, r.value)
  }
  if (!same(spaces.spaces.slice(0, before.spaces.length), before.spaces) || !same(spaces.members, before.members)) throw new Error('the groups change the spaces there were')
  const social = { repos: {}, directory: new Map() }
  G.addGroupDeclarations(social, now)
  const declarations = [...social.directory.values()].map(({ did, handle }) => {
    const [[nsid, [record]], ...more] = Object.entries(social.repos[did])
    if (more.length) throw new Error(`${handle} publishes more than its declaration`)
    return { did, handle, uri: record.uri, collection: nsid, value: record.value }
  })
  return { map, spaces: spaces.spaces.slice(before.spaces.length), declarations }
}

const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)

// An imported workout's key ends in its source's hash, which a move can't
// follow: compared across days, the last two characters of every key are left
// out.
const masked = (text) => text.replace(/\/([2-7a-z]{11})[2-7a-z]{2}(?=["/ ]|$)/gm, '/$1')
const whole = (text) => text

/** What turns `from` into `to`: the rows gone, and the rows new or changed (`by`: which keys are one). */
function patchOf(from, to, by = whole) {
  const was = new Map()
  const is = new Map()
  eachRow(from, (r) => was.set(by(r.uri), r))
  eachRow(to, (r) => is.set(by(r.uri), r))
  const drop = [...was].filter(([key]) => !is.has(key)).map(([, r]) => r.uri)
  const put = repoMap()
  for (const [key, r] of is) if (!was.has(key) || by(JSON.stringify(was.get(key).value)) !== by(JSON.stringify(r.value))) put.put(r.did, r.space, r.nsid, r.rkey, r.value)
  return drop.length || put.repos.size ? { ...(drop.length ? { drop } : {}), ...(put.repos.size ? { put: written(put) } : {}) } : null
}

// ---------------------------------------------------------------- moving it back

const pad = (n) => String(n).padStart(2, '0')
const ISO = /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d{3})?Z$/
const DATE = /^\d{4}-\d\d-\d\d$/
const NOON = /^\d{4}-\d\d-\d\dT12:00:00\.000Z$/
const TID = /^[2-7a-z]{13}$/
const B32 = '234567abcdefghijklmnopqrstuvwxyz'

/**
 * The same rows `days` local days on, as PreviewShift.swift moves them: ISO
 * strings, dates, and the keys made of either. Used here to bring a build on
 * another weekday back to the artboard's day, to name what the move alone
 * gets wrong.
 */
function moved(F, map, days, fixed) {
  const rows = new Map()
  eachRow(map, (r) => rows.set(r.uri, r))
  const ms = (t) => {
    const d = new Date(t)
    return new Date(d.getFullYear(), d.getMonth(), d.getDate() + days, d.getHours(), d.getMinutes(), d.getSeconds(), d.getMilliseconds()).getTime()
  }
  const date = (s) => {
    const [y, m, d] = s.split('-').map(Number)
    const r = new Date(Date.UTC(y, m - 1, d + days))
    return `${r.getUTCFullYear()}-${pad(r.getUTCMonth() + 1)}-${pad(r.getUTCDate())}`
  }
  const tid = (t) => {
    let n = 0n
    for (const c of t) n = (n << 5n) | BigInt(B32.indexOf(c))
    const micros = n >> 10n
    n = ((BigInt(ms(Number(micros / 1000n))) * 1000n + (micros % 1000n)) << 10n) | (n & 1023n)
    let out = ''
    for (let i = 0; i < 13; i++, n >>= 5n) out = B32[Number(n & 31n)] + out
    return out
  }
  const memo = new Map()
  const uriOf = (uri) => {
    if (memo.has(uri)) return memo.get(uri)
    let out = uri
    if (uri.startsWith(SPACE)) {
      const parts = uri.slice(SPACE.length).split('/')
      const space = `${SPACE}${parts[0]}/${parts[1]}/${TID.test(parts[2]) ? tid(parts[2]) : parts[2]}`
      if (parts.length === 3) out = space
      else if (parts.length === 6) out = `${space}/${parts[3]}/${parts[4]}/${rkeyOf(uri, parts[3], parts[4], parts[5])}`
    } else {
      const parts = uri.slice('at://'.length).split('/')
      if (parts.length === 3) out = `at://${parts[0]}/${parts[1]}/${rkeyOf(uri, parts[0], parts[1], parts[2])}`
    }
    memo.set(uri, out)
    return out
  }
  function rkeyOf(uri, did, nsid, rkey) {
    const value = rows.get(uri)?.value
    const occurrence = nsid === `${NS}.checkin` && /^(.+)-(\d{4}-\d\d-\d\d)-(\d+)$/.exec(rkey)
    if (occurrence) return `${occurrence[1]}-${date(occurrence[2])}-${occurrence[3]}`
    if (!TID.test(rkey)) return rkey
    if (typeof value?.tracker === 'string' && value.date && F.deterministicEntryRkey(value.tracker, value.date) === rkey) return F.deterministicEntryRkey(uriOf(value.tracker), date(value.date))
    if (typeof value?.subject === 'string' && F.deterministicRkey(`${did}|${value.subject}`) === rkey) return F.deterministicRkey(`${did}|${uriOf(value.subject)}`)
    return tid(rkey)
  }
  const text = (s) => (ISO.test(s) ? new Date(ms(Date.parse(s))).toISOString() : DATE.test(s) ? date(s) : isAddress(s) ? uriOf(s) : s)
  const walk = (v, key, parent) => {
    if (typeof v === 'string') return fixed.has(key) ? v : key === 'id' && parent === 'milestones' && TID.test(v) ? tid(v) : text(v)
    if (Array.isArray(v)) return v.map((x) => walk(x, key, key))
    if (v && typeof v === 'object') return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, walk(x, k, parent)]))
    return v
  }
  const out = repoMap()
  for (const [uri, r] of rows) {
    const to = splitUri(uriOf(uri))
    const value = walk(r.value, null, null)
    // A challenge's days are stored at their noon in UTC, wherever it is.
    if (r.nsid === `${NS}.challenge`) for (const k of ['startDate', 'endDate']) if (NOON.test(r.value[k])) value[k] = `${date(r.value[k].slice(0, 10))}T12:00:00.000Z`
    out.put(to.did, to.space, to.nsid, to.rkey, value)
  }
  return out
}

/** The keys whose dates a build `days` later leaves as they are, and those it moves. */
function dateKeys(F, from, to, days) {
  const at = new Map()
  eachRow(to, (r) => at.set(r.uri, r.value))
  const was = []
  eachRow(from, (r) => was.push(r.value))
  const keys = { fixed: new Set(), moves: new Set() }
  const walk = (a, move, b, key) => {
    if (typeof a === 'string') {
      if (a !== move && !isAddress(a) && !TID.test(a)) (b === move ? keys.moves : b === a ? keys.fixed : new Set()).add(key)
    } else if (a && typeof a === 'object') for (const k of Object.keys(a)) walk(a[k], move[k], b?.[k], Array.isArray(a) ? key : k)
  }
  let i = 0
  eachRow(moved(F, from, days, new Set()), (r) => {
    const value = was[i++]
    if (at.has(r.uri)) walk(value, r.value, at.get(r.uri), null)
  })
  return keys
}

// ---------------------------------------------------------------- the files

const isOurs = (nsid) => nsid.startsWith(`${NS}.`)

/** Only the app's own collections: another app's keys can't be moved, and nothing reads them by key. */
function ours(map) {
  const out = repoMap()
  eachRow(map, (r) => isOurs(r.nsid) && out.put(r.did, r.space, r.nsid, r.rkey, r.value))
  return out
}

/** What a move by whole days doesn't say about a variant (the header): soon, minutes, days. */
function timing(F, variant, base, built, fixed) {
  const at = (days, hours, minutes) => new Date(base.getFullYear(), base.getMonth(), base.getDate() + days, hours, minutes)
  const build = (when) => ours(accountWorld(F, when, variant).map)
  const now = ours(built)
  const out = {}

  // Rows a build before their moment leaves out, by the moment they carry.
  const early = new Set()
  eachRow(build(at(0, 0, 1)), (r) => early.add(r.uri))
  const soon = []
  eachRow(now, (r) => !early.has(r.uri) && soon.push([r.uri, r.value.createdAt]))
  const atHour = (h) => {
    const held = new Set()
    eachRow(build(at(0, h, 0)), (r) => held.add(r.uri))
    return held
  }
  for (const hour of soon.length ? [6, 9, 12, 15, 18] : []) {
    const held = atHour(hour)
    for (const [uri, moment] of soon) if (held.has(uri) !== Date.parse(moment) <= at(0, hour, 0).getTime()) throw new Error(`${variant}: ${uri} is not there from its createdAt`)
  }
  if (soon.length) out.soon = soon

  // Dates counted back from the moment itself.
  const next = new Map()
  eachRow(build(new Date(base.getTime() + 60e3)), (r) => next.set(r.uri, r.value))
  const minutes = []
  eachRow(now, (r) => {
    const keys = Object.keys(r.value).filter((k) => !same(r.value[k], next.get(r.uri)?.[k]))
    for (const k of keys) if (Date.parse(next.get(r.uri)[k]) - Date.parse(r.value[k]) !== 60e3) throw new Error(`${variant}: ${r.uri} ${k} is counted from the moment in another way`)
    if (keys.length) minutes.push([r.uri, keys])
  })
  if (minutes.length) out.minutes = minutes

  // Rows another weekday changes, brought back to this one.
  const days = {}
  for (let n = 1; n < 7; n++) {
    const patch = patchOf(now, moved(F, build(at(n, base.getHours(), base.getMinutes())), -n, fixed), masked)
    if (!patch) continue
    const uris = new Set(minutes.map(([uri]) => uri))
    if (minutes.length && (patch.drop || []).length === 0 && patch.put.every((r) => r.collections.every((c) => c.rows.every(([rkey]) => uris.has(`${r.space || 'at:/'}/${r.did}/${c.nsid}/${rkey}`))))) continue
    days[n] = patch
  }
  if (Object.keys(days).length) out.days = days
  return out
}

/** Which of the personal space's parts the saved snapshot holds with spaces not served: under `--spaces off`, and without the flag. */
function keptParts(F, now, variant) {
  const kept = {}
  for (const [mode, opts] of Object.entries({ off: { spaces: false, spacesMode: 'off' }, none: {} })) {
    const { snapshot } = F.buildFixture(F.PREVIEW_DID, now, { variant, ...opts })
    const held = [...(snapshot.entryParts.length ? [PARTS_OF_A_RECORD[0]] : []), ...(snapshot.folderParts?.length ? [PARTS_OF_A_RECORD[1]] : [])]
    if (held.length) kept[mode] = held
  }
  return kept
}

/** The rows of one repo list with the values many share written once, in `shapes`. */
function shaped(repos) {
  const OWN = new Set(['tracker', 'displayName', 'createdAt', 'updatedAt'])
  const split = (value) => {
    const own = {}
    const rest = {}
    for (const [k, v] of Object.entries(value)) (OWN.has(k) ? own : rest)[k] = v
    return { own, key: JSON.stringify(rest), rest }
  }
  const counts = new Map()
  for (const r of repos) for (const c of r.collections) for (const [, value] of c.rows) counts.set(split(value).key, (counts.get(split(value).key) || 0) + 1)
  const shapes = []
  const index = new Map()
  const out = repos.map((r) => ({
    ...r,
    collections: r.collections.map((c) => ({
      ...c,
      rows: c.rows.map(([rkey, value]) => {
        const { own, key, rest } = split(value)
        if (counts.get(key) < 20 || !Object.keys(rest).length) return [rkey, value]
        if (!index.has(key)) index.set(key, shapes.push(rest) - 1)
        return [rkey, own, index.get(key)]
      }),
    })),
  }))
  return { shapes, repos: out }
}

/** `const NAME = [ … ]` as it stands in a script, evaluated. */
function literal(root, script, name) {
  const text = readFileSync(join(root, script), 'utf8')
  const start = text.indexOf(`\nconst ${name} = [\n`)
  const end = text.indexOf('\n]\n', start)
  if (start < 0 || end < 0) throw new Error(`${script} has no ${name}`)
  return new Function(`return ${text.slice(text.indexOf('[', start), end + 2)}`)()
}

const IMAGE = /Buffer\.from\('([A-Za-z0-9+/=]+)', 'base64'\)/

export async function previewPart({ root, mod, generator, dir }) {
  const F = await mod('scripts/preview/fixture.mjs')
  const SF = await mod('scripts/preview/socialFixture.mjs')
  const AV = await mod('scripts/preview/appview.mjs')
  const now = new Date(F.ARTBOARD_NOW)
  const out = {}

  const base = accountWorld(F, now, 'artboard')
  const others = peopleWorld(F, SF, base.fixture, now)

  // The dates that are facts: a book's year, a film's release.
  const variants = previewVariants(F)
  const fixed = new Set()
  const moves = new Set()
  for (const variant of ['artboard', ...variants]) {
    const keys = dateKeys(F, accountWorld(F, now, variant).map, accountWorld(F, new Date(now.getTime() + 7 * DAY), variant).map, 7)
    for (const k of keys.fixed) fixed.add(k)
    for (const k of keys.moves) moves.add(k)
  }
  for (const k of fixed) if (moves.has(k)) throw new Error(`the dates under "${k}" both move and don't`)

  const nothing = timing(F, 'artboard', now, base.map, fixed)
  if (Object.keys(nothing).length) throw new Error('the default variant depends on the moment: it has no place for that')
  if (Object.keys(keptParts(F, now, 'artboard')).length) throw new Error('the default variant keeps parts')
  out[`${dir}/fixture-default.json`] = {
    generator,
    source: `scripts/preview/fixture.mjs#buildFixture and #buildSpaceFixture (the artboard variant) at ARTBOARD_NOW`,
    zone: 'Europe/London',
    built: F.ARTBOARD_NOW,
    account: { did: base.fixture.did, handle: base.fixture.handle, displayName: base.fixture.displayName },
    device: base.fixture.device,
    fixed: [...fixed].sort(),
    variants: variants.map((v) => v.split(',').sort().join(',')),
    spaces: { list: base.spaces.spaces, members: base.spaces.members, people: F.SPACE_MEMBERS },
    repos: written(base.map, { empty: true }),
  }

  for (const variant of variants) {
    const w = accountWorld(F, now, variant)
    if (!same(w.spaces.spaces, base.spaces.spaces) || !same(w.spaces.members, base.spaces.members)) throw new Error(`${variant}: other spaces than the default's`)
    const p = peopleWorld(F, SF, w.fixture, now)
    if (!same([...p.social.directory], [...others.social.directory]) || !same(p.social.supporters, others.social.supporters)) throw new Error(`${variant}: another directory than the default's`)
    const people = patchOf(others.people, p.people)
    const own = patchOf(others.own, p.own)
    const kept = keptParts(F, now, variant)
    out[`${dir}/${previewFile(variant)}`] = {
      generator,
      variant,
      over: 'fixture-default.json',
      ...(same(w.fixture.device, base.fixture.device) ? {} : { device: w.fixture.device }),
      ...(Object.keys(kept).length ? { kept } : {}),
      ...timing(F, variant, now, w.map, fixed),
      ...(patchOf(base.map, w.map) || {}),
      ...(people ? { people } : {}),
      ...(own ? { own } : {}),
    }
  }

  const { shapes, repos } = shaped(written(others.people))
  const crowd = []
  const named = []
  for (const p of others.social.directory.values()) (p.crowd ? crowd : named).push(p)
  if (!crowd.every((p, i) => p.key === `crowd${i}` && !p.description && !Number.isFinite(p.xp))) throw new Error('the crowd holds more than a handle and a name')
  out[`${dir}/fixture-people.json`] = {
    generator,
    source: 'scripts/preview/socialFixture.mjs#buildSocialFixture over the default account at ARTBOARD_NOW',
    named,
    crowd: crowd.map((p) => [p.did, p.handle, p.displayName]),
    blocked: F.BLOCKED.map((b) => ({ did: b.did, handle: b.handle })),
    supporters: others.social.supporters,
    levelsExempt: [...others.social.levelsExempt],
    notifSeen: new Date(others.social.notifSeen).toISOString(),
    own: written(others.own),
    shapes,
    repos,
  }

  const G = await mod('scripts/preview/groups.mjs')
  const groups = groupsWorld(F, G, now)
  out[`${dir}/fixture-groups.json`] = {
    generator,
    source: 'scripts/preview/groups.mjs: GROUP_HOST, groupStates, ADMIN_GRANTABLE, GROUP_PEOPLE, GROUP_PICTURE, and #addGroupFixture and #addGroupDeclarations over the default account at ARTBOARD_NOW',
    host: G.GROUP_HOST,
    groups: G.groupStates(now),
    grantable: G.ADMIN_GRANTABLE,
    people: G.GROUP_PEOPLE,
    declarations: groups.declarations,
    picture: { type: 'image/png', base64: G.GROUP_PICTURE.toString('base64') },
    spaces: groups.spaces,
    repos: written(groups.map),
  }

  const shoot = readFileSync(join(root, 'scripts/preview/shoot.mjs'), 'utf8')
  const av = AV.buildAppView(others.social, { warn: (m) => { throw new Error(m) } })
  const columns = {}
  const sql = AV.sqlColumns()
  for (const [table, set] of sql) if (table.startsWith('trackerapp_')) columns[table] = new Set(set)
  for (const [table, rows] of av.tables) for (const r of rows) for (const k of Object.keys(r)) (columns[table] ||= new Set()).add(k)
  for (const [view, list] of Object.entries(AV.VIEW_COLUMNS)) columns[view] = new Set(list)
  columns.trackerapp_feed_entries = new Set(columns.trackerapp_entry_records) // sql/033: `e.*`
  out[`${dir}/fixture-catalogues.json`] = {
    generator,
    source: 'scripts/preview/shoot.mjs FAKE_BOOKS, FAKE_FILMS and stubExternal\'s image; scripts/preview/appview.mjs#sqlColumns and VIEW_COLUMNS',
    books: literal(root, 'scripts/preview/shoot.mjs', 'FAKE_BOOKS').map(([title, authors, year, pages, n]) => ({ n, title, authors, year, pages })),
    films: literal(root, 'scripts/preview/shoot.mjs', 'FAKE_FILMS').map(([title, tmdb, imdb, released, directors]) => ({ title, tmdb, imdb, released, directors })),
    images: { default: { type: 'image/gif', base64: IMAGE.exec(shoot)[1] } },
    columns: Object.fromEntries(Object.entries(columns).sort(([a], [b]) => (a < b ? -1 : 1)).map(([t, set]) => [t, [...set].sort()])),
  }
  return out
}

// ---------------------------------------------------------------- the checks

/** JSON with every object's keys sorted: the same for the same value, whoever wrote it. */
export function canonical(v) {
  if (Array.isArray(v)) return `[${v.map(canonical).join(',')}]`
  if (v && typeof v === 'object') return `{${Object.keys(v).filter((k) => v[k] !== undefined).sort().map((k) => `${JSON.stringify(k)}:${canonical(v[k])}`).join(',')}}`
  return JSON.stringify(v)
}

const sha = (text) => createHash('sha256').update(text).digest('hex').slice(0, 16)
/** Rows as `[how many, the hash of their hashes]`, whatever order they came in. */
const digest = (lines) => [lines.length, sha(lines.map((line) => sha(masked(line))).sort().join('\n'))]
const rowLine = (r) => `${r.uri} ${canonical(r.value)}`

/** A snapshot, slice by slice. */
function snapshotDigest(s) {
  const out = {}
  for (const [slice, held] of Object.entries(s)) {
    if (slice === 'entriesByTracker') out[slice] = digest(Object.values(held).flat().map((r) => `${rowLine(r)}${r.part ? ' joined' : ''}`))
    else if (slice === 'runningTimer') {
      if (held) out[slice] = [1, sha(masked(canonical(held)))]
    } else if (Array.isArray(held)) {
      if (held.length) out[slice] = digest(held.map(rowLine))
    } else if (held) out[slice] = digest([rowLine(held)])
  }
  return out
}

const withoutCid = ({ cid, ...row }) => row // eslint-disable-line no-unused-vars
// Rows are indexed a millisecond apart in the order they are met, which a
// variant's patch can't always keep (someone joins another challenge first):
// a variant's are compared without it.
const withoutOrder = ({ cid, indexed_at, id, ...row }) => row // eslint-disable-line no-unused-vars

/** Everyone else's records at a moment, with the default account's. */
const othersAt = new Map()
const othersOf = (F, social) => canonical({ ...social.repos, [F.PREVIEW_DID]: null })
function defaultOthers(F, SF, local) {
  const now = new Date(local)
  if (!othersAt.has(local)) othersAt.set(local, othersOf(F, SF.buildSocialFixture(F.buildFixture(F.PREVIEW_DID, now, { variant: 'artboard', spaces: true }), now, {})))
  return othersAt.get(local)
}

/**
 * What the web's build says at one moment. The AppView's four thousand rows
 * are said only where they are the variant's own doing: most change nothing
 * but the account.
 */
function checkOf(F, SF, AV, variant, local, mode) {
  const now = new Date(local)
  const opts = { variant, spaces: mode !== 'off', ...(mode === 'none' ? {} : { spacesMode: mode }) }
  const fixture = F.buildFixture(F.PREVIEW_DID, now, opts)
  const social = SF.buildSocialFixture(fixture, now, {})
  const tables = {}
  if (variant === 'artboard' || othersOf(F, social) !== defaultOthers(F, SF, local)) {
    const av = AV.buildAppView(social)
    const compared = variant === 'artboard' ? withoutCid : withoutOrder
    for (const [name, rows] of [...av.tables, ...Object.entries(av.views)]) if (rows.length) tables[name] = digest(rows.map((r) => canonical(compared(r))))
  }
  return {
    fixture: variant,
    now: local,
    spaces: mode,
    snapshot: snapshotDigest(fixture.snapshot),
    device: sha(canonical(fixture.device)),
    own: digest(social.own.map((o) => `${o.collection}/${o.rkey} ${canonical(o.value)}`)),
    notifSeen: new Date(social.notifSeen).toISOString(),
    ...(Object.keys(tables).length ? { tables } : {}),
  }
}

const TABLE = (t) => `trackerapp_${t}`

/** Requests the app's services make, and what the web's fakes answer. */
function answers(F, SF, AV, SN, root, shootText) {
  const now = new Date(F.ARTBOARD_NOW)
  const fixture = F.buildFixture(F.PREVIEW_DID, now, {})
  const social = SF.buildSocialFixture(fixture, now, {})
  const av = AV.buildAppView(social)
  const me = fixture.did
  const mira = social.byKey.get('mira')
  const jonas = social.byKey.get('jonas')
  const run = social.repos[mira.did][`${NS}.number`].find((r) => r.value.name === 'Run')
  const glasses = social.challenges.find((c) => c.value.name === '8 glasses, 30 days')
  const q = (table, params, method = 'GET') => ({ method, url: `/rest/v1/${TABLE(table)}?${new URLSearchParams(params)}` })
  const queries = [
    q('entry_records', { select: 'uri,did,handle,tracker_uri,tracker_kind,value,note,title,choice,entry_date,created_at,indexed_at,auto,backfill,record', visibility: 'eq.public', backfill: 'eq.false', order: 'indexed_at.desc', limit: '30' }),
    q('entry_records', { select: 'uri,indexed_at', visibility: 'eq.public', did: `in.("${mira.did}","${jonas.did}")`, indexed_at: `lt.${new Date(now.getTime() - DAY).toISOString()}`, order: 'indexed_at.desc,uri.asc', limit: '40' }),
    q('entry_records', { select: '*', uri: `eq.${social.repos[mira.did][`${NS}.entry`][0].uri}` }),
    q('entry_records', { select: 'uri', or: `(value.gte.100,choice.eq.Fiction,and(tracker_kind.eq.list,note.ilike.*leek*))`, order: 'uri.asc' }),
    q('feed_entries', { select: '*', visibility: 'eq.public', or: '(backfill.is.null,backfill.eq.false)', order: 'indexed_at.desc', limit: '40' }),
    q('feed_entries', { select: '*', did: `eq.${mira.did}`, visibility: 'eq.public', or: '(backfill.is.null,backfill.eq.false)', order: 'indexed_at.desc', limit: '30' }),
    q('tracker_records', { select: 'uri,name,goal,rating,dimension,unit_override,engagement,record', did: `eq.${mira.did}`, visibility: 'eq.public', archived_at: 'is.null', order: 'created_at.desc' }),
    q('tracker_records', { select: 'uri', uri: `in.("${run.uri}","${glasses.uri}")` }),
    q('tracker_records', { select: 'uri,name', name: 'ilike.%run%', order: 'name.asc,uri.desc', offset: '3', limit: '10' }),
    q('tracker_discovery', { select: '*', did: `neq.${me}`, order: 'save_count.desc,created_at.desc', limit: '20' }),
    q('follow_records', { select: 'did', subject_did: `eq.${mira.did}` }, 'HEAD'),
    q('follow_records', { select: 'did,handle,created_at', subject_did: `eq.${mira.did}`, order: 'created_at.desc', limit: '1000' }),
    q('follow_records', { select: 'subject_did', did: `eq.${me}` }),
    q('like_records', { select: 'did,subject', subject: `eq.${social.repos[mira.did][`${NS}.entry`].find((e) => e.value.tracker === run.uri && e.value.date === '2026-10-18').uri}` }),
    q('comment_records', { select: '*', subject_did: `eq.${me}`, visibility: 'eq.public', order: 'created_at.asc' }),
    q('block_records', { select: 'did,subject_did', or: `(did.eq.${me},subject_did.eq.${me})` }),
    q('notifications', { select: '*', recipient_did: `eq.${me}`, order: 'created_at.desc', limit: '50' }),
    q('levels', { select: '*', order: 'xp.desc', limit: '50' }),
    q('levels', { select: 'did,xp,referrals', did: `eq.${me}` }),
    q('referrals', { select: 'referrals', referrer_did: `eq.${mira.did}` }),
    q('supporters', { select: 'did', status: 'eq.active' }),
    q('challenge_records', { select: '*', visibility: 'eq.public', order: 'start_date.asc' }),
    q('challenge_participant_records', { select: 'did', challenge_uri: `eq.${glasses.uri}` }, 'HEAD'),
    q('challenge_participant_records', { select: 'did,handle,tracker_uri', challenge_uri: `eq.${glasses.uri}`, order: 'did.asc' }),
    q('challenge_leaderboard', { select: '*', order: 'challenge_uri.asc,score.desc,participant_did.asc' }),
    q('folder_records', { select: 'uri,members', did: `eq.${me}` }),
    q('entry_records', { select: 'uri,nothing' }),
    q('entry_records', { select: 'uri', date: 'gte.2026-10-01' }),
    q('feed_entries', { select: 'uri,nothing' }),
    q('nothing_here', { select: '*' }),
  ]
  const outQueries = queries.map(({ method, url }) => {
    const r = av.handle({ method, url: new URL(`https://x${AV.APPVIEW_PATH}${url}`), headers: { prefer: 'count=exact' } })
    const body = r.body ? JSON.parse(r.body) : null
    return { method, url, status: r.status, range: r.headers['content-range'] || null, count: Array.isArray(body) ? body.length : null, body: body ? sha(canonical(Array.isArray(body) ? body.map(withoutCid) : body)) : null }
  })

  // The harness's own repo for the account, as makeRepo keeps it.
  const live = { ...fixture.records }
  for (const o of social.own) live[o.collection] = [...(live[o.collection] || []), { uri: `at://${me}/${o.collection}/${o.rkey}`, cid: 'x', value: o.value }]
  const liveRepo = { list: (c) => live[c] || [], collections: () => Object.entries(live).filter(([, l]) => l.length).map(([c]) => c) }
  const net = SN.makeSocialNet({ directory: social.directory, repos: social.repos, liveRepo, did: me, counts: av.followCounts })
  const bsky = 'https://public.api.bsky.app/xrpc'
  const pds = `${SF.SOCIAL_PDS}/xrpc`
  const repo = (method, params) => `${pds}/com.atproto.repo.${method}?${new URLSearchParams(params)}`
  const urls = [
    `${bsky}/app.bsky.actor.getProfiles?${new URLSearchParams([['actors', mira.did], ['actors', me], ['actors', 'jonasberg.bsky.social'], ['actors', 'did:plc:nobody']])}`,
    `${bsky}/app.bsky.actor.getProfiles?${new URLSearchParams(Array.from({ length: 26 }, () => ['actors', me]))}`,
    `${bsky}/app.bsky.actor.getProfile?actor=${mira.handle}`,
    `${bsky}/app.bsky.actor.getProfile?actor=nobody.test`,
    `${bsky}/app.bsky.actor.searchActorsTypeahead?q=mi&limit=8`,
    `${bsky}/app.bsky.actor.searchActorsTypeahead?q=ANA&limit=10`,
    `${bsky}/app.bsky.actor.searchActorsTypeahead?q=lee`,
    `${bsky}/app.bsky.actor.searchActorsTypeahead?q=`,
    `${bsky}/app.bsky.graph.getFollows?actor=${me}&limit=1`,
    `${bsky}/com.atproto.identity.resolveHandle?handle=${jonas.handle}`,
    `${bsky}/com.atproto.identity.resolveHandle?handle=nobody.test`,
    `https://plc.directory/${mira.did}`,
    'https://plc.directory/did:plc:nobody',
    repo('getRecord', { repo: mira.did, collection: `${NS}.number`, rkey: splitUri(run.uri).rkey }),
    repo('getRecord', { repo: mira.did, collection: `${NS}.number`, rkey: 'nothing' }),
    repo('listRecords', { repo: mira.did, collection: `${NS}.entry`, limit: '100' }),
    repo('listRecords', { repo: mira.did, collection: `${NS}.follow`, limit: '20', reverse: 'true' }),
    repo('listRecords', { repo: me, collection: `${NS}.entry`, limit: '100' }),
    repo('listRecords', { repo: 'did:plc:nobody', collection: `${NS}.entry` }),
    repo('describeRepo', { repo: mira.did }),
    `${SF.SOCIAL_PDS}/.well-known/oauth-protected-resource`,
  ]
  const strip = (v) => (Array.isArray(v) ? v.map(strip) : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).filter(([k]) => k !== 'cid').map(([k, x]) => [k, strip(x)])) : v)
  const outNet = urls.map((url) => {
    const r = net.handle(new URL(url), 'fetch')
    const body = strip(JSON.parse(r.body))
    // A host lists its collections by name; the harness, as it met them.
    if (body.collections) body.collections.sort()
    return { url, status: r.status, body: sha(canonical(body)) }
  })

  // The shortcuts, by the harness's own resolver.
  const resolver = shootText.slice(shootText.indexOf('function recordPath('), shootText.indexOf('// ------------------------------------------------------------------ scenarios'))
  const deps = { NS, splitUri, SOCIAL_PDS: SF.SOCIAL_PDS, PREVIEW_DID: F.PREVIEW_DID, PREVIEW_HANDLE: F.PREVIEW_HANDLE, FRIENDS: F.FRIENDS, SPACE_MEMBERS: F.SPACE_MEMBERS, BLOCKED: F.BLOCKED, findPerson: SF.findPerson, socialPath: SF.socialPath }
  const { resolvePath, pdsWho } = new Function(...Object.keys(deps), `${resolver}return { resolvePath, pdsWho }`)(...Object.values(deps))
  const routes = []
  const route = (targets, { variant = 'artboard', spaces = false, withSocial = false } = {}) => {
    const opts = { variant, spaces: true, ...(spaces ? { spacesMode: 'on' } : {}) }
    const f = F.buildFixture(F.PREVIEW_DID, now, opts)
    const sp = spaces ? F.buildSpaceFixture(F.PREVIEW_DID, now, { variant }) : null
    const so = withSocial ? SF.buildSocialFixture(f, now, {}) : null
    for (const target of targets) {
      let path = null
      try {
        path = resolvePath(target, f, sp, so)
      } catch {
        // It says why in words of its own.
      }
      routes.push({ fixture: variant, spaces, social: withSocial, route: target, path })
    }
  }
  const theirs = ['detail:Mira/Run', 'settings:Mira/Run/goal', 'history:mira okafor/reading', 'log:Jonas/Run', 'activity:Mira', 'activity:Mira/Reading', 'activity-link:Jonas', 'person:Mira', 'person:Rowan/trackers', 'person:blocked-one', 'challenge:100 km in november', 'challenge-link:Sunday long runs']
  route(['/trackers?group=folder', 'detail:Run', 'tracker: run ', 'history:Reading', 'log:Water', 'settings:Run', 'settings:Run/goal', 'activity:Run', 'activity-link:Reading', 'checkin:evening', 'done:mood-sample', 'checkins:evening', 'challenge:Read every day', 'challenge-link:Autumn kilometres', 'area:Body', 'folder:mind', 'person:me', 'person:Alex Rivera/badges', 'person:Sam', 'person:priya/trackers', 'person:Rowan', 'detail:Nothing', 'area:Nothing', 'board:Nothing', 'space:Resting pulse', 'detail:Resting pulse', 'nothing:Run', 'Run', ...theirs])
  route(['board:Training', 'board:mornings', 'detail:Run'], { variant: 'dashboards' })
  route(['space:Resting pulse', 'space:Resting pulse/history', 'space:Rowan/Crew km', 'space:rowan/crew km/history', 'space:Nobody', 'detail:Resting pulse', 'settings:Resting pulse/sharing', 'activity:Resting pulse'], { spaces: true })
  route(['person:me', `person:${me}`, 'challenge:Read every day', 'activity:Run', 'detail:Run', 'detail:Mira/Nothing', 'activity:Ben/Nothing', ...theirs], { withSocial: true })
  const hosts = ['', 'alex', 'Mira', 'jonas berg', mira.did, `@${mira.handle}`, mira.handle, 'nobody', 'listRecords', 'alex/listRecords', 'Mira/com.atproto.repo.GETRECORD', 'mira/nothing', 'crowd1'].map((label) => {
    try {
      const { did, method = null } = pdsWho(label, social)
      return { who: label, did, method }
    } catch {
      return { who: label, refused: true }
    }
  })

  // The catalogues, by the harness's own searches.
  const block = (from, to) => shootText.slice(shootText.indexOf(from), shootText.indexOf(to))
  const { books, films } = new Function(`${block('const FAKE_BOOKS = [', '// Wikidata\'s films as the harness')}${block('const FAKE_FILMS = [', '// A believable empty answer')}return { books: fakeBookSearch, films: fakeFilmSearch }`)()
  const catalogues = [
    ...['clarke', 'the of', 'left hand le guin', 'nothing like it'].map((words) => ({ kind: 'books', words, body: sha(canonical(books(words))), count: books(words).books.length })),
    ...['arrival', 'perfect days', 'day', ''].map((words) => ({ kind: 'films', words, body: sha(canonical(films(`mwapi:search "${words}"`))), count: films(`mwapi:search "${words}"`).results.bindings.length })),
  ]
  return { queries: outQueries, net: outNet, catalogues, routes, hosts }
}

/** `rows`: `[variant, local moment, spaces]`; `withAnswers`: the fakes' answers too. */
export async function previewChecks({ root, mod, generator, zone, rows, withAnswers }) {
  const F = await mod('scripts/preview/fixture.mjs')
  const SF = await mod('scripts/preview/socialFixture.mjs')
  const AV = await mod('scripts/preview/appview.mjs')
  const SN = await mod('scripts/preview/socialNet.mjs')
  return {
    generator,
    source: 'scripts/preview/{fixture,socialFixture,appview,socialNet,shoot}.mjs: what each says at a variant and a moment, as [rows, the hash of their sorted hashes], each the first 16 digits of a SHA-256',
    zone,
    worlds: rows(previewVariants(F)).map(([variant, now, mode]) => checkOf(F, SF, AV, variant, now, mode)),
    ...(withAnswers ? answers(F, SF, AV, SN, root, readFileSync(join(root, 'scripts/preview/shoot.mjs'), 'utf8')) : {}),
  }
}
