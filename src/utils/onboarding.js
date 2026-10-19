// First-run onboarding, the pure parts (data-map §5.2, fix 3).
//
// No React, no store, no network: pass in what the screen already holds.

import { PERSONAS, ESSENTIALS, getPreset } from '../constants/onboardingPresets.js'
import { presetFields } from './trackerDraft.js'

/**
 * Should the first-run wizard open on its own?
 *
 * Only for an account the PDS has just confirmed is empty: no trackers, no
 * folders, and no `preferences.onboardedAt` (set on finish and on skip, and
 * synced, so a second device never shows it again). "Just confirmed" is
 * `state.loadedAt`: set by a load in this session whose every read came back,
 * never by the snapshot. Without it an existing user on a new device, offline
 * or with a failed read, would look empty and be walked through first run.
 *
 * `state` is the tracker store's state (useTrackers()); `sync` is syncStore's
 * `{ online }` (useSync() or getSync()), and an offline device never opens
 * it. A replay from Settings is the onboarding store's job, not this
 * predicate's.
 */
export function needsOnboarding(state, sync) {
  if (!state || state.status !== 'ready') return false
  if (!state.loadedAt) return false
  if (sync && sync.online === false) return false
  return looksFirstRun(state)
}

/**
 * Does what the store holds look like first run (no trackers, no folders, no
 * `preferences.onboardedAt`), whether or not a load has confirmed it? The
 * gate (app/gate.js) uses it to keep an empty snapshot on the loading screen
 * until this session's first load says which it is.
 */
export function looksFirstRun(state) {
  if (!state) return false
  if (state.preferences?.value?.onboardedAt) return false
  if ((state.trackers || []).length) return false
  if ((state.folders || []).length) return false
  return true
}

// ---- the suggestions step (salvaged from onboarding/Onboarding.jsx) ----

const has = (set, id) => (set instanceof Set ? set.has(id) : (set || []).includes(id))

/**
 * The chosen personas' suggestions, de-duplicated: each preset is assigned to
 * the first chooser that suggests it (Essentials first when `essentials` is
 * on, then the personas in catalogue order, never in pick order), so a shared
 * suggestion like Sleep appears once and seeds once. A persona left with no
 * presets is dropped. Returns `[{ persona, presets }]`.
 */
export function buildGroups(selectedIds, essentials) {
  const chosen = [...(essentials ? [ESSENTIALS] : []), ...PERSONAS.filter((p) => (selectedIds || []).includes(p.id))]
  const seen = new Set()
  const out = []
  for (const persona of chosen) {
    const presets = []
    for (const pid of persona.presetIds) {
      if (seen.has(pid)) continue
      const preset = getPreset(pid)
      if (!preset) continue
      seen.add(pid)
      presets.push(preset)
    }
    if (presets.length) out.push({ persona, presets })
  }
  return out
}

/** Every suggested preset id, in review order: the default "keep all" set. */
export function groupPresetIds(groups) {
  return (groups || []).flatMap((g) => g.presets.map((p) => p.id))
}

/** The groups that start as folders: every group suggesting two or more trackers. */
export function defaultFolderIds(groups) {
  return new Set((groups || []).filter((g) => g.presets.length >= 2).map((g) => g.persona.id))
}

/**
 * The folders to seed: one per group the user kept as a folder (`folders`, a
 * Set or array of persona ids) that still holds two or more enabled presets
 * (`enabled`, a Set or array of preset ids). `[{ name, ids }]`; no icon, since
 * nothing draws or edits a folder's emoji.
 */
export function folderDefsFor(groups, folders, enabled) {
  return (groups || [])
    .filter((g) => has(folders, g.persona.id))
    .map((g) => ({
      name: g.persona.label,
      ids: g.presets.filter((p) => has(enabled, p.id)).map((p) => p.id),
    }))
    .filter((g) => g.ids.length >= 2)
}

/**
 * The trackers to seed, in review order, each once: `{ items, picked }` where
 * `items` is `seedOnboarding`'s input (`[{ id, substrate, fields }]`) and
 * `picked` the presets themselves. The fields come from
 * `trackerDraft.presetFields`, so a first-run tracker is serialized by the
 * same `buildFields` as one made by hand (the legacy first run's
 * `buildPresetFields`, with a yes-or-no's `scale: 0` and a manual step's
 * `done: false` written out). `now` dates goal deadlines and a project start.
 */
export function seedItemsFor(groups, enabled, { now = new Date() } = {}) {
  const items = []
  const picked = []
  const seen = new Set()
  for (const g of groups || []) {
    for (const p of g.presets) {
      if (!has(enabled, p.id) || seen.has(p.id)) continue
      seen.add(p.id)
      items.push({ id: p.id, substrate: p.substrate, fields: presetFields(p, { now }) })
      picked.push(p)
    }
  }
  return { items, picked }
}
