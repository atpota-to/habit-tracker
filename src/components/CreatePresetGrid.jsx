import { Fragment, useRef } from 'react'
import Lane from './mt/timeline/Lane.jsx'
import { cx } from './mt/cx.js'
import { haptic } from '../utils/haptics.js'
import { HAPTIC } from './mt/constants.js'
import { OPTION_GROUPS, optionMarks } from '../utils/createView.js'

/**
 * Step 1 of the wizard — WHAT DOES IT RECORD? (New-1-Kind.dc.html)
 *
 * A run of 52px option rows grouped by substrate under a narrow-caps head,
 * each row carrying a 96×32 mini lane that draws the mark that option makes:
 * bars for a measure, ticks for a count, a clip for a clock, flags for notes,
 * stacks for rows, a region with diamonds for a project. The lane is the real
 * `mt/timeline` Lane and Mark, handed a fixed synthetic mark array, so the
 * preview and the home screen are drawn by one renderer — and it is grey,
 * because the tape label is chosen in step 2.
 *
 * Every option resolves to a real `(substrate, inputMethod)` preset object
 * from `constants/kinds.js`, so `onPick(preset)` is unchanged for every caller
 * (the league wizard picks the same way, in its own words).
 *
 * A11y: `role="radiogroup"` over `role="radio"` rows, roving tabindex, arrow
 * keys and Home/End move and select, Enter/Space select.
 *
 * @param {Function} onPick        (preset) => void
 * @param {string|null} selectedId the chosen preset's id
 * @param {string} [lede]          the dim sentence over the groups
 * @param {string[]} [substrates]  when given, only options on these substrates
 *                                 are offered (the league wizard narrows to
 *                                 the challenge-eligible ones)
 * @param {string} [moreLabel]     accepted for the league wizard's call
 *                                 signature; there is no "more" group any
 *                                 more — every option is in a named group
 */
const DEFAULT_LEDE =
  'Pick the shape of the mark. Names, units and colours come next, and everything can change later.'

export default function CreatePresetGrid({ onPick, selectedId = null, lede = DEFAULT_LEDE, substrates = null, moreLabel }) {
  const ref = useRef(null)
  const groups = substrates
    ? OPTION_GROUPS.map((g) => ({ ...g, options: g.options.filter((o) => substrates.includes(o.preset.substrate)) })).filter(
        (g) => g.options.length
      )
    : OPTION_GROUPS
  const flat = groups.flatMap((g) => g.options)

  const pick = (o) => {
    haptic(HAPTIC.pick)
    onPick(o.preset)
  }

  const onKeyDown = (ev) => {
    if (!['ArrowDown', 'ArrowRight', 'ArrowUp', 'ArrowLeft', 'Home', 'End'].includes(ev.key)) return
    // Nothing chosen yet: the first arrow lands on the first option rather
    // than stepping past it.
    const at = flat.findIndex((o) => o.preset.id === selectedId)
    let next
    if (at < 0) next = ev.key === 'End' ? flat[flat.length - 1] : flat[0]
    else if (ev.key === 'ArrowDown' || ev.key === 'ArrowRight') next = flat[(at + 1) % flat.length]
    else if (ev.key === 'ArrowUp' || ev.key === 'ArrowLeft') next = flat[(at - 1 + flat.length) % flat.length]
    else if (ev.key === 'Home') next = flat[0]
    else next = flat[flat.length - 1]
    if (!next) return
    ev.preventDefault()
    pick(next)
    const el = ref.current?.querySelector(`[data-opt-id="${next.preset.id}"]`)
    if (el) el.focus()
  }

  return (
    <>
      {lede ? <p className="mt-copy mt-dim mt-new-lede">{lede}</p> : null}
      <div ref={ref} role="radiogroup" aria-label="What it records" onKeyDown={onKeyDown}>
        {groups.map((g) => (
          <Fragment key={g.name}>
            <div className="mt-new-optgroup">{g.name}</div>
            {g.options.map((o) => {
              const on = o.preset.id === selectedId
              return (
                // The row is the control, but a lane's marks are real buttons,
                // so the option's own button spans the whole row UNDER the
                // lane rather than wrapping it: no button inside a button, and
                // the lane is inert, out of the tab order and off the a11y
                // tree, because it is a picture of the mark.
                <div key={o.id} className={cx('mt-opt', on && 'mt-opt--on')}>
                  <button
                    type="button"
                    role="radio"
                    aria-checked={on}
                    data-opt-id={o.preset.id}
                    tabIndex={on || (!selectedId && o === flat[0]) ? 0 : -1}
                    className="mt-opt-hit"
                    onClick={() => pick(o)}
                  >
                    <span className="mt-new-opt-n">{o.name}</span>
                    <span className="mt-new-opt-s">{o.sub}</span>
                  </button>
                  <span className="mt-opt-lane" aria-hidden="true">
                    <Lane marks={optionMarks(o.mark)} cols={1} decorative />
                  </span>
                </div>
              )
            })}
          </Fragment>
        ))}
      </div>
    </>
  )
}
