import { useToasts, dismissToast } from '../state/toastStore.js'
import { cx } from './mt/cx.js'

// Toasts — docs/multitrack.md §B.7, styled by 31-feedback.css.
//
// A toast is inverted paper-on-ink for a moment: it reads over any screen
// without a shadow to lift it off the page. Tap the body to dismiss, or hit
// the optional action (Undo, Resolve).
//
// MOTION. The entrance is `animation: mt-fade var(--dur-2)` on `.mt-toast`
// itself (§A.5) — the stylesheet owns it, so there is no animation library in
// the tree and `prefers-reduced-motion` in 00-base.css already zeroes it. A
// dismissed toast simply leaves; nothing performs on the way out.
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
      {toasts.map((t) => (
        <div key={t.id} className={cx('mt-toast', TONE[t.type])} data-tone={t.type || undefined}>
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
        </div>
      ))}
    </div>
  )
}
