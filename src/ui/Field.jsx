// Field: a label above a 52px input (spec 5, Fields; 10.1; D4b, D8, DD4).
//
//   <Field label="Name" value={name} onChange={(e) => setName(e.target.value)} />
//   <Field label="Weight" type="number" unit="kg" value="71.4" onChange={...} />
//   <Field label="Unit" note="fixed once you log" readOnly value="km" />
//   <Field label="Goal" error="Use a number, like 20." ... />
//   <Field label="Address" status="yes" hint="run-club is available." ... />
//
// The outline is --line-field (3:1, spec 10.1); focused, or `active`, it is a
// 2px ink inset ring. Hints and errors are tied to the input with
// aria-describedby; an error also sets aria-invalid and is ink text with an
// icon, never red.
//
// Props
//   label      the visible label (13px, 700, --dim); note: lighter words
//              after a middle dot ("How precise · fixed once you log")
//   hideLabel  keep the label for screen readers only
//   hint, error
//   unit       a suffix inside the field ("kg"), read as part of the description
//   type       'text' (default) | 'number' (a text input with
//              inputMode="decimal", so a decimal comma or point and the
//              mobile number pad work; read the string with
//              utils/scale.js#typedNumber) | any other
//              native type ('email', 'url', 'time'...)
//   status     a value being checked as it is typed: 'checking' (an arc),
//              'yes' (a filled check) or 'no' (a ringed cross) at the field's
//              end, null for nothing yet. The words go in hint for a yes and
//              in error for a no, and are said aloud as they come. Leave it
//              out for a field that isn't checked.
//   leading    a node before the input (an icon)
//   active     draw the focused ring without focus (a preview, or a field
//              the flow is waiting on)
//   Everything else (value, onChange, placeholder, readOnly, disabled,
//   inputMode, autoComplete...) goes to the <input>. The ref is the input.
//
// FieldLabel({ id, htmlFor, note, children, as }): the same label style for
// a control that is not a text field (a Segmented, Swatches): give the
// control labelledBy={id}.
import { forwardRef, useId, useRef } from 'react'
import { Icons } from './icons.jsx'
import s from './Field.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

/** The error icon (kept as a named export; it is Icons.alert). */
export function AlertIcon({ size = 16 }) {
  return <Icons.alert size={size} />
}

export function FieldLabel({ id, htmlFor, note, as, className, children }) {
  const Tag = as || (htmlFor ? 'label' : 'span')
  return (
    <Tag id={id} htmlFor={htmlFor} className={cx(s.label, className)}>
      {children}
      {note && <span className={s.note}> · {note}</span>}
    </Tag>
  )
}

// The parts Field and TextArea share: ids, the describedby list, the
// label and the messages under the box.
export function useFieldIds({ id, hint, error, unit }) {
  const auto = useId()
  const inputId = id || auto
  const hintId = hint ? `${inputId}-hint` : undefined
  const errorId = error ? `${inputId}-error` : undefined
  const unitId = unit ? `${inputId}-unit` : undefined
  return { inputId, hintId, errorId, unitId }
}

/** `marked`: the field shows a yes or no of its own, so a yes is ink and a no needs no icon here. */
export function FieldMessages({ hint, hintId, error, errorId, marked = false }) {
  return (
    <>
      {hint && (
        <p id={hintId} className={cx(s.hint, marked && s.strong)}>
          {hint}
        </p>
      )}
      {error && (
        <p id={errorId} className={s.error}>
          {!marked && <AlertIcon />}
          <span>{error}</span>
        </p>
      )}
    </>
  )
}

/** The mark at the end of a field whose value is checked as it is typed. */
function StatusMark({ status }) {
  if (status === 'checking') {
    return (
      <span className={s.checking} aria-hidden="true">
        <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.6" strokeLinecap="round">
          <path d="M12 3.5a8.5 8.5 0 1 0 8.5 8.5" />
        </svg>
      </span>
    )
  }
  const Glyph = status === 'yes' ? Icons.check : Icons.close
  return (
    <span key={status} className={cx(s.mark, status === 'yes' ? s.yes : s.no)} aria-hidden="true">
      <Glyph size={16} />
    </span>
  )
}

const Field = forwardRef(function Field(
  {
    label,
    note,
    hideLabel = false,
    hint,
    error,
    unit,
    type = 'text',
    status,
    leading,
    trailing,
    active = false,
    id,
    className,
    disabled,
    readOnly,
    'aria-describedby': describedBy,
    ...input
  },
  ref,
) {
  const { inputId, hintId, errorId, unitId } = useFieldIds({ id, hint, error, unit })
  const inner = useRef(null)
  const setRef = (el) => {
    inner.current = el
    if (typeof ref === 'function') ref(el)
    else if (ref) ref.current = el
  }
  const numeric = type === 'number'
  const describe = [describedBy, unitId, errorId, hintId].filter(Boolean).join(' ') || undefined

  return (
    <div className={cx(s.field, className)}>
      {label && (
        <FieldLabel htmlFor={inputId} note={note} className={hideLabel ? 'sr' : undefined}>
          {label}
        </FieldLabel>
      )}
      <div
        className={cx(s.box, active && s.active, error && s.invalid, disabled && s.disabled, readOnly && s.readOnly)}
        onMouseDown={(e) => {
          // A press on the unit or the padding focuses the input; a control
          // in the trailing slot keeps its own press.
          if (e.target === inner.current || disabled) return
          if (e.target.closest?.('button, a, input, select, textarea')) return
          e.preventDefault()
          inner.current?.focus()
        }}
      >
        {leading && (
          <span className={s.leading} aria-hidden="true">
            {leading}
          </span>
        )}
        <input
          ref={setRef}
          id={inputId}
          type={numeric ? 'text' : type}
          inputMode={numeric ? 'decimal' : undefined}
          autoComplete={numeric ? 'off' : undefined}
          className={s.input}
          disabled={disabled}
          readOnly={readOnly}
          aria-invalid={error ? true : undefined}
          aria-describedby={describe}
          {...input}
        />
        {unit && (
          <span id={unitId} className={s.unit}>
            {unit}
          </span>
        )}
        {status && <StatusMark status={status} />}
        {trailing}
      </div>
      <FieldMessages hint={hint} hintId={hintId} error={error} errorId={errorId} marked={status === 'yes' || status === 'no'} />
      {status !== undefined && (
        <span className="sr" role="status">
          {status === 'yes' ? hint : status === 'no' ? error : ''}
        </span>
      )}
    </div>
  )
})

export default Field
