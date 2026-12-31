// A project's steps on its page (P6.5; data-map §2.12, §6.6): each step a
// checkbox you tick, in order; a linked step shows how its tracker's goal is
// going and ticks itself: it is read only, not disabled (an ink check when
// done, "Done · linked to …" in words, still in the tab order, and says why
// it can't be ticked), and a broken link (the tracker gone, or its goal
// removed) says so with Relink. Under the steps, the pace against the
// finish-by date, then "Add a step". The count is the head's ("6 of 12"),
// so the section doesn't repeat it.
//
// "Edit steps" turns the list into its editor, in place: rename (Enter or
// leaving the field saves), and per step a menu to link it to a tracker with
// a goal, unlink it, or remove it (with Undo). Change the order, under them,
// turns the fields into rows with Move up and Move down until its Done
// (shared/OrderList.jsx), so a name being typed has the row's width. Every
// edit is written at once (hooks/useProjectSteps.js). The inspector (compact)
// shows the checkboxes only.
import { useRef, useState } from 'react'
import { Button, Checkbox, CheckboxList, Field, Icons, Menu, Section, Swap } from '../../../ui'
import { useProjectSteps } from '../../../hooks/useProjectSteps.js'
import { MAX_STEPS, STEP_TITLE_MAX, linkCandidates, linkedTitle, paceLine, stepsModel } from '../../../utils/projectSteps.js'
import OrderList, { OrderButton } from '../../shared/OrderList.jsx'
import LinkStepSheet from './LinkStepSheet.jsx'
import { isReadOnly } from '../../../utils/limits.js'
import p from './Project.module.css'

const stepName = (m, i) => (m.title || '').trim() || `Step ${i + 1}`

function AddStep({ onAdd, onAddLinked, canLink, hidden }) {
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
    <div className={p.add} hidden={hidden}>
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
          <Button variant="outline" size="sm" icon={<Icons.plug size={16} />} onClick={onAddLinked}>
            Add a step linked to a tracker
          </Button>
        </div>
      )}
    </div>
  )
}

function EditRow({ m, index, steps, onRelink }) {
  const [text, setText] = useState(m.title || '')
  const name = stepName(m, index)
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
  const [wantOrdering, setOrdering] = useState(false)
  const [linking, setLinking] = useState(null) // { id, title, current } | { adding: true }
  const listRef = useRef(null)
  const archived = isReadOnly(tracker)
  const canChange = editable && !archived && !compact
  const candidates = canChange ? linkCandidates(ctx.trackers, { projectUri: tracker.uri, space: tracker.space || null }) : []
  const pace = compact ? '' : paceLine(tracker, ctx, now)
  const full = model.total >= MAX_STEPS
  // An order needs two: with one left (removed on another device), the fields come back.
  const ordering = wantOrdering && editing && canChange && model.total > 1
  if (wantOrdering && !ordering) setOrdering(false)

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
      headingLevel={headingLevel}
      // While the order is being changed its own Done is the way out.
      action={canChange && model.total && !ordering ? { label: editing ? 'Done' : 'Edit steps', onClick: () => setEditing((e) => !e) } : undefined}
    >
      <div className={p.body}>
        {/* None yet: the head says so, and the add field below is the way on (one fact, one place). */}
        {model.total === 0 && !canChange && <p className={p.note}>No steps yet.</p>}
        {model.total > 0 && (
          <Swap view={ordering ? 'order' : editing && canChange ? 'edit' : 'list'}>
            {ordering ? (
              <OrderList card label="Steps, in order" rows={model.rows.map((m, i) => ({ id: m.id, title: stepName(m, i), subtitle: m.note || undefined }))} onMove={(id, dir) => steps.move(id, dir)} />
            ) : editing && canChange ? (
              <ol className={p.editList} aria-label="Steps, in order" ref={listRef}>
                {model.rows.map((m, i) => (
                  <EditRow key={m.id} m={m} index={i} steps={stepsApi} onRelink={(row) => setLinking({ id: row.id, title: row.title, current: row.trackerUri || null })} />
                ))}
              </ol>
            ) : (
              <CheckboxList legend="Steps" hideLegend>
                {model.rows.map((m) => {
                  const id = `step-${tracker.rkey || 'p'}-${m.id}`
                  const linkedName = m.linked ? ctx.trackers?.find((t) => t.uri === m.trackerUri)?.value?.name : null
                  // A linked step is read only (it ticks itself), never a greyed, disabled box.
                  const readOnly = m.linked && editable && !archived
                  const relink = canChange && m.broken && (
                    <Button variant="text" size="sm" onClick={() => setLinking({ id: m.id, title: m.title, current: m.trackerUri || null })} aria-label={`Relink ${m.title || 'this step'}`}>
                      Relink
                    </Button>
                  )
                  const why = readOnly && !m.broken && (
                    <span id={`${id}-why`} className="sr">
                      {`Ticks itself when ${linkedName || 'that tracker'}'s goal is met.`}
                    </span>
                  )
                  // Checkbox spreads aria-describedby over its own, so this names the
                  // note line (`${id}-d`) on every row, plus the reason on a linked one.
                  return (
                    <Checkbox
                      key={m.id}
                      id={id}
                      row
                      className={readOnly ? p.readOnly : undefined}
                      label={m.title || 'A step'}
                      description={m.note || undefined}
                      checked={!!m.done}
                      disabled={!editable || archived}
                      aria-readonly={readOnly || undefined}
                      aria-describedby={[m.note ? `${id}-d` : '', why ? `${id}-why` : ''].filter(Boolean).join(' ') || undefined}
                      onClick={readOnly ? (e) => e.preventDefault() : undefined}
                      onChange={() => !m.linked && steps.toggle(m.id)}
                      trailing={
                        relink || why ? (
                          <>
                            {relink}
                            {why}
                          </>
                        ) : undefined
                      }
                    />
                  )
                })}
              </CheckboxList>
            )}
          </Swap>
        )}
        {editing && canChange && model.total > 1 && (
          <div>
            <OrderButton ordering={ordering} onChange={setOrdering} />
          </div>
        )}
        {pace && <p className={p.note}>{pace}</p>}
        {/* Hidden, not gone, while the order is changed: it keeps a name being typed. */}
        {canChange && !full && <AddStep hidden={ordering} onAdd={steps.add} onAddLinked={() => setLinking({ adding: true })} canLink={candidates.length > 0} />}
        {canChange && full && !ordering && <p className={p.note}>That's 100 steps, the most a project holds.</p>}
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
