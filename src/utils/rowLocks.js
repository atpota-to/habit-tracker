// A form row's locked inputs (pure, D-26, P8.3): the columns whose input is
// locked while a row is logged or edited, and what the required check and the
// write skip because of them. The locks themselves are
// utils/fieldPrivacy.js#privateInputLocks ({ [key]: words }, the one frozen {}
// when none), read through hooks/usePrivateInputLocks.js; these helpers only
// apply them, so a form with no locked column reads exactly as it did (the
// same arrays and objects come back).
//
// Pure (architecture rule 10). scripts/check-checkin-flow.mjs asserts it.

const NO_KEYS = Object.freeze([])

const isObj = (x) => !!x && typeof x === 'object' && !Array.isArray(x)
const lockedSet = (locks) => new Set(lockedKeys(locks))

/** The keys a row's locks hold, in their order (one frozen [] when none). */
export function lockedKeys(locks) {
  if (!isObj(locks)) return NO_KEYS
  const keys = Object.keys(locks).filter((k) => typeof locks[k] === 'string' && locks[k] !== '')
  return keys.length ? keys : NO_KEYS
}

/**
 * A form's column defs without its locked ones, so the required check
 * (dataset.js#missingRequired) and "is there anything to save" skip a column
 * that can't be written here. The same array when nothing is locked.
 */
export function unlockedDefs(defs, locks) {
  const list = Array.isArray(defs) ? defs : []
  const locked = lockedSet(locks)
  if (!locked.size || !list.some((f) => locked.has(f?.key))) return list
  return list.filter((f) => !locked.has(f?.key))
}

/**
 * A row's `#fieldValue[]` without its locked columns' values: what a NEW row
 * logs where a private column can't be written (nothing held there to keep).
 * The same array when nothing is locked.
 */
export function withoutLocked(fields, locks) {
  const list = Array.isArray(fields) ? fields : []
  const locked = lockedSet(locks)
  if (!locked.size || !list.some((fv) => locked.has(fv?.key))) return list
  return list.filter((fv) => !locked.has(fv?.key))
}

/**
 * A draft ({ key: string | bool }) with each locked key set as `from` holds
 * it (the row being edited, read whole; a blank draft for a new row): a
 * locked input can't be typed into, so it always shows what is held. `keys`
 * names more keys to refresh (one that was locked a moment ago). The same
 * draft when nothing differs.
 */
export function heldDraft(draft, from, locks, keys = NO_KEYS) {
  const d = isObj(draft) ? draft : {}
  const src = isObj(from) ? from : {}
  let next = null
  for (const k of new Set([...lockedKeys(locks), ...(Array.isArray(keys) ? keys : [])])) {
    if (!(k in src) || d[k] === src[k]) continue
    next = next || { ...d }
    next[k] = src[k]
  }
  return next || draft
}

/**
 * The row a form's measured cells were seeded from (dataset.js#draftToFields'
 * `seed`), with `keys`' values taken from `row` instead: the cells that just
 * unlocked now read the row as the store holds it, so a figure left as it
 * reads keeps its exact stored value. `row` itself when there was no seed;
 * the same seed when `keys` is empty.
 */
export function seedWith(seed, row, keys) {
  const ks = new Set(Array.isArray(keys) ? keys : [])
  if (!ks.size) return seed
  if (!seed) return row || seed
  const own = Array.isArray(seed.value?.fields) ? seed.value.fields : []
  const theirs = Array.isArray(row?.value?.fields) ? row.value.fields : []
  const fields = [...own.filter((fv) => !ks.has(fv?.key)), ...theirs.filter((fv) => ks.has(fv?.key))]
  return { ...seed, value: { ...(seed.value || {}), fields } }
}

/**
 * New rows' `#fieldValue[]`s logged together (a repeat of the last session)
 * where some columns are locked: the locked values stay only in the FIRST row
 * that holds any, so the store, which never writes them to the public entry
 * and says so in one toast, says it once rather than once a row; every later
 * row leaves them out. The same list, and rows, when nothing is locked.
 */
export function lockedOnce(rows, locks) {
  const list = Array.isArray(rows) ? rows : []
  const locked = lockedSet(locks)
  if (!locked.size) return list
  let told = false
  let changed = false
  const next = list.map((fields) => {
    const holds = Array.isArray(fields) && fields.some((fv) => locked.has(fv?.key))
    if (!holds) return fields
    if (!told) {
      told = true
      return fields
    }
    changed = true
    return withoutLocked(fields, locks)
  })
  return changed ? next : list
}
