import { motion, AnimatePresence } from 'motion/react'
import { useToasts, dismissToast } from '../state/toastStore.js'
import { cx } from './mt/cx.js'
import { EASE_OUT } from './mt/constants.js'

// Toasts — docs/multitrack.md §B.7, styled by m31-feedback.css.
//
// A toast is inverted paper-on-ink for a moment: it reads over any screen
// without a shadow to lift it off the page. Tap the body to dismiss, flick it
// left or right, or hit the optional action (Undo, Resolve).
//
// TONE. There is no success green and no accent (§J rule 3): a completed goal
// is DERIVED, and a derived value reads in ink like everything else — so a
// 'success' toast is simply a toast. An error keeps the ink ground too and
// takes a --neg edge, because --neg is error copy and a destructive confirm,
// never a whole surface.
const TONE = { error: 'mt-toast--neg' }

export default function Toaster() {
  const toasts = useToasts()
  return (
    <div className="mt-toaster" aria-live="polite" role="status">
      <AnimatePresence>
        {toasts.map((t) => (
          <motion.div
            key={t.id}
            className={cx('mt-toast', TONE[t.type])}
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
            <button type="button" className="mt-grow" onClick={() => dismissToast(t.id)}>
              {t.message}
            </button>
            {t.action && (
              <button
                type="button"
                className="mt-toast-act"
                onClick={() => {
                  t.action.onAction()
                  dismissToast(t.id)
                }}
              >
                {t.action.label}
              </button>
            )}
          </motion.div>
        ))}
      </AnimatePresence>
    </div>
  )
}
