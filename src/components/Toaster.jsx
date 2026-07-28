import { motion, AnimatePresence } from 'motion/react'
import { useToasts, dismissToast } from '../state/toastStore.js'
import { cx } from '../utils/grain.js'
import { EASE_OUT } from './grain/constants.js'

// Toasts: tap the body to dismiss, flick left/right to dismiss, or hit the
// optional action (e.g. Undo). GRAIN motion — they fade and settle a few pixels;
// no scale, no blur, no icon tile.
//
// Tone: an error reads in `--neg` (the only thing red means). A success carries a
// DERIVED value — a goal met, a level reached — which is the one thing the accent
// is for. Everything else is plain paper and a hairline.
const TONE = { error: 'g-toast--err', success: 'g-toast--ac' }

export default function Toaster() {
  const toasts = useToasts()
  return (
    <div className="g-toaster" aria-live="polite" role="status">
      <AnimatePresence>
        {toasts.map((t) => (
          <motion.div
            key={t.id}
            className={cx('g-toast', TONE[t.type])}
            data-tone={t.type || undefined}
            drag="x"
            dragConstraints={{ left: 0, right: 0 }}
            dragElastic={0.7}
            onDragEnd={(_, info) => {
              if (Math.abs(info.offset.x) > 80 || Math.abs(info.velocity.x) > 500) dismissToast(t.id)
            }}
            initial={{ opacity: 0, y: 8 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: 4, transition: { duration: 0.12, ease: EASE_OUT } }}
            transition={{ duration: 0.18, ease: EASE_OUT }}
          >
            <div className="g-spread">
              <button
                type="button"
                className="g-btn g-btn--quiet g-grow"
                style={{ justifyContent: 'flex-start', textAlign: 'left', paddingInline: 0 }}
                onClick={() => dismissToast(t.id)}
              >
                {t.message}
              </button>
              {t.action && (
                <button
                  type="button"
                  className="g-btn g-btn--sm"
                  onClick={() => {
                    t.action.onAction()
                    dismissToast(t.id)
                  }}
                >
                  {t.action.label}
                </button>
              )}
            </div>
          </motion.div>
        ))}
      </AnimatePresence>
    </div>
  )
}
