import { haptic } from '../../utils/haptics.js'
import { HAPTIC } from './constants.js'
import { LABEL_IDS, labelName, labelOf } from '../../utils/labels.js'
import { cx } from './cx.js'

/**
 * Swatches — the tape-label choice: six squares and the word "none".
 *
 *   <Swatches value={tracker.color} onChange={setColor} allowNone />
 *
 * A track wears one of six labels, or none (grey). The chosen swatch takes a
 * 2px ink outline, because the selection state cannot itself be a colour —
 * the colour is the answer (docs/multitrack.md §A.2). "None" is a word, not a
 * crossed-out square.
 *
 * Each square is a real <button> with an aria-label naming the colour and
 * `aria-pressed` for its state.
 *
 * @param {string} value          the current label id ('grey'/absent = none)
 * @param {Function} onChange     (id) => void — 'grey' when none is chosen
 * @param {boolean} [allowNone=true]
 * @param {string} [ariaLabel='Tape label']
 */
export default function Swatches({ value, onChange, allowNone = true, ariaLabel = 'Tape label', className, ...rest }) {
  // labelOf reads a tracker, a raw `color` field or an id, and answers null
  // for "no label"; 'grey' is how that reaches the palette.
  const cur = labelOf(value) || 'grey'

  const pick = (id) => {
    if (id === cur) return
    haptic(HAPTIC.pick)
    if (onChange) onChange(id)
  }

  return (
    <div className={cx('mt-swatches', className)} role="group" aria-label={ariaLabel} {...rest}>
      {LABEL_IDS.map((id) => (
        <button
          key={id}
          type="button"
          className={cx('mt-swatch', cur === id && 'mt-swatch--on')}
          data-label={id}
          aria-label={labelName(id)}
          aria-pressed={cur === id}
          onClick={() => pick(id)}
        />
      ))}
      {allowNone ? (
        <button
          type="button"
          className={cx('mt-word', cur === 'grey' && 'mt-word--on')}
          aria-label="No tape label"
          aria-pressed={cur === 'grey'}
          onClick={() => pick('grey')}
        >
          none
        </button>
      ) : null}
    </div>
  )
}
