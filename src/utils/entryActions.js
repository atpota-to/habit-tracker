// Edit and delete one logged thing (pure, with the store calls injected).
//
// Salvaged from the legacy `components/LogEntryActions.jsx` (the correct
// copy: every substrate, Undo after every delete but one with photos) and
// `LogDetailSheet.jsx` (the live-entry lookup and the reading). A number
// tracker holds one entry a day, found and cleared by DATE, with any second
// record another app wrote for that day (D-59); every other substrate appends
// entries with TID rkeys, found and deleted by RKEY.

import { substrateOf, inputMethodOf } from '../constants/kinds.js'
import { fromStored } from './scale.js'
import { formatReading } from './format.js'
import { formatDurationPadded } from './duration.js'
import { measuredFigureStored } from './figures.js'

const round3 = (n) => Math.round(n * 1000) / 1000

/**
 * Where editing an entry happens, as a target for the router or an overlay
 * to resolve (this module never navigates):
 *   { kind: 'tracker', uri }                    a project step, or nothing to edit
 *   { kind: 'history', uri, date }              a number day (date may be null)
 *   { kind: 'timeEntry', uri, rkey }            a time session (rkey null = add)
 *   { kind: 'scorecard', uri, rkey }            a game match
 *   { kind: 'logComposer', uri, rkey }          a list entry
 *   { kind: 'formComposer', uri, rkey }         a dataset row
 *   { kind: 'entry', uri, entry, item }         read it up close (no rkey to edit)
 *
 * @param {object} tracker
 * @param {object|null} entry  the live record `{ rkey, value }`
 * @param {{ milestoneId?, item? }} [opts]  a project step, or the feed row the caller has
 */
export function editTargetFor(tracker, entry = null, { milestoneId = null, item = null } = {}) {
  const uri = tracker?.uri
  if (milestoneId) return { kind: 'tracker', uri }
  const substrate = substrateOf(tracker)
  if (substrate === 'number') return { kind: 'history', uri, date: entry?.value?.date || item?.date || null }
  if (substrate === 'time') return { kind: 'timeEntry', uri, rkey: entry?.rkey || null }
  if (substrate === 'game') return { kind: 'scorecard', uri, rkey: entry?.rkey || null }
  if (entry?.rkey && substrate === 'list') return { kind: 'logComposer', uri, rkey: entry.rkey }
  if (entry?.rkey && substrate === 'dataset') return { kind: 'formComposer', uri, rkey: entry.rkey }
  if (item || entry) return { kind: 'entry', uri, entry, item }
  return { kind: 'tracker', uri }
}

/** The store action that deletes a substrate's entry, by name, or null. */
export function deleteActionFor(tracker) {
  return (
    {
      number: 'clearDay',
      time: 'deleteTimeEntry',
      list: 'deleteListEntry',
      dataset: 'deleteRow',
      game: 'deleteGameSession',
    }[substrateOf(tracker)] || null
  )
}

/**
 * How many photos an entry carries (`images` with a blob). A delete of such
 * an entry can't be undone: the PDS lets go of the photos with the record,
 * so a re-put of the old one would be refused (data-map §2.3).
 */
export function photoCount(entry) {
  const list = entry?.value?.images
  return Array.isArray(list) ? list.filter((img) => img && img.image).length : 0
}

/**
 * The toast after a delete: "Entry deleted", "2 entries deleted" (a number's
 * day another app had written too), or with photos (which have no Undo)
 * "Entry and its 2 photos deleted", so a delete nobody asked about still says
 * what went.
 */
export function deletedWords(photos = 0, entries = 1) {
  if (!(photos > 0)) return entries > 1 ? `${entries} entries deleted` : 'Entry deleted'
  return photos === 1 ? 'Entry and its photo deleted' : `Entry and its ${photos} photos deleted`
}

/**
 * Delete one logged thing and offer Undo, which puts the exact record back
 * (every record `clearDay` says it deleted, where a day held more than one).
 * A project step is un-ticked instead (no Undo: ticking it again is the undo).
 * An entry with photos has no Undo (photoCount), so it is deleted only after
 * `confirm` asks first: it gets `{ photos }` and resolves true to go ahead.
 * Without a `confirm` such an entry is refused (false, nothing written).
 *
 * @param {object} tracker
 * @param {object|null} entry  the live record, kept BEFORE the delete
 * @param {{ actions: object, toast?: Function, milestoneId?: string,
 *   confirm?: ({ photos: number }) => boolean|Promise<boolean> }} deps
 *   `actions` holds the store calls (`clearDay`, `deleteTimeEntry`,
 *   `deleteListEntry`, `deleteRow`, `deleteGameSession`, `toggleMilestone`,
 *   `restoreEntry`); `toast` is `pushToast(message, type, ttl, action)`
 * @returns {Promise<boolean>}  whether anything was deleted
 */
export async function deleteEntry(tracker, entry, { actions, toast = null, milestoneId = null, confirm = null } = {}) {
  if (!tracker || !actions) return false
  if (milestoneId) {
    await actions.toggleMilestone(tracker, milestoneId)
    return true
  }
  if (!entry) return false
  const name = deleteActionFor(tracker)
  if (!name || typeof actions[name] !== 'function') return false
  const photos = photoCount(entry)
  if (photos && (typeof confirm !== 'function' || !(await confirm({ photos })))) return false
  let gone = [entry]
  if (name === 'clearDay') {
    const day = await actions.clearDay(tracker, entry.value?.date || null)
    gone = [entry, ...(Array.isArray(day) ? day.filter((e) => e?.rkey !== entry.rkey) : [])]
  } else await actions[name](tracker, entry)
  const undo = async () => {
    for (const e of gone) await actions.restoreEntry(tracker, e)
  }
  if (toast) {
    if (photos) toast(deletedWords(photos), 'info')
    else toast(deletedWords(0, gone.length), 'info', 6000, { label: 'Undo', onAction: undo })
  }
  return true
}

/**
 * The live record behind a line, so an edit made since shows: by rkey for a
 * TID substrate, by date for a number tracker. null when it is gone.
 *
 * @param {object} tracker
 * @param {Array} entries  the tracker's entries from the store
 * @param {{ rkey?, date? }} ref
 */
export function liveEntryFor(tracker, entries, { rkey = null, date = null } = {}) {
  if (!tracker) return null
  const byDate = substrateOf(tracker) === 'number'
  return (entries || []).find((e) => (byDate ? e.value?.date === date : e.rkey === rkey)) || null
}

/**
 * An entry's figure read up close: "Done" for a step, a duration, "Done" /
 * "Not done" for a yes, else the figure with its unit. '' for a list or a
 * dataset entry, whose words are the reading.
 *
 * @param {object} tracker
 * @param {object|null} entry
 * @param {{ milestone?: boolean }} [opts]
 */
export function readingOf(tracker, entry, { milestone = false } = {}) {
  if (milestone) return 'Done'
  const substrate = substrateOf(tracker)
  const value = entry?.value?.value
  if (substrate === 'time') return formatDurationPadded(value || 0)
  if (substrate === 'list' || substrate === 'dataset') return ''
  if (inputMethodOf(tracker) === 'toggle') return value >= 1 ? 'Done' : 'Not done'
  return measuredFigureStored(tracker, value || 0) ?? formatReading(round3(fromStored(value || 0, tracker?.value?.scale || 0)), tracker?.value?.unit || '')
}
