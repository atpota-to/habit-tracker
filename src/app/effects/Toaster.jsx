// Toaster: the one toast region, drawing state/toastStore.js through
// ui/Toast (data-map §5.3). Always mounted, even when empty, so a new toast
// is announced (ToastRegion is a polite live region portaled into <body>,
// left out of an open sheet's inert sweep). An error toast says so with an
// icon and words, never red. A toast's action runs, then the toast goes. A
// toast pushed with `{ dismissible: false }` has no close button
// (app/effects/useStateToast.js: it stands for a state).
import { dismissToast, useToasts } from '../../state/toastStore.js'
import { Toast, ToastRegion } from '../../ui'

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
                    try {
                      t.action.onAction?.()
                    } finally {
                      dismissToast(t.id)
                    }
                  },
                }
              : undefined
          }
          onDismiss={t.dismissible === false ? undefined : () => dismissToast(t.id)}
        >
          {t.message}
        </Toast>
      ))}
    </ToastRegion>
  )
}
