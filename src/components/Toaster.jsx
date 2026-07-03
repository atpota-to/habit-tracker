import { motion, AnimatePresence } from 'motion/react'
import { AlertCircle, Check, Info } from 'lucide-react'
import { useToasts, dismissToast } from '../state/toastStore.js'

// Toasts: tap the body to dismiss, flick left/right to dismiss, or hit the
// optional action (e.g. Undo). Enter/exit spring like the rest of the app.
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
            initial={{ opacity: 0, y: 14, scale: 0.96 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, scale: 0.96 }}
            transition={{ duration: 0.2, ease: [0.22, 1, 0.36, 1] }}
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
