import { cx } from '../utils/grain.js'

// A single-line spec/config label (e.g. "TIME · TIMER · 2 CATEGORIES · …").
//
// GRAIN: the marquee is retired — animated scrolling text is decoration, and
// motion is limited to opacity/translate on real state changes. The line now
// sits in a horizontal scroller, so a string longer than the row stays fully
// reachable by swiping instead of being animated past the reader.
export default function Ticker({ text, className = '' }) {
  return (
    <div className={cx('g-scroll-x', className)} title={typeof text === 'string' ? text : undefined}>
      <span className="g-k g-nowrap">{text}</span>
    </div>
  )
}
