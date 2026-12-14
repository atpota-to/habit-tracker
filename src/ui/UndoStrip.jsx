import Kbd from './Kbd.jsx'
import { Icons } from './icons.jsx'
import s from './UndoStrip.module.css'

/**
 * UndoStrip: the last answer, still changeable, until the next answer
 * (spec 5, D2b, DD2). "Mood: Good · Undo · Add a note" on the check-in
 * surface.
 *
 * The words are a role="status" live region, so a reader hears "Mood: Good"
 * when it changes; the buttons sit beside it, outside the region, so they
 * are not read out on every answer.
 *
 * Props
 *   text            "Mood: Good", "Stretch: done"
 *   onUndo / undoLabel ("Undo"); onNote / noteLabel ("Add a note"), optional
 *   layout          "phone" (a full-width strip) or "desktop" (a centred pill)
 *   keys            show key hints on desktop (`undoKey`, e.g. "U")
 */
export default function UndoStrip({
  text,
  onUndo,
  undoLabel = 'Undo',
  onNote,
  noteLabel = 'Add a note',
  layout = 'phone',
  keys = false,
  undoKey,
  className,
}) {
  return (
    <div className={[s.strip, className].filter(Boolean).join(' ')} data-layout={layout} data-surface="dark">
      <span className={s.status} role="status">
        {text && (
          // Keyed by the words, so each new answer settles in (UndoStrip.module.css).
          <span key={text} className={s.say}>
            <Icons.check size={16} />
            <span className={s.text}>{text}</span>
          </span>
        )}
      </span>
      {text && onUndo && (
        <button type="button" className={s.btn} onClick={onUndo}>
          {undoLabel}
          {keys && undoKey && layout === 'desktop' && <Kbd>{undoKey}</Kbd>}
        </button>
      )}
      {text && onNote && (
        <button type="button" className={s.btn} onClick={onNote}>
          {noteLabel}
        </button>
      )}
    </div>
  )
}
