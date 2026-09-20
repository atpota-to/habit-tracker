import { forwardRef, useEffect, useImperativeHandle, useRef, useState } from 'react'
import { hhmm } from '../../utils/grain.js'
import { haptic } from '../../utils/haptics.js'
import { HAPTIC } from './constants.js'
import { cx } from './cx.js'

/**
 * Jot — a timestamp gutter and a line of words.
 *
 *   <Jot placeholder="Mulched the beds" onCommit={addListEntry} />
 *
 * A 44px gutter holds the stamp so you only type the words; Enter commits and
 * clears the line, ready for the next one. That is the whole mechanic — it IS
 * the typed path, so there is nothing to fall back to and no send button to
 * reach for (docs/multitrack.md §B.4).
 *
 * The stamp ticks itself every 20s while the row is idle, so a note written
 * five minutes after the row appeared carries the right minute. A caller that
 * knows better (a past entry, a reply to something) passes `stamp`.
 *
 * @param {string} [placeholder='jot…']
 * @param {Function} onCommit        (text) => void — trimmed, never empty
 * @param {string|import('react').ReactNode} [stamp]  overrides the live clock
 * @param {number} [maxLength]
 * @param {boolean} [disabled]
 * A composer that also wants a visible word ("Post", "Reply") passes it as
 * `action`: it renders beside the line and can commit through the forwarded
 * ref (`ref.current.commit()` / `.value`), so nothing has to query the DOM.
 *
 * @param {string} [ariaLabel='Write a line']
 * @param {import('react').ReactNode} [action]  a word rendered after the input
 */
const Jot = forwardRef(function Jot({
  placeholder = 'jot…',
  onCommit,
  stamp,
  maxLength,
  disabled = false,
  autoFocus = false,
  ariaLabel = 'Write a line',
  action,
  className,
  ...rest
}, fwd) {
  const [now, setNow] = useState(() => hhmm())
  const ref = useRef(null)

  useEffect(() => {
    if (stamp != null) return undefined
    const id = setInterval(() => setNow(hhmm()), 20000)
    return () => clearInterval(id)
  }, [stamp])

  const commit = () => {
    const el = ref.current
    if (!el) return
    const text = el.value.trim()
    if (!text) return
    haptic(HAPTIC.jot)
    if (onCommit) onCommit(text)
    el.value = ''
  }

  useImperativeHandle(fwd, () => ({
    commit,
    focus: () => ref.current?.focus(),
    get value() {
      return ref.current?.value || ''
    },
    set value(v) {
      if (ref.current) ref.current.value = v
    },
    get input() {
      return ref.current
    },
  }))

  return (
    <div className={cx('mt-jot', className)} {...rest}>
      <span className="mt-jot-gut">{stamp ?? now}</span>
      <input
        ref={ref}
        className="mt-jot-in"
        type="text"
        enterKeyHint="done"
        autoComplete="off"
        autoFocus={autoFocus}
        maxLength={maxLength}
        disabled={disabled}
        placeholder={placeholder}
        aria-label={ariaLabel}
        onKeyDown={(ev) => {
          if (ev.key === 'Enter') {
            ev.preventDefault()
            commit()
          }
        }}
      />
      {action}
    </div>
  )
})

export default Jot
