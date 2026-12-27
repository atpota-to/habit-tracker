import { useCallback } from 'react'
import {
  addLinkedMilestone,
  addMilestone,
  moveMilestone,
  relinkMilestone,
  removeMilestone,
  renameMilestone,
  toggleMilestone,
  trackerByUri,
  updateTracker,
} from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { stepsInOrder } from '../utils/project.js'
import { clampStepTitle, restoreStep } from '../utils/projectSteps.js'

/**
 * useProjectSteps(project) → a project page's step edits, written at once
 * through the store's one project chokepoint (data-map §2.12, offline first):
 *
 *   toggle(id)             tick or untick a step you tick (a linked step refuses, with the store's toast)
 *   add(title)             a step at the end (a blank title is refused: false)
 *   addLinked(uri, title)  a step that ticks itself from a tracker's goal
 *   rename(id, title)      a blank title is refused (false)
 *   move(id, -1 | 1)       up or down
 *   link(id, uri | '')     link to a tracker, or unlink ('')
 *   remove(id)             with Undo, which puts it back where it was drawn
 *
 * Each reads the project's current record, so two quick edits never undo
 * each other.
 */
export function useProjectSteps(project) {
  const uri = project?.uri
  const cur = useCallback(() => trackerByUri(uri) || project, [uri, project])
  // Both of the lexicon's limits (graphemes and bytes), or the PDS refuses the whole project.
  const clean = (t) => clampStepTitle(t)

  const toggle = useCallback((id) => toggleMilestone(cur(), id), [cur])
  const add = useCallback(
    async (title) => {
      const t = clean(title)
      if (!t) return false
      await addMilestone(cur(), t)
      return true
    },
    [cur],
  )
  const addLinked = useCallback(
    async (trackerUri, title) => {
      if (!trackerUri) return false
      const res = await addLinkedMilestone(cur(), { trackerUri, title: clean(title) || 'Linked step' })
      return res?.ok !== false
    },
    [cur],
  )
  const rename = useCallback(
    async (id, title) => {
      const t = clean(title)
      if (!t) return false
      await renameMilestone(cur(), id, t)
      return true
    },
    [cur],
  )
  const move = useCallback((id, dir) => moveMilestone(cur(), id, dir), [cur])
  const link = useCallback((id, trackerUri) => relinkMilestone(cur(), id, trackerUri || ''), [cur])
  const remove = useCallback(
    async (id) => {
      const before = cur()
      const list = stepsInOrder(before?.value?.milestones)
      const index = list.findIndex((m) => m.id === id)
      if (index < 0) return false
      const removed = list[index]
      await removeMilestone(before, id)
      pushToast(`Removed ${removed.title || 'the step'}`, 'info', 6000, {
        label: 'Undo',
        onAction: () => {
          const now = cur()
          const steps = stepsInOrder(now?.value?.milestones)
          const back = restoreStep(steps, removed, index)
          if (back === steps) return undefined // it is there already
          return updateTracker(now, { milestones: back.map((m, k) => ({ ...m, order: k })) })
        },
      })
      return true
    },
    [cur],
  )

  return { toggle, add, addLinked, rename, move, link, remove }
}

export default useProjectSteps
