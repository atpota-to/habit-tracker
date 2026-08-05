import { useEffect, useRef, useState } from 'react'
import { haptic } from '../../utils/haptics.js'
import { cx, hhmm } from '../../utils/grain.js'
import { isTouchDevice } from '../../utils/device.js'
import { HAPTIC } from './constants.js'

/**
 * MarginJot — the list/note mechanic. A permanent 44px left gutter holds the
 * timestamp so you only ever write words: type, press Enter, the line commits
 * and the field clears. It IS the typed path, so there is no separate fallback.
 *
 * `gutter` is `'time'` (a live HH:MM, refreshed every 20s) or any node.
 * `autoFocus` is desktop-only: grabbing focus on mount pops the on-screen
 * keyboard for a field nobody tapped (see `utils/mobileAutofocus.js`).
 *
 *   <MarginJot placeholder="jot…" onCommit={(text) => addListEntry(text)} />
 *   <JotLine time="14:02">Repotted the fig</JotLine>
 */
export default function MarginJot({
  placeholder = 'jot…',
  gutter = 'time',
  onCommit,
  maxLength,
  autoFocus = false,
  disabled = false,
  ariaLabel,
  className,
  ...rest
}) {
  const [text, setText] = useState('')
  const [now, setNow] = useState(() => hhmm())
  const inputRef = useRef(null)

  useEffect(() => {
    if (gutter !== 'time') return undefined
    const id = setInterval(() => setNow(hhmm()), 20000)
    return () => clearInterval(id)
  }, [gutter])

  const commit = () => {
    const value = text.trim()
    if (!value) return
    setText('')
    haptic(HAPTIC.jot)
    if (onCommit) onCommit(value)
  }

  return (
    <div className={cx('g-jot', className)} {...rest}>
      <div className="g-jot-gut">
        <span>{gutter === 'time' ? now : gutter}</span>
      </div>
      <input
        ref={inputRef}
        className="g-jot-in"
        type="text"
        value={text}
        placeholder={placeholder}
        maxLength={maxLength}
        disabled={disabled}
        autoComplete="off"
        autoFocus={autoFocus && !isTouchDevice()}
        enterKeyHint="done"
        aria-label={ariaLabel || placeholder}
        onChange={(e) => setText(e.target.value)}
        onKeyDown={(e) => {
          if (e.key !== 'Enter') return
          e.preventDefault()
          commit()
        }}
      />
    </div>
  )
}

/**
 * JotLine — a committed line in the same shape as the jot that wrote it, so a
 * timeline of notes reads as one continuous margin.
 */
export function JotLine({ time, children, className, ...rest }) {
  return (
    <div className={cx('g-jot', 'g-jot--done', className)} {...rest}>
      <div className="g-jot-gut">
        <span>{time}</span>
      </div>
      <div className="g-jot-text">{children}</div>
    </div>
  )
}
