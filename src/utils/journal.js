// Journals (plan P6.7; data-map §2.9, §3.14): the pure models behind a list
// tracker's journal on its page and the composer in the log sheet. No
// imports from state or services; the screens read the store and pass the
// entries in.
//
// A list entry is a `…entry` record with a TID rkey (many a day), `value: 1`,
// its words in `note`, an optional `title`, an optional `choice` (a "pick a
// word" list) and up to four `images` ([{ image: blobRef, alt? }]).

import { dayKey, hhmm, parseDayKey } from './dates.js'
import { spacePlace } from './groups.js'

/** The lexicon's limits for what a journal entry holds (`to.atpota.tracker.entry`). */
export const JOURNAL_LIMITS = Object.freeze({
  title: 200, // maxGraphemes 200
  text: 3000, // maxGraphemes 3000
  alt: 1000, // #image alt, maxGraphemes 1000
  choice: 100,
  photos: 4, // images maxLength 4
})

/** How many entries the journal shows before "Show older entries". */
export const JOURNAL_PAGE = 25

/** Entries newest first: by day, then by when they were written, then rkey (TIDs sort by time). */
export function newestEntries(entries = []) {
  const at = (e) => String(e?.value?.createdAt || '')
  return [...(entries || [])]
    .filter((e) => e?.value?.date)
    .sort((a, b) => {
      const d = String(b.value.date).localeCompare(String(a.value.date))
      if (d) return d
      const t = at(b).localeCompare(at(a))
      if (t) return t
      return String(b.rkey || '').localeCompare(String(a.rkey || ''))
    })
}

/**
 * A day's heading: "Today", "Yesterday", else the weekday and date in the
 * user's locale ("Thursday 15 October"), with the year when it isn't this
 * one. `locale` is for checks; the app passes none.
 */
export function dayHeading(date, now = new Date(), locale) {
  if (!date) return ''
  const today = dayKey(now)
  if (date === today) return 'Today'
  const y = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1)
  if (date === dayKey(y)) return 'Yesterday'
  const d = parseDayKey(date)
  const opts = { weekday: 'long', day: 'numeric', month: 'long' }
  if (d.getFullYear() !== now.getFullYear()) opts.year = 'numeric'
  return d.toLocaleDateString(locale, opts)
}

/** The photos an entry carries, as stored (only ones with a blob). */
export function photosOf(entry) {
  const list = entry?.value?.images
  return Array.isArray(list) ? list.filter((img) => img && img.image) : []
}

/**
 * Which entry a control is about, for menu and button names: its title, else
 * its word, else "the entry", then the day (`day`, a dayHeading) and the
 * time: "“Bean rows” from Tuesday 13 October, 20:47", "the entry from today,
 * 07:50". Without a day it is the title, else "the entry at 20:43".
 */
export function entryName({ title = '', choice = '', time = '' } = {}, day = '') {
  const t = String(title || '').trim()
  const c = String(choice || '').trim()
  if (!day) return t ? `“${t}”` : time ? `the entry at ${time}` : 'the entry'
  const d = day === 'Today' || day === 'Yesterday' ? day.toLowerCase() : day
  const what = t ? `“${t}”` : c ? `“${c}”` : 'the entry'
  return `${what} from ${[d, time].filter(Boolean).join(', ')}`
}

/**
 * One entry as the journal shows it:
 *   { id, rkey, date, time, title, text, choice, photos, entry, name }
 * `name` says which entry a control is about (entryName; pass the day's
 * heading as `day` so two entries at one time on different days differ).
 */
export function journalItem(entry, { day = '' } = {}) {
  const v = entry?.value || {}
  const time = hhmm(v.createdAt)
  const title = String(v.title || '').trim()
  const choice = String(v.choice || '')
  return {
    id: entry?.rkey || `${v.date}-${v.createdAt || ''}`,
    rkey: entry?.rkey || null,
    date: v.date,
    time,
    title,
    text: String(v.note || ''),
    choice,
    photos: photosOf(entry),
    entry,
    name: entryName({ title, choice, time }, day),
  }
}

/**
 * The journal: entries newest first, grouped by day, the first `limit` of
 * them. `{ days: [{ date, heading, items }], shown, total, more }`.
 */
