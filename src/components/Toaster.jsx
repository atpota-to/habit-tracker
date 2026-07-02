import { motion, AnimatePresence } from 'motion/react'
import { AlertCircle, Check, Info } from 'lucide-react'
import { useToasts, dismissToast } from '../state/toastStore.js'

export default function Toaster() {
  const toasts = useToasts()
  return (
    <div className="toasts" aria-live="polite" role="status">
      <AnimatePresence>
        {toasts.map((t) => (
          <motion.button
            key={t.id}
            type="button"
            className={`toast ${t.type}`}
            onClick={() => dismissToast(t.id)}
            initial={{ opacity: 0, y: 14, scale: 0.96 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, scale: 0.96 }}
            transition={{ duration: 0.2, ease: [0.22, 1, 0.36, 1] }}
          >
            {t.type === 'success' ? <Check size={15} /> : t.type === 'info' ? <Info size={15} /> : <AlertCircle size={15} />}
            <span>{t.message}</span>
          </motion.button>
        ))}
      </AnimatePresence>
    </div>
  )
}
