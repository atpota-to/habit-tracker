import { useCallback, useState } from 'react'
import { createTracker, refreshConnection, backfillWithFeedback, toggleFolderMember, useTrackers } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { sameRepo } from '../utils/spaceUri.js'
import {
  EMPTY_DRAFT,
  buildFields,
  blockerFor,
  pickPreset as pickPresetRule,
  withConnection,
  withDefaultGoal,
} from '../utils/trackerDraft.js'

/**
 * useTrackerDraft(initial?) → New tracker's draft and its one write.
 *
 *   draft, setDraft
 *   patch(p)          merge top-level fields (name, colour, goal, ...)
 *   patchConfig(p)    merge into `draft.config`
 *   pickPreset(p)     choose a kind (re-picking the chosen one keeps the draft)
 *   startConnect()    turn the draft into a counted collection
 *   toGoal()          give a yes-or-no its default habit goal, for the goal step
 *   blocker           what stops Create, in words ('' when nothing)
 *   canSubmit, willImport, submitting
 *   submit(d?)        create the tracker from `d` (a draft, else the current
 *                     one): `buildFields` → `createTracker`, then file
 *                     it in `draft.folderUri` when that folder is in the same
 *                     repo (a public folder must never list a space tracker),
 *                     then either import its history (when asked) or refresh
 *                     its connection. Resolves to the new tracker, or null
 *                     when it failed (the store toasts why).
 *
 * Salvaged from the legacy `components/CreateTrackerSheet.jsx`.
 *
 * @param {object} [initial]  a draft to start from (default `EMPTY_DRAFT`)
 */
export function useTrackerDraft(initial = EMPTY_DRAFT) {
  const { folders } = useTrackers()
  const [draft, setDraft] = useState(initial)
  const [submitting, setSubmitting] = useState(false)

  const patch = useCallback((p) => setDraft((d) => ({ ...d, ...p })), [])
  const patchConfig = useCallback((p) => setDraft((d) => ({ ...d, config: { ...d.config, ...p } })), [])
  const pickPreset = useCallback((p) => setDraft((d) => pickPresetRule(d, p)), [])
  const startConnect = useCallback(() => setDraft((d) => withConnection(d)), [])
  const toGoal = useCallback(() => setDraft((d) => withDefaultGoal(d)), [])

  const blocker = blockerFor(draft)
  const canSubmit = !!draft.substrate && !blocker
  const willImport = !!draft.connectionBackfill && !!draft.connection?.collection

  const submit = useCallback(
    async (given) => {
      // Called as an event handler, the argument is an event, not a draft.
      const d = given && typeof given === 'object' && 'substrate' in given ? given : draft
      if (submitting || !d?.substrate || blockerFor(d)) return null
      setSubmitting(true)
      try {
        const t = await createTracker(d.substrate, buildFields(d), { space: d.space || null })
        if (d.folderUri) {
          const folder = (folders || []).find((f) => f.uri === d.folderUri)
          if (folder && sameRepo(folder, t)) toggleFolderMember(folder, t.uri)
        }
        if (t?.value?.connection?.collection) {
          // A history import derives every day, so it replaces the forward refresh.
          if (d.connectionBackfill) {
            pushToast('Importing history…')
            backfillWithFeedback(t)
          } else {
            refreshConnection(t)
          }
        }
        return t
      } catch {
        return null
      } finally {
        setSubmitting(false)
      }
    },
    [draft, folders, submitting],
  )

  return { draft, setDraft, patch, patchConfig, pickPreset, startConnect, toGoal, blocker, canSubmit, willImport, submitting, submit }
}

export default useTrackerDraft
