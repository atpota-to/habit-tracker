// Where a free limit is met (D-42): its sentence, and Support the app beside
// it. The words are utils/limits.js's. `action` is what else there is to do
// (a link to the trackers, say).
import { Button } from '../../ui'
import { openSupport } from '../../app/overlays.js'
import s from './LimitNote.module.css'

export default function LimitNote({ children, action = null, size = 'sm', id, className }) {
  return (
    <div className={[s.note, className].filter(Boolean).join(' ')}>
      <p id={id} className={s.words}>
        {children}
      </p>
      <div className={s.actions}>
        <Button variant="secondary" size={size} onClick={() => openSupport()}>
          Support the app
        </Button>
        {action}
      </div>
    </div>
  )
}
