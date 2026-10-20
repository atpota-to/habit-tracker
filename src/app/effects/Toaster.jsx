// Toaster: the one toast region, drawing state/toastStore.js through
// ui/Toast (data-map §5.3). Always mounted, even when empty, so a new toast
// is announced (ToastRegion is a polite live region portaled into <body>,
// left out of an open sheet's inert sweep). An error toast says so with an
// icon and words, never red. A toast's action runs, then the toast goes. A
// toast pushed with `{ dismissible: false }` has no close button
// (app/effects/useStateToast.js: it stands for a state). A toast that goes
// with focus inside it (its action or its close pressed, or taken down by
// the code that pushed it) hands focus to the page's <main> first rather
// than dropping it to <body>; with a sheet open the sheet keeps it.
//
// A timed toast waits while focus or the pointer is inside it and runs on
// with the time it had left once both have gone (holdToast, WCAG 2.2.1); one
// with an action lives at least 8s (state/toastStore.js#ACTION_TTL). None
// waits for ever.
//
// On desktop a toast keeps to the band right of the page's main column (a
// MainColumn, or any column marked data-column="main"), as it keeps beside
// a dialog, so it never covers the column's end (a row's Log, a chevron):
// the band's width, at least 280px, is published on <html> as --toast-band
// (ui/Toast.module.css) while a toast is up.
//
// While a toast that stays is up, the height of those toasts and the gap
// under them is published on <html> as --toast-hold: during a check-in on a
// phone they sit where the sync line and the card's head would be and never
// leave, so the page moves down by that much (app/FocusLayout.module.css). A
// brief toast is left out: it lays over the head for its moment.
import { useLayoutEffect, useRef } from 'react'
import { dismissToast, holdToast, useToasts } from '../../state/toastStore.js'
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

const px = (name) => parseFloat(getComputedStyle(document.documentElement).getPropertyValue(name)) || 0

function useBand(on) {
  useLayoutEffect(() => {
    if (!on || typeof window === 'undefined') return undefined
    const root = document.documentElement
    const desk = window.matchMedia('(min-width: 1000px)')
    let frame = 0
    const apply = () => {
      frame = 0
      const col = desk.matches ? document.querySelector('#main [data-column="main"]') : null
      const r = col?.getBoundingClientRect()
      if (!r?.width) {
        root.style.removeProperty('--toast-band')
        return
      }
      // The region's right edge is --s-6 in from the window; it keeps --s-4 from the column.
      const band = root.clientWidth - px('--s-6') - px('--s-4') - r.right
      root.style.setProperty('--toast-band', `${Math.floor(Math.max(280, band))}px`)
    }
    const later = () => {
      if (!frame) frame = requestAnimationFrame(apply)
    }
    apply()
    // A route change (the toast outlives the page that pushed it) or a resize moves the column.
    const mo = typeof MutationObserver === 'function' ? new MutationObserver(later) : null
    mo?.observe(document.body, { childList: true, subtree: true })
    window.addEventListener('resize', later)
    return () => {
      mo?.disconnect()
      window.removeEventListener('resize', later)
      if (frame) cancelAnimationFrame(frame)
      root.style.removeProperty('--toast-band')
    }
  }, [on])
}

function keepFocus(had = !!document.activeElement?.closest?.('[data-toast-region]')) {
  if (!had) return
  requestAnimationFrame(() => {
    const at = document.activeElement
    if (at && at !== document.body) return
    if (document.querySelector('body > [data-overlay]:not([data-overlay="closing"])')) return
    document.getElementById('main')?.focus({ preventScroll: true })
  })
}

/**
 * One toast: holds its timer while focus or the pointer is inside it, and
 * when it goes with focus inside, hands focus on first. Its layout cleanup
 * runs before React takes its node out of the page, and the focus flag is
 * kept from its own focus events, so either way the move is not missed.
 */
function ToastItem({ t }) {
  const focusIn = useRef(false)
  const pointerIn = useRef(false)
  const hold = () => holdToast(t.id, focusIn.current || pointerIn.current)
  useLayoutEffect(() => () => keepFocus(focusIn.current), [])
  return (
    <Toast
      tone={t.type === 'error' ? 'error' : 'default'}
      onFocus={() => {
        focusIn.current = true
        hold()
      }}
      onBlur={(e) => {
        if (e.currentTarget.contains(e.relatedTarget)) return
        focusIn.current = false
        hold()
      }}
      onPointerEnter={() => {
        pointerIn.current = true
        hold()
      }}
      onPointerLeave={() => {
        pointerIn.current = false
        hold()
      }}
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
  )
}

export default function Toaster() {
  const toasts = useToasts()
  useHoldHeight(toasts.some((t) => t.dismissible === false))
  useBand(toasts.length > 0)
  return (
    <ToastRegion>
      {toasts.map((t) => (
        <ToastItem key={t.id} t={t} />
      ))}
    </ToastRegion>
  )
}
