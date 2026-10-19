// A project's steps on its page (P6.5; data-map §2.12, §6.6): each step a
// checkbox you tick, in order; a linked step shows how its tracker's goal is
// going and ticks itself (it can't be ticked by hand), and a broken link (the
// tracker gone, or its goal removed) says so with Relink. Under the steps,
// the pace against the finish-by date, then "Add a step".
//
// "Edit steps" turns the list into its editor, in place: rename (Enter or
// leaving the field saves), Move up and Move down, and per step a menu to
// link it to a tracker with a goal, unlink it, or remove it (with Undo).
// Every edit is written at once (hooks/useProjectSteps.js). The inspector
// (compact) shows the checkboxes only.
import { useRef, useState } from 'react'
import { Button, Checkbox, CheckboxList, Field, IconButton, Icons, Menu, Section } from '../../../ui'
import { useProjectSteps } from '../../../hooks/useProjectSteps.js'
import { MAX_STEPS, STEP_TITLE_MAX, linkCandidates, linkedTitle, paceLine, stepsMeta, stepsModel } from '../../../utils/projectSteps.js'
import LinkStepSheet from './LinkStepSheet.jsx'
import p from './Project.module.css'

function AddStep({ onAdd, onAddLinked, canLink }) {
  const [text, setText] = useState('')
  const [error, setError] = useState('')
  const ref = useRef(null)
  const add = async () => {
    const ok = await onAdd(text)
    if (!ok) {
      setError('Name the step first.')
      ref.current?.focus()
      return
    }
    setText('')
    setError('')
    ref.current?.focus()
  }
  return (
    <div className={p.add}>
      <Field
        ref={ref}
        label="Add a step"
        value={text}
        maxLength={STEP_TITLE_MAX}
        placeholder="Next step"
        autoComplete="off"
        error={error || undefined}
        onChange={(e) => {
          setText(e.target.value)
          if (error) setError('')
        }}
        onKeyDown={(e) => {
          if (e.key === 'Enter') {
            e.preventDefault()
            add()
          }
        }}
        trailing={
          <Button variant="text" size="sm" icon={<Icons.plus size={16} />} onClick={add} aria-disabled={!text.trim() || undefined} className={p.inField}>
            Add
          </Button>
        }
      />
      {canLink && (
        <div>
          <Button variant="text" size="sm" icon={<Icons.plug size={16} />} onClick={onAddLinked}>
            Add a step linked to a tracker
          </Button>
        </div>
      )}
    </div>
  )
}

function EditRow({ m, index, count, steps, onRelink }) {
  const [text, setText] = useState(m.title || '')
  const name = (m.title || '').trim() || `Step ${index + 1}`
  const commit = async () => {
    if (text.trim() === (m.title || '').trim()) return
    const ok = await steps.rename(m.id, text)
    if (!ok) setText(m.title || '')
  }
  return (
    <li className={p.editRow}>
      <Field
        label={`Step ${index + 1}`}
        value={text}
        maxLength={STEP_TITLE_MAX}
        autoComplete="off"
        hint={m.note || undefined}
        onChange={(e) => setText(e.target.value)}
        onBlur={commit}
        onKeyDown={(e) => {
          if (e.key === 'Enter') {
            e.preventDefault()
            commit()
          } else if (e.key === 'Escape' && text !== (m.title || '')) {
            e.stopPropagation()
            setText(m.title || '')
          }
        }}
      />
      <IconButton label={`Move ${name} up`} variant="bare" icon={<Icons.chevronDown size={18} className={p.up} />} aria-disabled={index === 0 || undefined} onClick={() => index > 0 && steps.move(m.id, -1)} />
      <IconButton label={`Move ${name} down`} variant="bare" icon={<Icons.chevronDown size={18} />} aria-disabled={index === count - 1 || undefined} onClick={() => index < count - 1 && steps.move(m.id, 1)} />
      <Menu
        label={`More for ${name}`}
        icon={<Icons.dots size={20} />}
        items={[
          { label: m.linked ? 'Change the link' : 'Link to a tracker', onSelect: () => onRelink(m) },
          ...(m.linked ? [{ label: 'Unlink it', onSelect: () => steps.link(m.id, '') }] : []),
          { label: 'Remove', onSelect: () => steps.remove(m.id), separated: true },
        ]}
      />
    </li>
  )
}

