import { useCallback, useEffect, useState } from 'react'
import { connectTracker, disconnectTracker, backfillWithFeedback } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { cleanConnection, hasConnection } from '../utils/connection.js'

/**
 * useConnectionEditor(tracker) → editing a number tracker's auto-tracking
 * connection in its settings.
 *
 *   connected, connection   whether it logs itself, and the stored config
 *   editing, draft          the form's state; begin() opens it on the stored
 *                           config (or a fresh count), cancel() closes it
 *   setDraft(c)             what the connection form emits
 *   importPast              also import the past on save; setImportPast(b)
 *   save()                  write the cleaned connection, THEN import if asked
 *                           (the import reads the config just written)
 *   disconnect()            stop auto-tracking; logged data stays
 *   backfill()              import the history now
 *   saving, backfilling     in flight
 *
 * Salvaged from the legacy `TrackerSettings.jsx#ConnectionSettings`.
 *
 * @param {object} tracker
 */
export function useConnectionEditor(tracker) {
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
    setDraft(connection ? { ...connection } : { metric: 'count', dateField: 'createdAt' })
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

  const save = useCallback(async () => {
    const c = cleanConnection(draft)
    if (!c) {
      pushToast('Pick a collection to connect.')
      return false
    }
    const alsoImport = importPast
    setSaving(true)
    try {
      await connectTracker(tracker, c)
      setEditing(false)
      setImportPast(false)
      pushToast(alsoImport ? 'Connected. Importing history…' : 'Connected. It logs itself now.')
    } finally {
      setSaving(false)
    }
    if (alsoImport) await backfill()
    return true
  }, [draft, importPast, tracker, backfill])

  const disconnect = useCallback(async () => {
    await disconnectTracker(tracker)
    setEditing(false)
    pushToast('Disconnected. Everything already logged stays.')
  }, [tracker])

  return {
    connected,
    connection,
    editing,
    draft,
    setDraft,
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
