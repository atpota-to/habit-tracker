// Segmented: a track with a raised selected segment. One look, three
// semantics, chosen by `kind` (spec 5, Choosing; D4, D8, D9, D11, D15, DD3, DD5).
//
//   Switching views or routes: a nav of links with aria-current="page".
//     <Segmented kind="nav" label="View" value="board" linkAs={Link}
//       items={[{ value: 'list', label: 'List', href: '/trackers' },
//               { value: 'board', label: 'Board', href: '/trackers/board' }]} />
//
//   Filtering what a page shows: a group of aria-pressed buttons.
//     <Segmented kind="filter" label="Show check-ins from" value={scope}
//       onChange={setScope} items={[...]} />
//
//   A form value: a radiogroup with roving tabindex. Arrow keys move and
//   select, Home and End jump, Tab leaves the group.
//     <Segmented kind="radio" labelledBy={labelId} value={step} onChange={setStep} items={[...]} />
//
// Props
//   kind        'nav' | 'filter' | 'radio'
//   items       [{ value, label, href?, disabled? }] (href for nav; a nav item
//               without href is a button with aria-current)
//   value       the selected item's value
//   onChange    (value) => void (filter, radio, and nav items without href)
//   label       aria-label for the group; or labelledBy, an element id
//   stretch     equal columns filling the width (default true); false sizes
//               each segment to its words (the desktop headers in DD3, DD5)
//   surface     'page' (default: --fill on phone, --fill-2 on desktop) |
//               'sunken' (--fill-3, a track inside a sunken card, D9)
//   linkAs      a link component for nav items (gets `to={href}`)
//
// Also exports useRovingRadio, the keyboard model for any custom radiogroup
// (Pick groups and Swatches use it).
import { useRef } from 'react'
import s from './Segmented.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

const STEP = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }

// Roving tabindex for role="radio" items (spec 8). The checked item, or the
// first enabled one when nothing is checked, is the one Tab stop; arrows move
// focus and select, wrapping round; Home and End go to the ends.
export function useRovingRadio({ count, selectedIndex, onSelect, isDisabled = () => false }) {
  const refs = useRef([])
  let firstEnabled = -1
  for (let i = 0; i < count; i++) {
    if (!isDisabled(i)) {
      firstEnabled = i
      break
    }
  }
  const tabStop = selectedIndex >= 0 && !isDisabled(selectedIndex) ? selectedIndex : firstEnabled

  function move(from, dir) {
    for (let n = 1; n <= count; n++) {
      const i = (((from + dir * n) % count) + count) % count
      if (!isDisabled(i)) return i
    }
    return from
  }

  function onKeyDown(e, i) {
    let next = null
    if (e.key in STEP) next = move(i, STEP[e.key])
    else if (e.key === 'Home') next = move(-1, 1)
    else if (e.key === 'End') next = move(count, -1)
    if (next === null) return
    e.preventDefault()
    refs.current[next]?.focus()
    if (next !== selectedIndex) onSelect(next)
  }

  return function itemProps(i) {
    return {
      ref: (el) => {
        refs.current[i] = el
      },
      tabIndex: i === tabStop ? 0 : -1,
      onKeyDown: (e) => onKeyDown(e, i),
    }
  }
}

export default function Segmented({
  kind = 'radio',
  items = [],
  value,
  onChange,
  label,
  labelledBy,
  stretch = true,
  surface = 'page',
  linkAs: LinkAs,
  className,
  id,
}) {
  const selectedIndex = items.findIndex((it) => it.value === value)
  const itemProps = useRovingRadio({
    count: items.length,
    selectedIndex,
    onSelect: (i) => onChange?.(items[i].value),
    isDisabled: (i) => !!items[i]?.disabled,
  })

  const cls = cx(s.track, !stretch && s.fit, surface === 'sunken' && s.sunken, className)
  const groupLabel = { 'aria-label': labelledBy ? undefined : label, 'aria-labelledby': labelledBy }

  if (kind === 'nav') {
    return (
      <nav {...groupLabel} id={id} className={cls}>
        {items.map((it) => {
          const current = it.value === value
          const props = {
            className: s.seg,
            'aria-current': current ? 'page' : undefined,
          }
          if (it.href !== undefined) {
            return LinkAs ? (
              <LinkAs key={it.value} {...props} to={it.href}>
                <span className={s.text}>{it.label}</span>
              </LinkAs>
            ) : (
              <a key={it.value} {...props} href={it.href}>
                <span className={s.text}>{it.label}</span>
              </a>
            )
          }
          return (
            <button key={it.value} {...props} type="button" disabled={it.disabled} onClick={() => onChange?.(it.value)}>
              <span className={s.text}>{it.label}</span>
            </button>
          )
        })}
      </nav>
    )
  }

  if (kind === 'filter') {
    return (
      <div role="group" {...groupLabel} id={id} className={cls}>
        {items.map((it) => (
          <button
            key={it.value}
            type="button"
            className={s.seg}
            aria-pressed={it.value === value}
            disabled={it.disabled}
            onClick={() => onChange?.(it.value)}
          >
            <span className={s.text}>{it.label}</span>
          </button>
        ))}
      </div>
    )
  }

  return (
    <div role="radiogroup" {...groupLabel} id={id} className={cls}>
      {items.map((it, i) => (
        <button
          key={it.value}
          type="button"
          role="radio"
          className={s.seg}
          aria-checked={it.value === value}
          disabled={it.disabled}
          onClick={() => it.value !== value && onChange?.(it.value)}
          {...itemProps(i)}
        >
          <span className={s.text}>{it.label}</span>
        </button>
      ))}
    </div>
  )
}
