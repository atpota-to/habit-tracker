// ChipToggle: multi-select idea chips with aria-pressed (spec 5; D0a).
//
//   <ChipToggleGroup labelledBy={headingId} value={picked} onChange={setPicked}
//     options={[{ value: 'running', label: 'Running', sub: '500 km a year' },
//               { value: 'bsky', label: 'Bluesky posts', sub: 'counts itself' }]} />
//
//   or one at a time:
//   <ChipToggle pressed={on} onChange={setOn} sub="8 a day">Water</ChipToggle>
//
// Pressed: a 2px ink inset ring, 800, and a check before the words (so it is
// never colour alone). Each is a button in a group; Tab moves between them.
//
// ChipToggle props: pressed, onChange(nextPressed), sub (a second line under
// the label saying what the chip stands for, "8 a day", "counts itself": the
// chip is then two lines high, D-60), note (smaller words after the label on
// its line), disabled; others go to the <button>.
// ChipToggleGroup props: options [{ value, label, sub?, note? }], value (array
// of values), onChange(array), label (aria-label) or labelledBy.
import { forwardRef } from 'react'
import { Icons } from './icons.jsx'
import s from './ChipToggle.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

const ChipToggle = forwardRef(function ChipToggle(
  { pressed = false, onChange, onClick, sub, note, className, children, type = 'button', ...rest },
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
      <Icons.check className={s.check} size={16} />
      {sub ? (
        <span className={s.words}>
          <span>{children}</span>
          <span className={s.sub}>{sub}</span>
        </span>
      ) : (
        <span>{children}</span>
      )}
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
          sub={o.sub}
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
