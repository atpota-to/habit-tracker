// SearchField: a search box with its icon and an optional key hint
// (spec 5, 8; D7, DD3, DD5).
//
//   <SearchField label="Search tracker ideas" placeholder="Or search ideas: water, sleep, guitar" />
//   <SearchField size="sm" label="Search trackers" placeholder="Search trackers" kbd="/" />
//
// The key hint hides while the field has focus or a value, and on touch.
// Esc clears it (type="search"); with onClear and a value, a 44px Clear
// button shows at the end. The / shortcut itself belongs to the screen's
// keyboard layer (app/keyboard.js); this only shows the hint.
//
// Props
//   label        the accessible name (aria-label; the placeholder is not a name)
//   size         'md' 52px (default, D7) | 'sm' 44px (desktop headers, DD3, DD5)
//   kbd          the key hint ("/")
//   onClear      () => void; shows the Clear button while value is non-empty
//   Everything else (value, onChange, placeholder, onKeyDown...) goes to the
//   <input>. The ref is the input.
import { forwardRef, useRef } from 'react'
import Kbd from './Kbd.jsx'
import s from './SearchField.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

function SearchIcon({ size }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" aria-hidden="true" focusable="false">
      <circle cx="11" cy="11" r="6.5" />
      <path d="M16 16l4 4" />
    </svg>
  )
}

const SearchField = forwardRef(function SearchField(
  { label = 'Search', size = 'md', kbd, onClear, value, className, placeholder, ...input },
  ref,
) {
  const inner = useRef(null)
  const setRef = (el) => {
    inner.current = el
    if (typeof ref === 'function') ref(el)
    else if (ref) ref.current = el
  }
  const hasValue = typeof value === 'string' ? value.length > 0 : false
  return (
    <div
      className={cx(s.box, size === 'sm' ? s.sm : s.md, className)}
      onMouseDown={(e) => {
        if (e.target === inner.current || e.target.closest?.('button')) return
        e.preventDefault()
        inner.current?.focus()
      }}
    >
      <span className={s.icon}>
        <SearchIcon size={size === 'sm' ? 18 : 20} />
      </span>
      <input
        ref={setRef}
        type="search"
        className={s.input}
        aria-label={label}
        placeholder={placeholder ?? ' '}
        value={value}
        autoComplete="off"
        spellCheck={false}
        enterKeyHint="search"
        {...input}
      />
      {kbd && !hasValue && <Kbd className={s.kbd}>{kbd}</Kbd>}
      {onClear && hasValue && (
        <button
          type="button"
          className={s.clear}
          aria-label="Clear search"
          onClick={() => {
            onClear()
            inner.current?.focus()
          }}
        >
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.6" strokeLinecap="round" aria-hidden="true" focusable="false">
            <path d="M6 6l12 12M18 6L6 18" />
          </svg>
        </button>
      )}
    </div>
  )
})

export default SearchField
