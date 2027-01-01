// Areas (pure; D-27, P8.4): a folder with a page of its own.
//
// The UI says Area; the record, the collection and the code keep `folder`
// (`app.ethogram.folder`, its `members` the area's trackers and
// challenges in order). A public folder can never name a record kept in a
// space (the leak rule, docs/SPACES.md), so an area that holds trackers from
// the owner's personal space keeps its WHOLE order in a private part there:
// an `app.ethogram.folderPart` with the folder's rkey, `{ folder,
// members, createdAt, updatedAt }`. The part names the folder; the folder
// never names its part.
//
//   AREA_WORDS          the nouns and the shared phrases ("Area", "an area", "In no area")
//   AREA_PRIVATE_WORDS  why an area's private trackers can't be drawn or saved here
//   areaPrivateWords    the same, counted ("1 private tracker isn’t available here.")
//   isAreaFolder        a public folder in the owner's repo (never a group's descriptor)
//   areaFolders         the folders that are areas
//   areaPath            an area's page (its permalink), only ever for a public folder
//   isFolderPartRow     a well-formed part (in the owner's personal space, naming its folder)
//   folderPartOf        the part a list holds for a folder
//   folderPartUri       a part's own URI in the personal space
//   joinedOrder         the area's order: the part's, then the folder's other members
//   areaMembers         the join, each member drawn or set aside
//   areasWith           the areas that hold a URI (through their parts too)
//   canJoinArea         may a tracker be one of an area's members
//   areaCandidates      what Add offers: your trackers and challenges not in it
//   splitMembers        an edit's order cut into the folder's members and the part's
//   areaPartGate        whether a part may be written now ('ready' | 'loading' | 'unavailable')
//   folderPartFor       the part record for an order
//   partsOfGoneFolders  the parts whose folder is gone (a whole load's sweep)
//   areaReading         the head's count ("5 trackers and 1 challenge")
//   privateMembersLine  the lock line under the members (the screen adds notEncrypted)
//   privateUnsavedWords a refused private member, in words
//   existingForPreset   the tracker you already have for a template's preset
//   templateDraft       a template's checklist, matching trackers you already have
//   templateSeedItems   the checked new trackers to make (seedOnboarding's items)
//   templateFolderMembers the made area's order, the template's
//   presetIdOfIdea      the catalogue preset a first-run idea stands for
//   firstRunAreas       the areas first run makes from the kept ideas
//   firstRunAreasLine   first run's one line about them
//
// The join rule (areaMembers, joinedOrder): the part's order wins; a PUBLIC
// URI it lists counts only while the folder still lists it (so a public
// member removed on a device that couldn't read the part stays removed), a
// URI in the owner's personal space while it is a member at all; then the
// folder's other members follow in the folder's order. With no part, the
// folder's order. A challenge is never dropped for not being known here
// (the store holds only your own; one you joined is read on its own). A
// reorder made where the part couldn't be read is the folder's alone, so
// where the part is read its order wins (docs/SPACES.md "Areas").
//
// No React, no store: scripts/check-areas.mjs covers it.

import { TRACKER_COLLECTIONS as C } from '../services/trackerService.js'
import { buildSpaceRecordUri, isSpaceUri, parseSpaceUri, rkeyOfUri, spaceOfUri } from './spaceUri.js'
import { recordPathForUri, splitAtUri } from './permalinks.js'
import { isSpaceDescriptor, matchesQuery } from './trackers.js'
import { isChallengeUri } from './folders.js'
import { isPersonalSpaceUri } from './fieldPrivacy.js'
import { namesWords } from './format.js'
import { presetFields } from './trackerDraft.js'
import { substrateOf } from '../constants/kinds.js'
import { getPreset } from '../constants/onboardingPresets.js'
import { AREA_TEMPLATES, getAreaTemplate } from '../constants/areaTemplates.js'
import { healthAsks, withHeartVisibility } from './healthData.js'

/** The words for a folder in the UI (D-27): the record stays `folder`. */
export const AREA_WORDS = Object.freeze({
  one: 'Area', // a heading, a legend's single, a name's fallback
  many: 'Areas', // a legend, a section, the XP line's title
  an: 'an area', // in a sentence ("Put it in an area")
  noun: 'area', // "the Training area"
  nouns: 'areas', // "two areas"
  none: 'In no area', // the trackers no area holds, on Trackers grouped by area
  newArea: 'New area', // the button that makes one
})

