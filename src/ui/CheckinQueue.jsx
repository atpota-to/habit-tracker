import { useId } from 'react'
import Emoji from './Emoji.jsx'
import { Icons } from './icons.jsx'
import { labelAttr } from './labels.js'
import s from './CheckinQueue.module.css'

/**
 * CheckinQueue: the desktop check-in's left column (spec 4.2, DD2 "Tonight"):
 * every card of this check-in in the order it asks. Answered ones show a
 * check and their reading and can be reopened; the current one sits on the
 * chip grey with aria-current="step" and reads "Now"; the rest lead with the
 * tracker's emoji (D-37; their label's dot where none is given). It sits on
 * the check-in page (data-surface="dark").
 *
 *   <CheckinQueue title="Tonight" items={[
 *     { id: 'water', name: 'Water', color: 'slate', state: 'done', reading: '8 of 8', onSelect },
 *     { id: 'mood', name: 'Mood', color: 'plum', state: 'current' },
 *     { id: 'run', name: 'Run', color: 'brick' },
 *   ]} />
 *
 * Props
 *   title         the column's heading ("Tonight"); headingLevel (2)
 *   items         [{ id, name, color, emoji?, state: 'done' | 'current' | 'todo'
 *                 (default), reading?, onSelect?, selectLabel? }]. A done
 *                 item with onSelect is a button named "Water, 8 of 8.
 *                 Change it" (selectLabel overrides "Change it").
 *   nowLabel      the current row's word ("Now")
 *   doneLabel     the reading of a done item without one ("Done")
 *   as            the root ("nav", as DD2 draws it; "div" drops the landmark)
 */
export default function CheckinQueue({
  title,
  headingLevel = 2,
  items = [],
  nowLabel = 'Now',
  doneLabel = 'Done',
  as: Tag = 'nav',
  className,
}) {
  const id = useId()
  const H = `h${Math.min(6, Math.max(1, headingLevel))}`
  return (
    <Tag className={[s.root, className].filter(Boolean).join(' ')} data-surface="dark" aria-labelledby={title ? `${id}-t` : undefined}>
      {title && (
        <H id={`${id}-t`} className={s.title}>
          {title}
        </H>
      )}
      <ol className={s.list} role="list">
        {items.map((it) => {
          const state = it.state || 'todo'
          const key = it.id ?? it.name
          const label = labelAttr(it.color, 'CheckinQueue')
          if (state === 'done') {
            const reading = it.reading ?? doneLabel
            const inner = (
              <>
                <span className={s.mark} aria-hidden="true">
                  <Icons.check size={16} />
                </span>
                {/* Real spaces between the words (the flex row draws none): "Water 8 of 8", not "Water8 of 8". */}
                <span className={s.name}>{it.name}</span>{' '}
                <span className={s.reading}>{reading}</span>
              </>
            )
            return (
              <li key={key} data-label={label}>
                {it.onSelect ? (
                  <button
                    type="button"
                    className={s.row}
                    data-state="done"
                    aria-label={`${it.name}, ${reading}. ${it.selectLabel ?? 'Change it'}`}
                    onClick={it.onSelect}
                  >
                    {inner}
                  </button>
                ) : (
                  <span className={s.row} data-state="done">
                    {inner}
                    <span className="sr">, done</span>
                  </span>
                )}
              </li>
            )
          }
          return (
            <li key={key} className={s.row} data-state={state} data-label={label} aria-current={state === 'current' ? 'step' : undefined}>
              <span className={s.mark} aria-hidden="true">
                {it.emoji ? <Emoji size={14}>{it.emoji}</Emoji> : <span className={s.dot} />}
              </span>
              <span className={s.name}>{it.name}</span>
              {state === 'current' && ' '}
              {state === 'current' && <span className={s.now}>{nowLabel}</span>}
            </li>
          )
        })}
      </ol>
    </Tag>
  )
}
