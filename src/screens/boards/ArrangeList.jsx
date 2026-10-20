// Arrange a board (plan P6.8; D5 and DD3 draw the word): the board's charts
// as an ordered list, each with Move up, Move down and Edit, so the order can
// be changed with a keyboard or a screen reader as easily as by hand. A move
// keeps focus on the button pressed and says where the chart went.
import { useEffect, useRef, useState } from 'react'
import { Button, IconButton, Icons, RowIcon } from '../../ui'
import { moveChart, widgetTile } from '../../utils/dashboard.js'
import { useMinute } from '../../hooks/useMinute.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import s from './Boards.module.css'

/**
 * @param {{ charts: Array, trackers: Array, entriesByTracker: object, name: string,
 *   onOrder: (uris: string[]) => void, onEdit: (widget) => void }} props
 */
export default function ArrangeList({ charts = [], trackers = [], entriesByTracker = {}, name, onOrder, onEdit }) {
  const listRef = useRef(null)
  const now = useMinute()
  const [said, setSaid] = useState('')
  const [keep, setKeep] = useState(null) // { uri, dir } to refocus after a move
  const order = charts.map((w) => w.uri)

  useEffect(() => {
    if (!keep) return
    const row = [...(listRef.current?.querySelectorAll('li[data-uri]') || [])].find((li) => li.getAttribute('data-uri') === keep.uri)
    const button = row?.querySelector(`button[data-move="${keep.dir}"]`)
    // At an end the pressed button says it can go no further, so focus stays on it.
    button?.focus({ preventScroll: false })
    setKeep(null)
  }, [keep, charts])

  const move = (uri, dir, heading) => {
    const next = moveChart(order, uri, dir)
    if (next.join('|') === order.join('|')) return
    onOrder(next)
    setSaid(`${heading} moved to ${next.indexOf(uri) + 1} of ${next.length}.`)
    setKeep({ uri, dir: dir < 0 ? 'up' : 'down' })
  }

  return (
    <>
      <ol className={s.arrange} ref={listRef} aria-label={`Charts on ${name}, in order`}>
        {charts.map((w, i) => {
          const t = trackers.find((x) => x.uri === w.value?.tracker) || null
          const m = widgetTile(w, t, (t && entriesByTracker[t.uri]) || [], now)
          const first = i === 0
          const last = i === charts.length - 1
          return (
            <li key={w.uri} className={s.arrangeRow} data-uri={w.uri}>
              <RowIcon color={t ? colorIdOf(t) : 'grey'} icon={t ? <TrackerGlyph tracker={t} size={20} /> : <Icons.alert size={20} />} />
              <span className={s.arrangeWords}>
                <span className={s.arrangeName}>{m.heading}</span>
                <span className={s.arrangeMeta}>{[m.kindWord, t ? '' : 'Tracker deleted'].filter(Boolean).join(' · ')}</span>
              </span>
              <span className={s.arrangeTools}>
                <IconButton
                  variant="bare"
                  label={`Move ${m.heading} up`}
                  icon={<Icons.chevronDown size={18} className={s.up} />}
                  aria-disabled={first || undefined}
                  data-move="up"
                  onClick={() => !first && move(w.uri, -1, m.heading)}
                />
                <IconButton
                  variant="bare"
                  label={`Move ${m.heading} down`}
                  icon={<Icons.chevronDown size={18} />}
                  aria-disabled={last || undefined}
                  data-move="down"
                  onClick={() => !last && move(w.uri, 1, m.heading)}
                />
                <Button variant="secondary" size="sm" aria-label={`Edit ${m.heading}`} onClick={() => onEdit(w)}>
                  Edit
                </Button>
              </span>
            </li>
          )
        })}
      </ol>
      <p className="sr" role="status">
        {said}
      </p>
    </>
  )
}