/**
 * Why an area's private trackers aren't drawn (`unavailable`: spaces don't
 * work on this device, or there is no personal space; `loading`: the
 * personal space hasn't been read yet), uncounted. Where the count is known
 * (an area's page, Trackers grouped by area), areaPrivateWords says how many.
 */
export const AREA_PRIVATE_WORDS = Object.freeze({
  unavailable: 'Its private trackers aren’t available here.',
  loading: 'Its private trackers haven’t loaded yet.',
})

const NO_URIS = Object.freeze([])
const isObj = (x) => !!x && typeof x === 'object' && !Array.isArray(x)
const hasText = (s) => typeof s === 'string' && s.trim() !== ''
const uriOf = (x) => (typeof x === 'string' ? x : x?.uri)
const norm = (s) => String(s || '').trim().toLowerCase().replace(/\s+/g, ' ')
const live = (t) => !!t && !t.value?.archivedAt
const inSpace = (t) => !!t?.space || isSpaceUri(t?.uri)
const NUMBER_WORDS = ['no', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten']
const numberWord = (n) => NUMBER_WORDS[n] || String(n)
const cap = (s) => (s ? s[0].toUpperCase() + s.slice(1) : s)
const plural = (n, one, many = `${one}s`) => `${n} ${n === 1 ? one : many}`
const listWords = (names) => {
  const n = names.filter(Boolean)
  return n.length <= 1 ? n[0] || '' : `${n.slice(0, -1).join(', ')} and ${n[n.length - 1]}`
}
const dedupe = (list) => {
  const seen = new Set()
  const out = []
  for (const x of list || []) {
    const u = uriOf(x)
    if (!hasText(u) || seen.has(u)) continue
    seen.add(u)
    out.push(u)
  }
  return out
}
const isoOf = (now) => (now instanceof Date ? now : new Date(now)).toISOString()

// A public folder's URI, split: `{ did, collection, rkey }`, or null for
// anything else (a space-form URI, another collection, a malformed one).
function publicFolder(uri) {
  if (!hasText(uri) || isSpaceUri(uri)) return null
  const p = splitAtUri(uri)
  return p && !p.space && p.collection === C.folder ? p : null
}

// The account that owns a folder (its URI's authority), or null.
const ownerOf = (folder) => publicFolder(uriOf(folder))?.did || null

// Is `uri` a record in the personal space of `did`?
const inPersonalOf = (uri, did) => !!did && isSpaceUri(uri) && isPersonalSpaceUri(spaceOfUri(uri), did)

// ---- which folders are areas ------------------------------------------------------------

/**
 * Is this folder an area: a public `app.ethogram.folder` (in the
 * owner's repo when `did` is given)? A group's descriptor (a folder inside
 * a space, written by spaceService to name the group) never is, nor is any
 * other folder kept in a space.
 */
export function isAreaFolder(folder, { did = null } = {}) {
  if (!isObj(folder) || isSpaceDescriptor(folder)) return false
  const p = publicFolder(folder.uri)
  if (!p) return false
  return !did || p.did === did
}

/** The folders that are areas, in their order. */
export function areaFolders(folders, { did = null } = {}) {
  return (folders || []).filter((f) => isAreaFolder(f, { did }))
}

/** An area's page, its folder's permalink; null for anything that isn't an area (a space-form folder never gets one). */
export function areaPath(folder) {
  const uri = uriOf(folder)
  if (!publicFolder(uri)) return null
  if (isObj(folder) && isSpaceDescriptor(folder)) return null
  return recordPathForUri(uri)
}

// ---- the private part ---------------------------------------------------------------------

const partRkeyOf = (part) => part?.rkey || rkeyOfUri(part?.uri)

/**
 * Is `part` (a row `{ uri?, rkey?, space?, value }`) a well-formed area
 * part: kept in its folder owner's personal space (and `did`'s, when
 * given), naming a public folder with its own rkey, with a `members` array?
 * Anything else is ignored.
 */
export function isFolderPartRow(part, { did = null } = {}) {
  const v = part?.value
  if (!isObj(v) || !Array.isArray(v.members)) return false
  const f = publicFolder(v.folder)
  if (!f || (did && f.did !== did)) return false
  const rkey = partRkeyOf(part)
  if (!hasText(rkey) || rkey !== f.rkey) return false
  const own = parseSpaceUri(part.uri)
  if (part.uri && !own) return false
  if (own?.collection && own.collection !== C.folderPart) return false
  if (own?.did && own.did !== f.did) return false
  return isPersonalSpaceUri(part.space || own?.spaceUri, f.did)
}

/** The well-formed part `parts` holds for `folder` (an area), or null. */
export function folderPartOf(parts, folder) {
  const uri = uriOf(folder)
  if (!publicFolder(uri)) return null
  return (parts || []).find((p) => p?.value?.folder === uri && isFolderPartRow(p)) || null
}

/** A part's own URI: in `partSpace` (the folder owner's personal space), the folder's rkey. null otherwise. */
export function folderPartUri(partSpace, folder) {
  const f = publicFolder(uriOf(folder))
  if (!f || !isPersonalSpaceUri(partSpace, f.did)) return null
  return buildSpaceRecordUri(spaceOfUri(partSpace) || partSpace, f.did, C.folderPart, f.rkey)
}

// ---- the join --------------------------------------------------------------------------------

/**
 * The area's order by the join rule (above), with nothing checked against
 * what exists: the part's order (its public URIs only while the folder lists
 * them, its URIs in the owner's personal space), then the folder's other
 * members in the folder's order (one in the owner's personal space that a
 * folder written before the leak rule lists is read as the part's, so the
 * next save moves it there). A part that isn't this folder's is no part.
 * Never a URI in any other space.
 */
export function joinedOrder(folder, part = null) {
  const did = ownerOf(folder)
  const listed = dedupe(folder?.value?.members)
  const inFolder = new Set(listed)
  const ok = (u) => !isSpaceUri(u) || inPersonalOf(u, did)
  const p = part && isFolderPartRow(part) && part.value.folder === uriOf(folder) ? part : null
  const out = []
  const seen = new Set()
  const add = (u) => {
    if (!seen.has(u)) {
      seen.add(u)
      out.push(u)
    }
  }
  if (p) for (const u of dedupe(p.value.members)) if (isSpaceUri(u) ? inPersonalOf(u, did) : inFolder.has(u)) add(u)
  for (const u of listed) if (ok(u)) add(u)
  return out
}

/**
 * The area's members by the join rule:
 *
 *   members      [{ uri, kind, record, private }] in the area's order: each
 *                tracker the store holds (archived ones too: their page
 *                marks them), `kind` 'tracker' or 'project', and every
 *                challenge (`kind` 'challenge', `record` the one
 *                `challenges` holds, else null: one you joined is read on
 *                its own, and a challenge is never dropped for not being
 *                known here); `private` for a tracker kept in the personal
 *                space
 *   order        what an edit starts from and saves: the members' URIs,
 *                with the unavailable ones kept in their slots
 *   missing      trackers that are gone (dropped from `order`)
 *   unavailable  trackers in the personal space that `trackers` doesn't hold
 *                while `privateRead` is false, kept in their slots (a
 *                failed or missing read is never read as gone, rule 9)
 *   partUnavailable  any are unavailable
 *   hasPart      a part of this folder's was joined
 *
 * `trackers` is the store's (space trackers too), `challenges` the
 * challenge records known (`{ uri, value }`). `privateRead`: the personal
 * space's trackers were read whole this session, so one it doesn't hold is
 * gone. Leave it false where spaces don't work, while the probe or the read
 * is out, or after a failed read.
 */
export function areaMembers(folder, part = null, { trackers = [], challenges = [], privateRead = false } = {}) {
  const did = ownerOf(folder)
  const byUri = new Map((trackers || []).filter((t) => hasText(t?.uri)).map((t) => [t.uri, t]))
  const chals = new Map((challenges || []).filter((c) => hasText(c?.uri)).map((c) => [c.uri, c]))
  const hasPart = !!(part && isFolderPartRow(part) && part.value.folder === uriOf(folder))
  const members = []
  const order = []
  const missing = []
  const unavailable = []
  for (const uri of joinedOrder(folder, hasPart ? part : null)) {
    const priv = inPersonalOf(uri, did)
    if (isChallengeUri(uri) && !priv) {
      members.push({ uri, kind: 'challenge', record: chals.get(uri) || null, private: false })
      order.push(uri)
      continue
    }
    const t = byUri.get(uri)
    if (t) {
      members.push({ uri, kind: substrateOf(t) === 'project' ? 'project' : 'tracker', record: t, private: priv })
      order.push(uri)
    } else if (priv && !privateRead) {
      unavailable.push(uri)
      order.push(uri)
    } else missing.push(uri)
  }
  return { members, order, missing, unavailable, partUnavailable: unavailable.length > 0, hasPart }
}

/**
 * The areas (of `folders`, descriptors never) whose joined order holds
 * `uri`: a public tracker through its folder, one in the personal space
 * through the folder's part in `parts`.
 */
export function areasWith(uri, folders, parts = []) {
  if (!hasText(uri)) return []
  return areaFolders(folders).filter((f) => joinedOrder(f, folderPartOf(parts, f)).includes(uri))
}

// ---- adding -----------------------------------------------------------------------------------

/**
 * May `tracker` be one of an area's members? A public one always; one kept
 * in `partSpace` (the owner's personal space, passed only where its part can
 * be written: areaPartGate 'ready'); never one in a group's space, which
 * neither the public folder nor the personal part can name.
 */
export function canJoinArea(tracker, { partSpace = null } = {}) {
  if (!hasText(tracker?.uri)) return false
  if (!inSpace(tracker)) return true
  const space = tracker.space || spaceOfUri(tracker.uri)
  return !!partSpace && isPersonalSpaceUri(partSpace) && space === (spaceOfUri(partSpace) || partSpace)
}

/**
 * What Add offers: `[{ uri, kind, record, private }]`, the live trackers
 * that may join (canJoinArea) and the public challenges (`challenges`, your
 * own and the ones you joined, as `{ uri, value }`) not in `order` yet,
 * matching `query` as Trackers' search does (name and description), trackers
 * first in store order, then challenges.
 */
export function areaCandidates(order, { trackers = [], challenges = [], partSpace = null, query = '' } = {}) {
  const inArea = new Set(dedupe(order))
  const out = []
  for (const t of trackers || []) {
    if (!live(t) || inArea.has(t.uri) || !canJoinArea(t, { partSpace }) || !matchesQuery(t, query)) continue
    inArea.add(t.uri)
    out.push({ uri: t.uri, kind: substrateOf(t) === 'project' ? 'project' : 'tracker', record: t, private: inSpace(t) })
  }
  for (const c of challenges || []) {
    if (!hasText(c?.uri) || isSpaceUri(c.uri) || !isChallengeUri(c.uri) || inArea.has(c.uri) || !matchesQuery(c, query)) continue
    inArea.add(c.uri)
    out.push({ uri: c.uri, kind: 'challenge', record: c, private: false })
  }
  return out
}

// ---- writing -----------------------------------------------------------------------------------

/**
 * An edit's order, cut for writing:
 *
 *   folderMembers  the public URIs, in order: what the folder gets (never a space URI)
 *   partMembers    the whole order (public and `partSpace` URIs) when any member
 *                  is kept in `partSpace`, else null
 *   part           'put'     write the part with partMembers
 *                  'delete'  no member is private: delete the part you hold (never a
 *                            blind delete of one you haven't read)
 *                  'keep'    no `partSpace` (spaces don't work here, or no personal
 *                            space): leave any part as it is; write only the folder
 *   dropped        space URIs neither record may name (another space's, or the
 *                  personal space's where no part can be written)
 *
 * `partSpace` is the owner's personal space (the store's privatePartSpace());
 * anything else is taken as none.
 */
export function splitMembers(order, { partSpace = null } = {}) {
  const list = dedupe(order)
  const space = partSpace && isPersonalSpaceUri(partSpace) ? spaceOfUri(partSpace) || partSpace : null
  const folderMembers = list.filter((u) => !isSpaceUri(u))
  const kept = space ? list.filter((u) => !isSpaceUri(u) || spaceOfUri(u) === space) : folderMembers
  const dropped = list.filter((u) => !kept.includes(u))
  if (!space) return { folderMembers, partMembers: null, part: 'keep', dropped }
  const anyPrivate = kept.length > folderMembers.length
  return { folderMembers, partMembers: anyPrivate ? kept : null, part: anyPrivate ? 'put' : 'delete', dropped }
}

/**
 * May a part be written now? 'ready' with a `partSpace` and either a part
 * held for the area (`held`) or the personal space's parts read whole this
 * session (`read`); 'loading' with a `partSpace` but neither (a part
 * written from what this device knows could clobber another device's);
 * 'unavailable' without one.
 */
export function areaPartGate({ partSpace = null, held = false, read = false } = {}) {
  if (!partSpace || !isPersonalSpaceUri(partSpace)) return 'unavailable'
  return held || read ? 'ready' : 'loading'
}

/**
 * The part record for an area's order: `{ $type, folder, members,
 * createdAt, updatedAt }`, `members` the order's public URIs and those in
 * the folder owner's personal space (never another space's). null when the
 * folder isn't a public folder or no member is private (no part is needed).
 * `prior` is the part record it replaces (its createdAt is kept); every
 * write stamps updatedAt, so a newer copy from another device wins.
 */
export function folderPartFor(folder, members, { now = new Date(), prior = null } = {}) {
  const uri = uriOf(folder)
  const did = publicFolder(uri)?.did
  if (!did) return null
  const list = dedupe(members).filter((u) => !isSpaceUri(u) || inPersonalOf(u, did))
  if (!list.some((u) => isSpaceUri(u))) return null
  const at = isoOf(now)
  return { $type: C.folderPart, folder: uri, members: list, createdAt: hasText(prior?.createdAt) ? prior.createdAt : at, updatedAt: at }
}

/**
 * The well-formed parts (of `did`'s, when given) whose folder `folders` (a
 * whole load's, the outbox's writes over it) no longer holds: a whole load's
 * sweep deletes them. Never call it on a load that didn't read the folders
 * or the parts whole.
 */
export function partsOfGoneFolders(parts, folders, { did = null } = {}) {
  const have = new Set((folders || []).map((f) => f?.uri).filter(hasText))
  return (parts || []).filter((p) => isFolderPartRow(p, { did }) && !have.has(p.value.folder))
}

// ---- words --------------------------------------------------------------------------------------

/**
 * The head's reading: what the area draws, counted ("5 trackers and 1
 * challenge", "1 tracker", "2 challenges"; a project is a tracker). "No
 * trackers yet" for an empty area; '' when nothing is drawn but private
 * trackers are set aside (the lock line says so). Takes areaMembers' result,
 * or `{ members }` cut to what the screen draws.
 */
export function areaReading(model) {
  const members = model?.members || []
  const trackers = members.filter((m) => m.kind === 'tracker' || m.kind === 'project').length
  const challenges = members.filter((m) => m.kind === 'challenge').length
  const parts = []
  if (trackers) parts.push(plural(trackers, 'tracker'))
  if (challenges) parts.push(plural(challenges, 'challenge'))
  if (parts.length) return parts.join(' and ')
  return (model?.unavailable || []).length ? '' : 'No trackers yet'
}

/**
 * How many of an area's private trackers this device can't draw, in words,
 * so a head's count and the line under it add up to what the area holds:
 * "1 private tracker isn’t available here.", "2 private trackers haven’t
 * loaded yet." `reason` is 'loading' (the personal space hasn't been read
 * yet) or 'unavailable' (spaces don't work here, or there is no personal
 * space). '' for none.
 */
export function areaPrivateWords(count, reason = 'unavailable') {
  const n = Math.max(0, Math.floor(Number(count) || 0))
  if (!n) return ''
  const one = n === 1
  const what = plural(n, 'private tracker')
  if (reason === 'loading') return `${what} ${one ? 'hasn’t' : 'haven’t'} loaded yet.`
  return `${what} ${one ? 'isn’t' : 'aren’t'} available here.`
}

/**
 * The lock line under an area's members when it holds trackers kept in the
 * personal space: "Resting pulse is kept in your private space. The area’s
 * name is in the public record." (with `description`, "name and description
 * are"). '' for none. The screen follows it with SPACE_COPY.notEncrypted.
 */
export function privateMembersLine(names, { description = false } = {}) {
  const list = (names || []).map((n) => String(n || '').trim()).filter(Boolean)
  if (!list.length) return ''
  const verb = list.length === 1 ? 'is' : 'are'
  const what = description ? 'name and description are' : 'name is'
  return `${namesWords(list)} ${verb} kept in your private space. The area’s ${what} in the public record.`
}

/**
 * A private member an edit couldn't save, in words: "Resting pulse wasn’t
 * saved in the area: it’s kept in your private space, which hasn’t loaded
 * yet." `reason` is areaPartGate's 'loading' or 'unavailable'.
 */
export function privateUnsavedWords(names, reason = 'unavailable') {
  const list = (names || []).map((n) => String(n || '').trim()).filter(Boolean)
  const one = list.length <= 1
  const who = list.length ? namesWords(list) : 'A private tracker'
  const why = reason === 'loading' ? 'hasn’t loaded yet' : 'isn’t available here'
  return `${who} ${one ? 'wasn’t' : 'weren’t'} saved in the area: ${one ? 'it’s' : 'they’re'} kept in your private space, which ${why}.`
}

// ---- templates -------------------------------------------------------------------------------------

const templateOf = (t) => (typeof t === 'string' ? getAreaTemplate(t) : isObj(t) ? t : null)

/**
 * The tracker you already have for a preset: live, the same substrate, the
 * same name (case and spacing aside), and not in a space (a template never
 * puts a private tracker in by name). null when none.
 */
export function existingForPreset(preset, trackers) {
  const name = norm(preset?.name)
  const substrate = preset?.substrate || null
  if (!name || !substrate) return null
  return (trackers || []).find((t) => live(t) && !inSpace(t) && substrateOf(t) === substrate && norm(t.value?.name) === name) || null
}

/**
 * A template's checklist, in its order: `[{ presetId, name, substrate,
 * existing, checked, description }]`. The template's first `starter` rows
 * are checked (D-60: a few to begin with; all of them where it names no
 * starter), and so is a tracker you already have (existingForPreset), which
 * joins the area instead of a second one being made: `existing` is it, and
 * `description` says so ("You have Water: it joins the area."). A preset the
 * catalogue doesn't hold is left out.
 * `template` is a template or its id. One to be made that is about health, or
 * a workout with heart rate that would start Public (`starts`, the account's
 * default), carries what has to be picked for it first (`asks`, D-35:
 * templatePicks), and the answers in `visibility` and `heart`.
 */
export function templateDraft(template, { trackers = [], starts = 'public' } = {}) {
  const t = templateOf(template)
  const out = []
  const ids = t?.presetIds || NO_URIS
  const starter = new Set(ids.slice(0, Number.isInteger(t?.starter) ? t.starter : ids.length))
  for (const presetId of ids) {
    const preset = getPreset(presetId)
    if (!preset || out.some((r) => r.presetId === presetId)) continue
    const existing = existingForPreset(preset, trackers)
    const have = existing ? String(existing.value?.name || '').trim() || preset.name : ''
    out.push({
      presetId,
      name: preset.name,
      substrate: preset.substrate,
      existing,
      checked: starter.has(presetId) || !!existing,
      description: existing ? `You have ${have}: it joins the area.` : null,
      asks: existing ? { tracker: false, heart: false } : healthAsks(preset, starts),
      visibility: null,
      heart: null,
    })
  }
  return out
}

/**
 * What has to be said about the ticked rows before the area can be made
 * (D-35): `[{ id, presetId, key, name, value }]`, one per answer, in the
 * checklist's order. `key` is the row's field the answer goes in
 * ('visibility' or 'heart'), `name` what it is about ("Sleep", "Running’s
 * heart rate"), `value` 'public', 'unlisted' or null.
 */
export function templatePicks(draft) {
  const out = []
  for (const row of draft || []) {
    if (!row?.checked || !row.asks) continue
    const add = (key, name) => out.push({ id: `${row.presetId}:${key}`, presetId: row.presetId, key, name, value: row[key] || null })
    if (row.asks.tracker) add('visibility', row.name)
    if (row.asks.heart && (!row.asks.tracker || row.visibility === 'public')) add('heart', `${row.name}’s heart rate`)
  }
  return out
}

/**
 * The trackers to make for a checklist: `[{ id, substrate, fields }]`
 * (seedOnboarding's items, `id` the preset id), the checked rows without an
 * existing tracker, in order. Fields come from the producer first run and
 * New tracker use (trackerDraft#presetFields); visibility is the row's
 * answer, else left to createTracker (the account's default). A workout's
 * heart rate columns are Off your profile unless Public was picked.
 */
export function templateSeedItems(draft, { now = new Date(), system } = {}) {
  const out = []
  for (const row of draft || []) {
    if (!row?.checked || row.existing || out.some((x) => x.id === row.presetId)) continue
    const preset = getPreset(row.presetId)
    const fields = preset ? presetFields(preset, system ? { now, system } : { now }) : null
    if (!fields) continue
    if (row.visibility) fields.visibility = row.visibility
    out.push({ id: row.presetId, substrate: preset.substrate, fields: withHeartVisibility(fields, row.heart) })
  }
  return out
}

/**
 * The made area's members, in the template's order: each checked row's
 * existing tracker, else the one made for it (`created`: a Map or object of
 * preset id to URI). A row with neither is left out.
 */
export function templateFolderMembers(draft, created = {}) {
  const made = (id) => (created instanceof Map ? created.get(id) : created?.[id])
  const out = []
  for (const row of draft || []) {
    if (!row?.checked) continue
    const uri = row.existing?.uri || made(row.presetId)
    if (hasText(uri) && !out.includes(uri)) out.push(uri)
  }
  return out
}

// ---- first run -------------------------------------------------------------------------------------

// The catalogue presets first run's chips stand for (utils/firstRunIdeas.js
// IDEAS, each of which is one: scripts/check-areas.mjs holds this list to
// theirs), for a caller that has only the idea's id.
const IDEA_PRESETS = Object.freeze({
  'idea:running': 'fit-run',
  'idea:water': 'gen-water',
  'idea:mood': 'gen-mood',
  'idea:books': 'reader-books',
  'idea:sleep': 'gen-sleep',
  'idea:meditation': 'gen-meditate',
  'idea:strength': 'athlete-strength',
  'idea:steps': 'gen-steps',
  'idea:weight': 'health-weight',
  'idea:journal': 'mind-journal',
  'idea:reading': 'reader-timer',
  'idea:films': 'film-count',
  'idea:guitar': 'musician-timer',
  'idea:coffee': 'coffee-cups',
  'idea:bluesky': 'online-posts',
})

/** The catalogue preset a first-run idea (or its id) stands for: a chip's, a "More ideas" preset's; null for a typed one. */
export function presetIdOfIdea(idea) {
  const id = typeof idea === 'string' ? idea : idea?.id
  if (!hasText(id)) return null
  if (IDEA_PRESETS[id]) return IDEA_PRESETS[id]
  if (id.startsWith('preset:')) return getPreset(id.slice(7)) ? id.slice(7) : null
  return null
}

const isShared = (presetId) => String(presetId).startsWith('gen-')

/**
 * The areas first run makes (D-27): one per persona template (in their
 * order) that at least two of the kept ideas come from through its own
 * presets (not a shared `gen-` one), `[{ templateId, name, presetIds,
 * ideaIds }]`, each list in the template's order. A kept shared preset
 * (Water, Sleep, Mood) joins every area made whose template lists it. A
 * typed idea, a chip that stands for no preset, and a template with fewer
 * than two of its own kept join none. `kept` is the ideas (or their ids).
 */
export function firstRunAreas(kept) {
  const byPreset = new Map()
  for (const idea of kept || []) {
    const pid = presetIdOfIdea(idea)
    const id = typeof idea === 'string' ? idea : idea?.id
    if (pid && !byPreset.has(pid)) byPreset.set(pid, id)
  }
  const out = []
  for (const t of AREA_TEMPLATES) {
    if (!t.persona) continue
    const own = t.presetIds.filter((p) => !isShared(p) && byPreset.has(p))
    if (own.length < 2) continue
    const presetIds = t.presetIds.filter((p) => byPreset.has(p))
    out.push({ templateId: t.id, name: t.name, presetIds, ideaIds: presetIds.map((p) => byPreset.get(p)) })
  }
  return out
}

/**
 * First run's one line about the areas it makes: "They go in two areas:
 * Training and Reading." When `kept` (the kept ideas, or how many) holds
 * more than the areas take, it counts them: "Four of them go in one area:
 * Training." '' for no area.
 */
export function firstRunAreasLine(areas, { kept = null } = {}) {
  const list = (areas || []).filter((a) => hasText(a?.name))
  if (!list.length) return ''
  const inAreas = new Set(list.flatMap((a) => a.ideaIds || a.presetIds || [])).size
  const total = Array.isArray(kept) ? new Set(kept.map((k) => (typeof k === 'string' ? k : k?.id))).size : Number(kept) || 0
  const who = total > inAreas && inAreas > 0 ? `${cap(numberWord(inAreas))} of them` : 'They'
  const n = list.length
  return `${who} go in ${numberWord(n)} ${n === 1 ? 'area' : 'areas'}: ${listWords(list.map((a) => a.name.trim()))}.`
}