export function journalDays(entries = [], { now = new Date(), limit = Infinity, locale } = {}) {
  const all = newestEntries(entries)
  const take = Number.isFinite(limit) ? all.slice(0, Math.max(0, limit)) : all
  const days = []
  const byDate = new Map()
  for (const e of take) {
    const date = e.value.date
    let day = byDate.get(date)
    if (!day) {
      day = { date, heading: dayHeading(date, now, locale), items: [] }
      byDate.set(date, day)
      days.push(day)
    }
    day.items.push(journalItem(e, { day: day.heading }))
  }
  return { days, shown: take.length, total: all.length, more: all.length > take.length }
}

/** "Photo 2 of 3": a photo's place in its entry. */
export function photoLabel(index, count) {
  return count > 1 ? `Photo ${index + 1} of ${count}` : 'Photo'
}

/** A photo's accessible name: its alt text, else where it sits. */
export function photoName(img, index, count) {
  const alt = String(img?.alt || '').trim()
  return alt || `${photoLabel(index, count)}, no description`
}

/** The photo the viewer moves to: `dir` -1 or 1, clamped (no wrap) so the ends are clear. */
export function stepPhoto(index, count, dir) {
  if (!(count > 0)) return 0
  return Math.max(0, Math.min(count - 1, index + (dir < 0 ? -1 : 1)))
}

/* ==========================================================================
   The composer
   ========================================================================== */

/**
 * The photos an edit keeps: the entry's own, minus the ones removed (by
 * index into `photosOf(entry)`), in their order.
 */
export function keptPhotos(entry, removed = []) {
  const gone = new Set(removed)
  return photosOf(entry).filter((_, i) => !gone.has(i))
}

/** How many new photos still fit beside `kept` (0 to 4). */
export function photoRoom(kept = []) {
  return Math.max(0, JOURNAL_LIMITS.photos - (kept?.length || 0))
}

/**
 * The `images` an edit writes, or undefined when they are unchanged (so the
 * store leaves the record's photos alone): the kept ones, then the new
 * uploads, capped at four.
 */
export function imagesForEdit(entry, removed = [], uploaded = []) {
  const kept = keptPhotos(entry, removed)
  const added = Array.isArray(uploaded) ? uploaded : []
  if (!added.length && kept.length === photosOf(entry).length) return undefined
  return [...kept, ...added].slice(0, JOURNAL_LIMITS.photos)
}

/**
 * What the composer needs before it can save: a choice list takes a pick or
 * words, every other list takes words (the store refuses an entry with
 * neither). Returns '' when it can save, else the plain reason.
 */
export function composerBlocker(kind, { text = '', choice = '' } = {}) {
  const words = String(text || '').trim()
  const pick = String(choice || '').trim()
  if (kind === 'choice') return words || pick ? '' : 'Pick one, or write a note.'
  return words ? '' : 'Write something to save.'
}

/** The words of a "pick a word" list, with an entry's own pick first when the list no longer has it. */
export function choiceOptions(vocabulary = [], current = '') {
  const vocab = (vocabulary || []).map((w) => String(w || '').trim()).filter(Boolean)
  const seen = new Set()
  const out = []
  if (current && !vocab.includes(current)) out.push(current)
  for (const w of vocab) {
    if (seen.has(w)) continue
    seen.add(w)
    out.push(w)
  }
  return out
}

/**
 * Photos go up to the public repo's blob store and are shown through a
 * public URL, so a tracker in a space takes none yet (docs/SPACES.md, the
 * leak rule). The composer says so in place of Add photos, by where the
 * tracker is (`space`, its space URI; utils/groups.js#spacePlace): a group
 * is never a space, one this app made "a private group", an Open Social
 * group "a group"; your own is your private space (SPACE_PHOTOS).
 */
export function spacePhotosWords(space) {
  return `Photos can’t go in ${spacePlace(space) || spacePlace('personal')} yet.`
}
export const SPACE_PHOTOS = spacePhotosWords(null)

/**
 * The confirm before deleting an entry with photos: `{ title, text }`. Such a
 * delete has no Undo, because the PDS lets go of the photos with the record
 * and a re-put of the old one would be refused.
 */
export function deleteEntryWords(item) {
  const n = item?.photos?.length || 0
  const what = item?.title ? `“${item.title}”` : 'this entry'
  const photos = n === 1 ? 'Its photo goes' : `Its ${n} photos go`
  return { title: `Delete ${what}?`, text: `${photos} with it. This can’t be undone.` }
}

/** The toast after a save: "Added to Garden log" or "Saved the entry". */
export function savedWords(name, { edit = false } = {}) {
  return edit ? 'Saved the entry' : `Added to ${name || 'the journal'}`
}
