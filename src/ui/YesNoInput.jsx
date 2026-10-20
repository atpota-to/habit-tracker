import { forwardRef } from 'react'
import { Icons } from './icons.jsx'
import s from './YesNoInput.module.css'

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
 *   layout         "phone" or "desktop"
 *
 * The ref reaches the answer already logged, else Yes (the button to focus
 * when the card appears).
 */
const YesNoInput = forwardRef(function YesNoInput({
  value = null,
  onYes,
  onNo,
  yesLabel = 'Yes',
  noLabel = 'No, not today',
  labelledBy,
  label,
  surface = 'card',
  layout = 'phone',
  className,
}, ref) {
  return (
    <div
      role="group"
      aria-labelledby={labelledBy}
      aria-label={labelledBy ? undefined : label}
      className={[s.group, className].filter(Boolean).join(' ')}
      data-surface-tone={surface}
      data-size={layout}
    >
      <button ref={value === 'no' ? undefined : ref} type="button" className={s.option} data-kind="yes" aria-pressed={value === 'yes'} onClick={onYes}>
        <Icons.check size={30} strokeWidth={2.8} />
        <span className={s.word}>{yesLabel}</span>
      </button>
      <button ref={value === 'no' ? ref : undefined} type="button" className={s.option} data-kind="no" aria-pressed={value === 'no'} onClick={onNo}>
        <Icons.dash size={30} />
        <span className={s.word}>{noLabel}</span>
      </button>
    </div>
  )
})

export default YesNoInput
