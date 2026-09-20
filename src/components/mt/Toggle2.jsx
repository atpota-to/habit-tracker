import { Link } from 'react-router-dom'
import { haptic } from '../../utils/haptics.js'
import { HAPTIC } from './constants.js'
import { cx } from './cx.js'

/**
 * Toggle2 — the Timeline | Log word pair.
 *
 *   <Toggle2 value="timeline" options={[
 *     { id: 'timeline', label: 'Timeline', to: '/' },
 *     { id: 'log', label: 'Log', to: '/log' },
 *   ]} />
 *
 * TWO READINGS OF ONE RECORD (rule 2): every collection of marks can be shown
 * across (a timeline) or down (a Log), both first-class, and the top bar
 * toggles between them. Neither hides data the other shows.
 *
 * An option with `to` is a real link, so the reading is a URL you can share
 * and the Back button unwinds it; without one it calls `onChange`.
 *
 * @param {string} value
 * @param {Function} [onChange]   (id) => void
 * @param {Array<{id,label,to?}>} options
 * @param {string} [ariaLabel='Reading']
 */
export default function Toggle2({ value, onChange, options = [], ariaLabel = 'Reading', className, ...rest }) {
  return (
    <div className={cx('mt-flex', 'mt-gap-3', className)} role="group" aria-label={ariaLabel} {...rest}>
      {options.map((o) => {
        const on = o.id === value
        const cls = cx('mt-toggle', on && 'mt-toggle--on')
        const press = () => {
          if (on) return
          haptic(HAPTIC.pick)
          if (onChange) onChange(o.id)
        }
        if (o.to) {
          return (
            <Link key={o.id} to={o.to} className={cls} aria-current={on ? 'page' : undefined} onClick={press}>
              {o.label}
            </Link>
          )
        }
        return (
          <button key={o.id} type="button" className={cls} aria-pressed={on} onClick={press}>
            {o.label}
          </button>
        )
      })}
    </div>
  )
}
