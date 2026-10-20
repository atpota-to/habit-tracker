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
//
// While a toast that stays is up, the height of those toasts and the gap
// under them is published on <html> as --toast-hold: during a check-in on a
// phone they sit where the sync line and the card's head would be and never
// leave, so the page moves down by that much (app/FocusLayout.module.css). A
// brief toast is left out: it lays over the head for its moment.
import { useLayoutEffect } from 'react'
import { dismissToast, useToasts } from '../../state/toastStore.js'
import { Toast, ToastRegion } from '../../ui'

function useHoldHeight(held) {
  useLayoutEffect(() => {
    const region = document.querySelector('[data-toast-region]')
    if (!held || !region) return undefined
    const root = document.documentElement
    // Layout offsets, not the drawn box: a toast slides in from 12px lower.
    const apply = () => {
      let bottom = 0
      for (const el of region.querySelectorAll(':scope > [data-stays]')) bottom = Math.max(bottom, el.offsetTop + el.offsetHeight)
      const gap = parseFloat(getComputedStyle(region).rowGap) || 0
      if (bottom > 0) root.style.setProperty('--toast-hold', `${Math.ceil(bottom + gap)}px`)
      else root.style.removeProperty('--toast-hold')
    }
    apply()
    const ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(apply) : null
    ro?.observe(region)
    window.addEventListener('resize', apply)
    return () => {
      ro?.disconnect()
      window.removeEventListener('resize', apply)
      root.style.removeProperty('--toast-hold')
    }
  }, [held])
}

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
  useHoldHeight(toasts.some((t) => t.dismissible === false))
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
