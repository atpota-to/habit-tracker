// A list while its order is being changed: each row its name, the line under
// it, and Move up and Move down as round, filled buttons, with nothing else on
// the row. Behind "Change the order" on Check-ins, a project's steps and a
// time tracker's categories, so the rows you edit keep their width for the
// words (spec §6, "Putting a list in order"), and a page of a group's Rules
// sheet.
//
//   <OrderList label="Steps" card rows={[{ id, title, subtitle }]} onMove={(id, dir, ids) => …} />
//   <OrderButton ordering={ordering} onChange={setOrdering} />
//
// `card`: on desktop, where it stands on the canvas, the list has a surface
// card of its own, on which the round buttons show. OrderButton goes under it.
// `takesFocus`: the first row's Move down has focus as the list is drawn, for
// one that takes the place of the button that opened it.
// `onMove` writes the move as its screen does (at once, or into a draft);
// `ids` is the whole new order. Focus stays on the button that moved the row
// and a live line says where the row went. At an end the button stays
// focusable and says aria-disabled. A moved row slides to its new place, and
// the one it passes to its own (spec §3.5); neither under reduced motion.
import { useLayoutEffect, useRef, useState } from 'react'
import { Button, IconButton, Icons, List, ListRow } from '../../ui'
import { moveIn } from '../../utils/checkinSetup.js'
import { prefersReducedMotion } from '../../utils/geom.js'
import s from './OrderList.module.css'

/** Where a row is drawn in its list and how faded, part way through a slide or not. */
function drawn(li) {
  if (!li) return { top: 0, opacity: 1 }
  const { transform, opacity } = getComputedStyle(li)
  return { top: li.offsetTop + (transform && transform !== 'none' ? new DOMMatrixReadOnly(transform).m42 : 0), opacity: Number(opacity) }
}

/** Every row from how it was drawn (`was`, by id) to where it is now. The one
 *  this move passed fades in, so the two lines of words never read as one; one
 *  still on its way from the last move carries on. Returns the slides, for the
 *  next press to stop. */
function slide(was, passed, rowOf) {
  if (prefersReducedMotion()) return []
  const css = getComputedStyle(document.documentElement)
  // Milliseconds here, but the build writes 220ms as .22s.
  const time = css.getPropertyValue('--dur-card').trim()
  const duration = (parseFloat(time) || 0) * (time.endsWith('ms') ? 1 : 1000)
  const easing = css.getPropertyValue('--ease-out').trim() || 'ease-out'
  return [...was].flatMap(([id, { top, opacity }]) => {
    const li = rowOf(id)
    const from = li ? top - li.offsetTop : 0
    if (!from || !li.animate) return []
    return [li.animate([{ transform: `translateY(${from}px)`, opacity: id === passed ? 0 : opacity }, { transform: 'none', opacity: 1 }], { duration, easing })]
  })
}

const movedTo = (title, dir, index, total) => `${title} moved to ${index + 1} of ${total}.`

/**
 * @param {{ rows: Array<{ id, title: string, subtitle?: string }>, onMove: (id, dir: -1|1, ids: Array) => void,
 *   label?: string, labelledBy?: string, card?: boolean, takesFocus?: boolean, words?: (title, dir, index, total) => string }} props
 */
export default function OrderList({ rows, onMove, label, labelledBy, card = false, takesFocus = false, words = movedTo }) {
  const [said, setSaid] = useState('')
  const refs = useRef(new Map())
  const focusAfter = useRef(null)
  const slides = useRef([])
  const rowOf = (id) => refs.current.get(`${id}|1`)?.closest('li')
  useLayoutEffect(() => {
    if (takesFocus) refs.current.get(`${rows[0]?.id}|1`)?.focus({ preventScroll: true })
  }, []) // eslint-disable-line react-hooks/exhaustive-deps
  // The store may write the new order a moment later, and moving the row's
  // node takes focus off its button: put it back once the row is in its new
  // place.
  useLayoutEffect(() => {
    const f = focusAfter.current
    if (!f || rows.findIndex((x) => x.id === f.id) !== f.index) return
    focusAfter.current = null
    const el = refs.current.get(f.key)
    if (el && document.activeElement !== el) el.focus({ preventScroll: true })
    // Scrolled to where the row is going, so before it slides: a row part way
    // there would leave the page short, and the button under the page's foot.
    for (const a of slides.current) a.cancel()
    el?.closest('li')?.scrollIntoView({ block: 'nearest' })
    slides.current = slide(f.was, f.passed, rowOf)
  })
  const move = (r, dir) => {
    const res = moveIn(rows.map((x) => x.id), r.id, dir)
    if (!res) return
    const was = new Map(rows.map((x) => [x.id, drawn(rowOf(x.id))]))
    focusAfter.current = { key: `${r.id}|${dir}`, id: r.id, index: res.index, passed: rows[res.index].id, was }
    onMove(r.id, dir, res.list)
    setSaid(words(r.title, dir, res.index, res.total))
  }
  const button = (r, dir, atEnd) => (
    <IconButton
      ref={(el) => (el ? refs.current.set(`${r.id}|${dir}`, el) : refs.current.delete(`${r.id}|${dir}`))}
      className={s.move}
      label={`Move ${r.title} ${dir < 0 ? 'up' : 'down'}`}
      icon={<Icons.chevronDown size={20} className={dir < 0 ? s.up : undefined} />}
      aria-disabled={atEnd || undefined}
      onClick={() => move(r, dir)}
    />
  )
  return (
    <div className={card ? `${s.order} ${s.card}` : s.order}>
      <List label={label} labelledBy={labelledBy}>
        {rows.map((r, i) => (
          <ListRow
            key={r.id}
            title={r.title}
            subtitle={r.subtitle}
            size="lg"
            trailing={
              <span className={s.moves}>
                {button(r, -1, i === 0)}
                {button(r, 1, i === rows.length - 1)}
              </span>
            }
          />
        ))}
      </List>
      <p className="sr" role="status" aria-live="polite">
        {said}
      </p>
    </div>
  )
}

/** Change the order, then Done: one button, so focus stays on it. */
export function OrderButton({ ordering, onChange }) {
  return (
    <Button variant={ordering ? 'primary' : 'outline'} size="sm" onClick={() => onChange(!ordering)}>
      {ordering ? 'Done' : 'Change the order'}
    </Button>
  )
}
