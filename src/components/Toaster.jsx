import { motion, AnimatePresence } from 'motion/react'
import { AlertCircle, Check, Info } from 'lucide-react'
import { useToasts, dismissToast } from '../state/toastStore.js'
import { EASE_GLIDE, EASE_EXIT } from '../utils/motion.js'

// Toasts: tap the body to dismiss, flick left/right to dismiss, or hit the
// optional action (e.g. Undo). They drift up and resolve into focus — no
// scale pop (docs/observatory.md — Motion).
export default function Toaster() {
  const toasts = useToasts()
  return (
    <div className="toasts" aria-live="polite" role="status">
      <AnimatePresence>
        {toasts.map((t) => (
          <motion.div
            key={t.id}
            className={`toast ${t.type}`}
            drag="x"
            dragConstraints={{ left: 0, right: 0 }}
            dragElastic={0.7}
            onDragEnd={(_, info) => {
              if (Math.abs(info.offset.x) > 80 || Math.abs(info.velocity.x) > 500) dismissToast(t.id)
            }}
            initial={{ opacity: 0, y: 12, filter: 'blur(6px)' }}
            animate={{ opacity: 1, y: 0, filter: 'blur(0px)' }}
            exit={{ opacity: 0, y: 6, filter: 'blur(4px)', transition: { duration: 0.16, ease: EASE_EXIT } }}
            transition={{ duration: 0.3, ease: EASE_GLIDE }}
          >
            <button type="button" className="toast-body" onClick={() => dismissToast(t.id)}>
              {t.type === 'success' ? <Check size={15} /> : t.type === 'info' ? <Info size={15} /> : <AlertCircle size={15} />}
              <span>{t.message}</span>
            </button>
            {t.action && (
              <button
                type="button"
                className="toast-action"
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
