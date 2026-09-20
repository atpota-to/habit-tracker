import { forwardRef, useId } from 'react'
import { cx } from './cx.js'

/**
 * Field — a labelled row holding one control.
 *
 *   <Field k="Name"><TextInput value={name} onChange={setName} bold /></Field>
 *   <Field k="Step" k2="figures snap to this"><NumberInput … /></Field>
 *   <Field k="Visibility" as="div" top
 *          note="Every record is public on the network either way. Unlisted only
 *                keeps this track off the feed and your profile.">
 *     <Words … />
 *   </Field>
 *
 * The default element is a real <label>, so the key is the control's label and
 * tapping it focuses the input — that is why the artboards wrap their input
 * rows in one (New-2-Tune.dc.html). A field whose control is a group rather
 * than a single input (a `Words` row, a `Swatches` strip) passes `as="div"`
 * and labels the group itself.
 *
 * @param {import('react').ReactNode} k        the key
 * @param {import('react').ReactNode} [k2]     a dim word after the control
 * @param {import('react').ReactNode} [note]   the explanation under the row
 * @param {boolean} [top]                      align the key to the top (tall controls)
 * @param {'label'|'div'} [as='label']
 */
export function Field({ k, k2, note, top = false, as: Tag = 'label', className, children, ...rest }) {
  return (
    <>
      <Tag className={cx('mt-field', top && 'mt-field--top', className)} {...rest}>
        <span className="mt-field-k">{k}</span>
        {children}
        {k2 ? <span className="mt-row-t">{k2}</span> : null}
      </Tag>
      {note ? <div className="mt-note">{note}</div> : null}
    </>
  )
}

/**
 * TextInput — 16px, no box, an ink line under it while focused or filled.
 *
 * `onChange` receives the VALUE, not the event (the app-wide form contract).
 * Never smaller than 16px: iOS zooms the page on focus below that.
 *
 * @param {string} value
 * @param {Function} onChange   (value) => void
 * @param {string} [label]      becomes aria-label when no <label> wraps it
 */
export const TextInput = forwardRef(function TextInput(
  { value = '', onChange, label, placeholder, type = 'text', inputMode, maxLength, disabled, id, className, ...rest },
  ref
) {
  const auto = useId()
  return (
    <input
      ref={ref}
      id={id || auto}
      type={type}
      inputMode={inputMode}
      className={cx('mt-input', String(value ?? '') !== '' && 'mt-input--ink', className)}
      value={value ?? ''}
      placeholder={placeholder}
      maxLength={maxLength}
      disabled={disabled}
      aria-label={label}
      onChange={(e) => onChange && onChange(e.target.value)}
      {...rest}
    />
  )
})

/**
 * NumberInput — the same line, wired for figures: `inputMode="decimal"` so a
 * phone shows the number pad, and the value still travels as a string so a
 * half-typed "0." is not swallowed. Parse at the edge with utils/scale.js.
 */
export const NumberInput = forwardRef(function NumberInput({ inputMode = 'decimal', className, ...rest }, ref) {
  return <TextInput ref={ref} inputMode={inputMode} className={cx('mt-num', className)} {...rest} />
})

/**
 * TextArea — a 1px ink box, because a block of words needs an edge where a
 * line of them does not. The composer, the spec paste, a Bluesky post.
 */
export const TextArea = forwardRef(function TextArea(
  { value = '', onChange, label, placeholder, rows = 6, maxLength, disabled, id, className, ...rest },
  ref
) {
  const auto = useId()
  return (
    <textarea
      ref={ref}
      id={id || auto}
      className={cx('mt-textarea', className)}
      value={value ?? ''}
      rows={rows}
      placeholder={placeholder}
      maxLength={maxLength}
      disabled={disabled}
      aria-label={label}
      onChange={(e) => onChange && onChange(e.target.value)}
      {...rest}
    />
  )
})

export default Field
