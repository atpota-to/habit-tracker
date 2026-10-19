// ChipToggle: multi-select idea chips with aria-pressed (spec 5; D0a).
//
//   <ChipToggleGroup labelledBy={headingId} value={picked} onChange={setPicked}
//     options={[{ value: 'running', label: 'Running' },
//               { value: 'bsky', label: 'Bluesky posts', note: 'counts itself' }]} />
//
//   or one at a time:
//   <ChipToggle pressed={on} onChange={setOn}>Running</ChipToggle>
//
// Pressed: a 2px ink inset ring, 800, and a check before the words (so it is
// never colour alone). Each is a button in a group; Tab moves between them.
//
// ChipToggle props: pressed, onChange(nextPressed), note (smaller words after
// the label, e.g. "counts itself"), disabled; others go to the <button>.
// ChipToggleGroup props: options [{ value, label, note? }], value (array of
// values), onChange(array), label (aria-label) or labelledBy.
import { forwardRef } from 'react'
import s from './ChipToggle.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

const ChipToggle = forwardRef(function ChipToggle(
  { pressed = false, onChange, onClick, note, className, children, type = 'button', ...rest },
  ref,
) {
  return (
    <button
      ref={ref}
      type={type}
      aria-pressed={!!pressed}
      className={cx(s.chip, className)}
      onClick={(e) => {
        onClick?.(e)
        if (!e.defaultPrevented) onChange?.(!pressed)
      }}
      {...rest}
    >
      <svg className={s.check} width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="3" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" focusable="false">
        <path d="M5.5 12.5l4.2 4.2L18.5 8" />
      </svg>
      <span>{children}</span>
      {note && <span className={s.note}>{note}</span>}
    </button>
  )
})

export default ChipToggle

export function ChipToggleGroup({ options = [], value = [], onChange, label, labelledBy, className }) {
  const set = new Set(value)
  return (
    <div role="group" aria-label={labelledBy ? undefined : label} aria-labelledby={labelledBy} className={cx(s.group, className)}>
      {options.map((o) => (
        <ChipToggle
          key={o.value}
          pressed={set.has(o.value)}
          note={o.note}
          disabled={o.disabled}
          onChange={(on) => {
            const next = options.map((x) => x.value).filter((v) => (v === o.value ? on : set.has(v)))
            onChange?.(next)
          }}
        >
          {o.label}
        </ChipToggle>
      ))}
    </div>
  )
}
