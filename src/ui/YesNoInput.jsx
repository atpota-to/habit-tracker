import s from './YesNoInput.module.css'

function Check() {
  return (
    <svg width="30" height="30" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" focusable="false">
      <path d="M5.5 12.5l4.2 4.2L18.5 8" />
    </svg>
  )
}

function Dash() {
  return (
    <svg width="30" height="30" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.8" strokeLinecap="round" aria-hidden="true" focusable="false">
      <path d="M6 12h12" />
    </svg>
  )
}

/**
 * YesNoInput: a yes/no card's input (spec 10.3; not drawn, built from the
 * CheckinCard anatomy): two large buttons, Yes and the real no ("No, not
 * today"). A tap logs the answer and the screen moves on.
 *
 * Props
 *   value          "yes" | "no" | null: the answer already logged, shown
 *                  as pressed (aria-pressed) when you come back to the card
 *   onYes, onNo    log the answer
 *   yesLabel, noLabel   ("Yes", "No, not today")
 *   labelledBy     the card's question id, naming the group
 *   surface        "card" (default) or "page"
 *   size           "phone" or "desktop"
 */
export default function YesNoInput({
  value = null,
  onYes,
  onNo,
  yesLabel = 'Yes',
  noLabel = 'No, not today',
  labelledBy,
  label,
  surface = 'card',
  size = 'phone',
  className,
}) {
  return (
    <div
      role="group"
      aria-labelledby={labelledBy}
      aria-label={labelledBy ? undefined : label}
      className={[s.group, className].filter(Boolean).join(' ')}
      data-surface-tone={surface}
      data-size={size}
    >
      <button type="button" className={s.option} data-kind="yes" aria-pressed={value === 'yes'} onClick={onYes}>
        <Check />
        <span className={s.word}>{yesLabel}</span>
      </button>
      <button type="button" className={s.option} data-kind="no" aria-pressed={value === 'no'} onClick={onNo}>
        <Dash />
        <span className={s.word}>{noLabel}</span>
      </button>
    </div>
  )
}
