// Toaster: the one toast region, drawing state/toastStore.js through
// ui/Toast (data-map §5.3). Always mounted, even when empty, so a new toast
// is announced (ToastRegion is a polite live region portaled into <body>,
// left out of an open sheet's inert sweep). An error toast says so with an
// icon and words, never red. A toast's action runs, then the toast goes. A
// toast pushed with `{ dismissible: false }` has no close button
// (app/effects/useStateToast.js: it stands for a state). A toast pressed
// (its action or its close) goes with the button that had focus, so focus
// moves to the page's <main> rather than dropping to <body>; with a sheet
// open the sheet keeps it.
import { dismissToast, useToasts } from '../../state/toastStore.js'
import { Toast, ToastRegion } from '../../ui'

function keepFocus() {
  if (!document.activeElement?.closest?.('[data-toast-region]')) return
  requestAnimationFrame(() => {
    const at = document.activeElement
    if (at && at !== document.body) return
    if (document.querySelector('body > [data-overlay]:not([data-overlay="closing"])')) return
    document.getElementById('main')?.focus({ preventScroll: true })
  })
}

export default function Toaster() {
  const toasts = useToasts()
  return (
    <ToastRegion>
      {toasts.map((t) => (
        <Toast
          key={t.id}
          tone={t.type === 'error' ? 'error' : 'default'}
          action={
            t.action
              ? {
                  label: t.action.label,
                  onClick: () => {
                    keepFocus()
                    try {
                      t.action.onAction?.()
                    } finally {
                      dismissToast(t.id)
                    }
                  },
                }
              : undefined
          }
          onDismiss={
            t.dismissible === false
              ? undefined
              : () => {
                  keepFocus()
                  dismissToast(t.id)
                }
          }
        >
          {t.message}
        </Toast>
      ))}
    </ToastRegion>
  )
}
