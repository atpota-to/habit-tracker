// A project's steps as a draft (P6.5): the editor New tracker's project step
// and a tracker's settings share, written by the page's one Save
// (trackerForm.mergeMilestones / trackerDraft.serializeMilestones). One
// field per step, in order, with a menu to link it to a tracker with a goal
// (it then ticks itself when that goal is met), unlink it, or remove it (with
// Undo); then "Add a step", "Add a step linked to a tracker" and "Change the
// order", which turns the fields into rows with Move up and Move down until
// its Done (shared/OrderList.jsx).
// A link names only a tracker kept where the project is kept (the leak
// rule): `space` is the project's space, or null for the public repo.
import { useRef, useState } from 'react'
import { Button, Field, Icons, Menu, Swap } from '../../../ui'
import { usePartsState, useTrackers } from '../../../state/trackerStore.js'
import { pushToast } from '../../../state/toastStore.js'
import { generateRkey } from '../../../utils/tid.js'
import { resolveMilestones } from '../../../utils/project.js'
import {
  MAX_STEPS,
  STEP_TITLE_MAX,
  addStep,
  linkCandidates,
  linkStep,
  linkedTitle,
  moveStep,
  removeStep,
  renameStep,
  restoreStep,
  stepNote,
} from '../../../utils/projectSteps.js'
import OrderList, { OrderButton } from '../../shared/OrderList.jsx'
import LinkStepSheet from '../project/LinkStepSheet.jsx'
import s from './Form.module.css'

export { MAX_STEPS }

/**
 * @param {{ steps: Array<{ id, title, trackerUri?, done? }>, onChange: Function,
 *   space?: string|null, links?: boolean, linkedName?: (uri: string) => string }} props
 *   `links` false offers no links: a challenge's steps are everyone's (D-57).
 *   (`linkedName` is no longer needed: the editor reads the trackers itself)
 */
export default function StepsEditor({ steps = [], onChange, space = null, links = true }) {
  const { trackers, entriesByTracker } = useTrackers()
  // A link to a goal over a private column waits for the parts (D-26), as the page's step does.
  const partsState = usePartsState()
  const boxRef = useRef(null)
  const latest = useRef(steps)
  latest.current = steps
  const [linking, setLinking] = useState(null) // { id, title, current } | { adding: true }
  const [wantOrdering, setOrdering] = useState(false)
  const ordering = wantOrdering && steps.length > 1
  if (wantOrdering && !ordering) setOrdering(false)
  const full = steps.length >= MAX_STEPS
  const candidates = links ? linkCandidates(trackers, { space }) : []
  // A linked row's line, worked out as the page would ("Linked to Run, 14.1 of 20 km").
  const notes = new Map(resolveMilestones({ value: { milestones: steps } }, trackers, entriesByTracker, undefined, { partsState }).map((m) => [m.id, m.linked ? stepNote(m, trackers) : '']))

  const focusAt = (i) =>
    requestAnimationFrame(() => {
      const inputs = boxRef.current?.querySelectorAll('ol input') || []
      const el = inputs[Math.max(0, Math.min(i, inputs.length - 1))]
      if (el) el.focus()
      else boxRef.current?.querySelector('button')?.focus()
    })

  const add = () => {
    if (steps.length >= MAX_STEPS) return
    onChange(addStep(steps, { id: generateRkey(), title: '' }))
    focusAt(steps.length)
  }
  const remove = (id) => {
    const { steps: next, removed, index } = removeStep(steps, id)
    if (!removed) return
    onChange(next)
    focusAt(index)
    pushToast(`Removed ${String(removed.title || '').trim() || 'the step'}`, 'info', 6000, {
      label: 'Undo',
      onAction: () => onChange(restoreStep(latest.current, removed, index)),
    })
  }
  const nameOf = (m, i) => (m.title || '').trim() || `Step ${i + 1}`
  const noteOf = (m) => (m.trackerUri ? notes.get(m.id) || 'Linked to another tracker' : m.done ? 'Done' : '')
  const onLink = (uri) => {
    const l = linking
    setLinking(null)
    if (!l) return
    const c = candidates.find((x) => x.uri === uri)
    if (l.adding) {
      onChange(addStep(steps, { id: generateRkey(), title: linkedTitle(c), trackerUri: uri }))
      focusAt(steps.length)
      return
    }
    let next = linkStep(steps, l.id, uri)
    // A blank step takes its linked goal's words as its name.
    if (uri && !String(l.title || '').trim()) next = renameStep(next, l.id, linkedTitle(c))
    onChange(next)
  }

  return (
    <div className={s.tight} ref={boxRef}>
      {steps.length > 0 && (
        <Swap view={ordering ? 'order' : 'edit'}>
          {ordering ? (
            <OrderList card label="Steps" rows={steps.map((m, i) => ({ id: m.id, title: nameOf(m, i), subtitle: noteOf(m) || undefined }))} onMove={(id, dir) => onChange(moveStep(steps, id, dir))} />
          ) : (
            <ol className={s.list} aria-label="Steps">
              {steps.map((m, i) => {
                const n = i + 1
                const name = nameOf(m, i)
                const note = noteOf(m)
                return (
                  <li key={m.id} className={s.stepRow}>
                    <Field
                      label={`Step ${n}`}
                      value={m.title || ''}
                      maxLength={STEP_TITLE_MAX}
                      placeholder={n === 1 ? 'Plan it' : 'Next step'}
                      autoComplete="off"
                      hint={note || undefined}
                      onChange={(e) => onChange(renameStep(steps, m.id, e.target.value))}
                      onKeyDown={(e) => {
                        // Enter on the last step adds the next one; never submits the page.
                        if (e.key === 'Enter') {
                          e.preventDefault()
                          if (i === steps.length - 1 && (m.title || '').trim()) add()
                        }
                      }}
                    />
                    <Menu
                      label={`More for ${name}`}
                      items={[
                        ...(links ? [{ label: m.trackerUri ? 'Change the link' : 'Link to a tracker', onSelect: () => setLinking({ id: m.id, title: m.title, current: m.trackerUri || null }) }] : []),
                        ...(m.trackerUri ? [{ label: 'Unlink it', onSelect: () => onChange(linkStep(steps, m.id, '')) }] : []),
                        { label: 'Remove', onSelect: () => remove(m.id), separated: links },
                      ]}
                    />
                  </li>
                )
              })}
            </ol>
          )}
        </Swap>
      )}
      {(!full || steps.length > 1) && (
        <div className={s.actions}>
          {!full && !ordering && (
            <Button variant="outline" size="sm" icon={<Icons.plus size={16} />} onClick={add}>
              Add a step
            </Button>
          )}
          {!full && !ordering && candidates.length > 0 && (
            <Button variant="outline" size="sm" icon={<Icons.plug size={16} />} onClick={() => setLinking({ adding: true })}>
              Add a step linked to a tracker
            </Button>
          )}
          {steps.length > 1 && <OrderButton ordering={ordering} onChange={setOrdering} />}
        </div>
      )}
      {full && !ordering && <p className={s.note}>That's 100 steps, the most a project holds.</p>}
      <LinkStepSheet
        open={!!linking}
        onClose={() => setLinking(null)}
        adding={!!linking?.adding}
        stepTitle={linking?.title}
        current={linking?.current || null}
        candidates={candidates}
        onLink={onLink}
      />
    </div>
  )
}
