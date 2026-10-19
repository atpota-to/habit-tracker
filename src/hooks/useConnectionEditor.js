import { useCallback, useEffect, useState } from 'react'
import { connectTracker, disconnectTracker, backfillWithFeedback } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { cleanConnection, hasConnection } from '../utils/connection.js'
import { connectionBlocker, editableConnection } from '../utils/connectionForm.js'

/**
 * useConnectionEditor(tracker, { onSaved }) → editing a number tracker's
 * auto-tracking connection in its settings (plan P6.9).
 *
 *   connected, connection   whether it logs itself, and the stored config
 *   editing, draft          the form's state; begin() opens it on a copy of
 *                           the stored config (conditions get row ids,
 *                           connectionForm.editableConnection) or a fresh
 *                           count; cancel() closes it
 *   setDraft(c)             what the connection form emits
 *   blocker                 what stops Save, in words ('' when nothing)
 *   importPast              also bring in past history on save; setImportPast(b)
 *   save()                  write the cleaned connection, THEN import if asked
 *                           (the import reads the config just written);
 *                           onSaved(connection) hears what was written
 *   disconnect()            stop auto-tracking; logged data stays
 *   backfill()              bring in past history now
 *   saving, backfilling     in flight
 *
 * Salvaged from the legacy `TrackerSettings.jsx#ConnectionSettings`.
 *
 * @param {object} tracker
 * @param {{ onSaved?: (connection: object) => void }} [opts]
 */
export function useConnectionEditor(tracker, { onSaved } = {}) {
  const connected = hasConnection(tracker)
  const connection = tracker?.value?.connection || null
  const [editing, setEditing] = useState(false)
  const [draft, setDraft] = useState(null)
  const [importPast, setImportPast] = useState(false)
  const [saving, setSaving] = useState(false)
  const [backfilling, setBackfilling] = useState(false)

  useEffect(() => {
    setEditing(false)
    setDraft(null)
    setImportPast(false)
  }, [tracker?.uri])

  const begin = useCallback(() => {
    setDraft(editableConnection(connection))
    setEditing(true)
  }, [connection])

  const cancel = useCallback(() => {
    setEditing(false)
    setImportPast(false)
  }, [])

  const backfill = useCallback(async () => {
    setBackfilling(true)
    try {
      await backfillWithFeedback(tracker)
    } finally {
      setBackfilling(false)
    }
  }, [tracker])

  const blocker = draft ? connectionBlocker(draft) : ''

  const save = useCallback(async () => {
    const why = connectionBlocker(draft || {})
    const c = why ? null : cleanConnection(draft)
    if (!c) {
      pushToast(`${why || 'Pick where it counts from'}.`)
      return false
    }
    const alsoImport = importPast
    const was = connected
    setSaving(true)
    try {
      await connectTracker(tracker, c)
      setEditing(false)
      setImportPast(false)
      onSaved?.(c)
      pushToast(alsoImport ? `${was ? 'Saved' : 'Connected'}. Bringing in past history…` : was ? 'Saved. It counts the new way from now on.' : 'Connected. It logs itself from now on.')
    } finally {
      setSaving(false)
    }
    if (alsoImport) await backfill()
    return true
  }, [draft, importPast, tracker, backfill, connected, onSaved])

  const disconnect = useCallback(async () => {
    await disconnectTracker(tracker)
    setEditing(false)
    pushToast('Disconnected. What it counted stays.')
  }, [tracker])

  return {
    connected,
    connection,
    editing,
    draft,
    setDraft,
    blocker,
    importPast,
    setImportPast,
    begin,
    cancel,
    save,
    disconnect,
    backfill,
    saving,
    backfilling,
  }
}

export default useConnectionEditor