/**
 * @param {{ tracker, ctx: { trackers, entriesByTracker }, headingLevel?: 2|3,
 *   editable?: boolean, compact?: boolean, now?: Date }} props
 */
export default function ProjectSteps({ tracker, ctx, headingLevel = 2, editable = true, compact = false, now = new Date() }) {
  const model = stepsModel(tracker, ctx)
  const steps = useProjectSteps(tracker)
  const [editing, setEditing] = useState(false)
  const [linking, setLinking] = useState(null) // { id, title, current } | { adding: true }
  const listRef = useRef(null)
  const archived = !!tracker.value?.archivedAt
  const canChange = editable && !archived && !compact
  const candidates = canChange ? linkCandidates(ctx.trackers, { projectUri: tracker.uri, space: tracker.space || null }) : []
  const pace = compact ? '' : paceLine(tracker, ctx, now)
  const full = model.total >= MAX_STEPS

  const remove = (id, index) => {
    steps.remove(id)
    requestAnimationFrame(() => {
      const rows = listRef.current?.querySelectorAll(':scope > li') || []
      const row = rows[index] || rows[index - 1]
      row?.querySelector('input')?.focus()
    })
  }
  const stepsApi = { ...steps, remove: (id) => remove(id, model.rows.findIndex((m) => m.id === id)) }

  const onLink = async (uri) => {
    const l = linking
    setLinking(null)
    if (!l) return
    if (l.adding) {
      const c = candidates.find((x) => x.uri === uri)
      await steps.addLinked(uri, linkedTitle(c))
    } else await steps.link(l.id, uri)
  }

  return (
    <Section
      title="Steps"
      meta={stepsMeta(model) || undefined}
      headingLevel={headingLevel}
      action={canChange && model.total ? { label: editing ? 'Done' : 'Edit steps', onClick: () => setEditing((e) => !e) } : undefined}
    >
      <div className={p.body}>
        {model.total === 0 && <p className={p.note}>{canChange ? 'No steps yet. Add the first one.' : 'No steps yet.'}</p>}
        {model.total > 0 &&
          (editing && canChange ? (
            <ol className={p.editList} aria-label="Steps, in order" ref={listRef}>
              {model.rows.map((m, i) => (
                <EditRow key={m.id} m={m} index={i} count={model.total} steps={stepsApi} onRelink={(row) => setLinking({ id: row.id, title: row.title, current: row.trackerUri || null })} />
              ))}
            </ol>
          ) : (
            <CheckboxList legend="Steps" hideLegend>
              {model.rows.map((m) => (
                <Checkbox
                  key={m.id}
                  row
                  label={m.title || 'A step'}
                  description={m.note || undefined}
                  checked={!!m.done}
                  disabled={m.linked || !editable || archived}
                  onChange={() => steps.toggle(m.id)}
                  trailing={
                    canChange && m.broken ? (
                      <Button variant="text" size="sm" onClick={() => setLinking({ id: m.id, title: m.title, current: m.trackerUri || null })} aria-label={`Relink ${m.title || 'this step'}`}>
                        Relink
                      </Button>
                    ) : undefined
                  }
                />
              ))}
            </CheckboxList>
          ))}
        {pace && <p className={p.note}>{pace}</p>}
        {canChange && !full && <AddStep onAdd={steps.add} onAddLinked={() => setLinking({ adding: true })} canLink={candidates.length > 0} />}
        {canChange && full && <p className={p.note}>That's 100 steps, the most a project holds.</p>}
      </div>
      {canChange && (
        <LinkStepSheet
          open={!!linking}
          onClose={() => setLinking(null)}
          adding={!!linking?.adding}
          stepTitle={linking?.title}
          current={linking?.current || null}
          candidates={candidates}
          onLink={onLink}
        />
      )}
    </Section>
  )
}
