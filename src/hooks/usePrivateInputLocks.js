// Which of a form row's inputs are locked, and why (D-26, P8.3): a private
// column's value goes in the row's part in the personal space, so where that
// can't be written (spaces off on this device, or no personal space yet) its
// input is locked with "Kept in your private space, which isn't available
// here."; editing a row whose parts this session hasn't read yet locks it
// with "…, which hasn't loaded yet." The rule is
// utils/fieldPrivacy.js#privateInputLocks; this binds it to the space store
// (is the part writable here) and the tracker store (were the parts read).
//
//   const locks = usePrivateInputLocks(tracker, row)   // { [key]: words }
//
// `row` is the row being edited as the store holds it (joined with its part
// when it has one), or null for a new row. A form with no private column and
// no part gets the one frozen {} back, so it renders exactly as before.
import { useMemo } from 'react'
import { useSpaces } from '../state/spaceStore.js'
import { privatePartSpace, useTrackers } from '../state/trackerStore.js'
import { privateInputLocks, privatePartsHold } from '../utils/fieldPrivacy.js'

export function usePrivateInputLocks(tracker, row = null) {
  // Both stores re-render this when what it reads changes: the space state
  // behind privatePartSpace(), and the store's `partsAt` and joined rows.
  useSpaces()
  const store = useTrackers()
  const writable = !!privatePartSpace()
  const loaded = store.partsAt != null || !!row?.part
  return useMemo(() => privateInputLocks(tracker, { writable, loaded, row }), [tracker, writable, loaded, row])
}

// Spaces are known not to work here, or there is no personal space to hold
// parts: the parts can't be read on this device. A probe still out, or one
// that got no answer, is not a "no" (the store holds what it had).
function partsUnreachable(sp) {
  if (sp.status === 'unsupported') return sp.reason != null
  return sp.status === 'ready' && sp.supported && !sp.personal && !sp.error
}

/**
 * Whether the owner's figures over a form's private columns can be worked
 * out yet: null (nothing to wait for), 'loading' (the parts may still be
 * read) or 'unavailable' (they can't be read on this device), over
 * utils/fieldPrivacy.js#privatePartsHold. A tracker's tiles wait or say so,
 * and its list lines are left out meanwhile (architecture rule 9).
 */
export function usePrivatePartsHold(tracker, entries) {
  const sp = useSpaces()
  const store = useTrackers()
  const reachable = !!privatePartSpace() || !partsUnreachable(sp)
  return privatePartsHold(tracker, entries, { read: store.partsAt != null, reachable })
}

export default usePrivateInputLocks
