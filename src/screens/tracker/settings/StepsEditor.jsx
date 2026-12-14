// A project's steps as a draft (P6.5): the editor New tracker's project step
// and a tracker's settings share, written by the page's one Save
// (trackerForm.mergeMilestones / trackerDraft.serializeMilestones). One
// field per step, in order, with Move up, Move down and a menu to link it to
// a tracker with a goal (it then ticks itself when that goal is met), unlink
// it, or remove it (with Undo); then "Add a step" and "Add a step linked to a tracker".
// A link names only a tracker kept where the project is kept (the leak
// rule): `space` is the project's space, or null for the public repo.
import { useRef, useState } from 'react'
import { Button, Field, IconButton, Icons, Menu } from '../../../ui'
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
import LinkStepSheet from '../project/LinkStepSheet.jsx'
import s from './Form.module.css'

export { MAX_STEPS }

/**
 * @param {{ steps: Array<{ id, title, trackerUri?, done? }>, onChange: Function,
 *   space?: string|null, linkedName?: (uri: string) => string }} props
 *   (`linkedName` is no longer needed: the editor reads the trackers itself)
 */
export default function StepsEditor({ steps = [], onChange, space = null }) {
  const { trackers, entriesByTracker } = useTrackers()
  // A link to a goal over a private column waits for the parts (D-26), as the page's step does.
  const partsState = usePartsState()
  const boxRef = useRef(null)
  const latest = useRef(steps)
  latest.current = steps
  const [linking, setLinking] = useState(null) // { id, title, current } | { adding: true }
  // A move keeps focus on its button; this says where the step went.
  const [said, setSaid] = useState('')
  const candidates = linkCandidates(trackers, { space })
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
  const move = (m, i, dir) => {
    const j = i + dir
    if (j < 0 || j >= steps.length) return
    onChange(moveStep(steps, m.id, dir))
    setSaid(`${(m.title || '').trim() || `Step ${i + 1}`} moved to ${j + 1} of ${steps.length}.`)
  }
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
        <ol className={s.list} aria-label="Steps">
          {steps.map((m, i) => {
            const n = i + 1
            const name = (m.title || '').trim() || `Step ${n}`
            const note = m.trackerUri ? notes.get(m.id) || 'Linked to another tracker' : m.done ? 'Done' : ''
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
                <IconButton label={`Move ${name} up`} variant="bare" icon={<Icons.chevronDown size={18} className={s.up} />} aria-disabled={i === 0 || undefined} onClick={() => move(m, i, -1)} />
                <IconButton
                  label={`Move ${name} down`}
                  variant="bare"
                  icon={<Icons.chevronDown size={18} />}
                  aria-disabled={i === steps.length - 1 || undefined}
                  onClick={() => move(m, i, 1)}
                />
                <Menu
                  label={`More for ${name}`}
                  items={[
                    { label: m.trackerUri ? 'Change the link' : 'Link to a tracker', onSelect: () => setLinking({ id: m.id, title: m.title, current: m.trackerUri || null }) },
                    ...(m.trackerUri ? [{ label: 'Unlink it', onSelect: () => onChange(linkStep(steps, m.id, '')) }] : []),
                    { label: 'Remove', onSelect: () => remove(m.id), separated: true },
                  ]}
                />
              </li>
            )
          })}
        </ol>
      )}
      {steps.length < MAX_STEPS ? (
        <div className={s.actions}>
          <Button variant="outline" size="sm" icon={<Icons.plus size={16} />} onClick={add}>
            Add a step
          </Button>
          {candidates.length > 0 && (
            <Button variant="text" size="sm" icon={<Icons.plug size={16} />} onClick={() => setLinking({ adding: true })}>
              Add a step linked to a tracker
            </Button>
          )}
        </div>
      ) : (
        <p className={s.note}>That's 100 steps, the most a project holds.</p>
      )}
      <p className="sr" role="status">
        {said}
      </p>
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
