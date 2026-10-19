import { useRef } from 'react'

let seq = 0
const nextId = () => `r${++seq}`

/**
 * useStableRowIds(list) → stable React keys for a list of plain strings
 * that the person edits in place (a choice vocabulary, a tracker's
 * categories). The string is the row's own input, so it cannot be its key:
 * a key that changed on every keystroke would remount the field under the
 * caret. Each row gets a local id that follows it through renames, moves and
 * removals.
 *
 * Call the returned helpers alongside the change you make to the list:
 *   const rows = useStableRowIds(items)
 *   rows.ids[i]                                  the key for row i
 *   rows.onAdd(); onChange([...items, t])
 *   rows.onRemove(i); onChange(items.filter((_, j) => j !== i))
 *   rows.onMove(from, to); onChange(moved)
 * When the parent replaces the list with one of another length, the ids that
 * still line up are kept.
 *
 * Salvaged from the legacy `VocabularyEditor.jsx` and `TimeInputConfig.jsx`.
 *
 * @param {string[]} list
 */
export function useStableRowIds(list) {
  const items = list || []
  const idsRef = useRef([])
  if (idsRef.current.length !== items.length) {
    idsRef.current = items.map((_, i) => idsRef.current[i] || nextId())
  }
  return {
    ids: idsRef.current,
    onAdd() {
      idsRef.current = [...idsRef.current, nextId()]
    },
    onRemove(i) {
      idsRef.current = idsRef.current.filter((_, j) => j !== i)
    },
    onMove(from, to) {
      const ids = idsRef.current.slice()
      if (from === to || from < 0 || to < 0 || from >= ids.length || to >= ids.length) return
      ids.splice(to, 0, ids.splice(from, 1)[0])
      idsRef.current = ids
    },
  }
}

export default useStableRowIds
