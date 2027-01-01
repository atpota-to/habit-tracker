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
// A touch can push a toast away (owner, 2026-12-29: the close button alone
// was easy to miss): sideways, or toward the edge it sits at (down at the
// foot of the window, up at the top). Past 48px, or a quick flick, it goes
// the way it was going; short of that it settles back. Only a toast with a
// close button; the button stays the named way to close it. A touch is a
// drag once it has travelled 8px, or 16px where it went down on the toast's
// action or its close button, so a finger that shifts as it presses Open
// still presses it (owner, 2027-01-01: it did nothing on an iPhone).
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
//
// Everywhere else such a toast sits at the foot of the window for as long as
// it holds, so the page makes room for it there (WCAG 2.4.11): the band from
// the window's bottom edge to the top of the highest one, and a --s-4 gap,
// is published as --toast-room. The shell's end and scroll padding take it
// (app/Shell.module.css, app/FocusLayout.module.css), a page's own sticky
// foot grows by what it needs over that foot (--toast-foot-room,
// ui/Toast.module.css), and a control that takes keyboard focus under one is
// scrolled clear of it whatever scroll padding its page set
// (app/useFocusClear.js). On desktop it counts only while the toast reaches
// over the main column (none marked, or the band under 280px); while a sheet
// puts the toasts at the top for a moment, the room stays as it was.
import { useEffect, useLayoutEffect, useRef } from 'react'
import { dismissToast, holdToast, useToasts } from '../../state/toastStore.js'
import { Toast, ToastRegion } from '../../ui'
import { dragAxis, dragOffset, sendsAway } from '../../utils/toastSwipe.js'
import { useFocusClear } from '../useFocusClear.js'

const px = (name) => parseFloat(getComputedStyle(document.documentElement).getPropertyValue(name)) || 0
const BAND_MIN = 280
const stays = () => [...document.querySelectorAll('[data-toast-region] > [data-stays]:not([data-leaving])')]
// The check-in's page, where toasts sit at the top (ui/Toast.module.css).
const onCheckin = () => !!document.querySelector('main[data-screen="checkin"][data-surface="dark"]')

/**
 * The width of the band right of the page's main column on desktop (a toast
 * takes at least BAND_MIN), or null with no column marked, or on a phone.
 * The region's right edge is --s-6 in from the window; it keeps --s-4 from
 * the column.
 */
function bandWidth() {
  if (!window.matchMedia('(min-width: 1000px)').matches) return null
  const r = document.querySelector('#main [data-column="main"]')?.getBoundingClientRect()
  if (!r?.width) return null
  return document.documentElement.clientWidth - px('--s-6') - px('--s-4') - r.right
}

/** --toast-hold and --toast-room (above) while a toast that stays is up. */
function useHoldHeight(held) {
  useLayoutEffect(() => {
    const region = document.querySelector('[data-toast-region]')
    if (!held || !region) return undefined
    const root = document.documentElement
    let frame = 0
    // Layout offsets, not the drawn box: a toast slides in from 12px lower.
    const apply = () => {
      frame = 0
      let top = Infinity
      let bottom = 0
      for (const el of region.querySelectorAll(':scope > [data-stays]:not([data-leaving])')) {
        top = Math.min(top, el.offsetTop)
        bottom = Math.max(bottom, el.offsetTop + el.offsetHeight)
      }
      const gap = parseFloat(getComputedStyle(region).rowGap) || 0
      if (bottom > 0) root.style.setProperty('--toast-hold', `${Math.ceil(bottom + gap)}px`)
      else root.style.removeProperty('--toast-hold')
      const at = region.getBoundingClientRect().top + top
      const band = bandWidth()
      if (!(bottom > 0) || onCheckin() || (band != null && band >= BAND_MIN)) root.style.removeProperty('--toast-room')
      // In the top half a sheet has them for now: the page keeps its room.
      else if (at >= window.innerHeight / 2) root.style.setProperty('--toast-room', `${Math.ceil(window.innerHeight - at + px('--s-4'))}px`)
    }
    const later = () => {
      if (!frame) frame = requestAnimationFrame(apply)
    }
    apply()
    const ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(later) : null
    ro?.observe(region)
    // A route change or a page's own foot moves the region or the column.
    const mo = typeof MutationObserver === 'function' ? new MutationObserver(later) : null
    mo?.observe(document.body, { childList: true, subtree: true })
    window.addEventListener('resize', later)
    return () => {
      ro?.disconnect()
      mo?.disconnect()
      window.removeEventListener('resize', later)
      if (frame) cancelAnimationFrame(frame)
      root.style.removeProperty('--toast-hold')
      root.style.removeProperty('--toast-room')
    }
  }, [held])
}

function useBand(on) {
  useLayoutEffect(() => {
    if (!on || typeof window === 'undefined') return undefined
    const root = document.documentElement
    let frame = 0
    const apply = () => {
      frame = 0
      const band = bandWidth()
      if (band == null) root.style.removeProperty('--toast-band')
      else root.style.setProperty('--toast-band', `${Math.floor(Math.max(BAND_MIN, band))}px`)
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

const focusInToasts = () => !!document.activeElement?.closest?.('[data-toast-region]')

// The default is a call, not the test itself: written out here, the build's
// compiler made it name a variable nothing declares, and every press of a
// toast's action threw before it did anything (scripts/check-names.mjs).
function keepFocus(had = focusInToasts()) {
  if (!had) return
  requestAnimationFrame(() => {
    const at = document.activeElement
    if (at && at !== document.body) return
    if (document.querySelector('body > [data-overlay]:not([data-overlay="closing"])')) return
    document.getElementById('main')?.focus({ preventScroll: true })
  })
}

const NO_CLICK_MS = 400 // after a drag is let go, a click on the toast is the drag's

/**
 * Push a toast away with a touch (above). `away` runs once it is let go far
 * enough; the toast leaves from where the finger left it (--away-x and
 * --away-y, ui/Toast.module.css#toastOut). The press that ends a drag is not
 * a click on the close button or the action under it; a touch that went down
 * on one of those is a press for longer before it is a drag
 * (utils/toastSwipe.js, which holds the distances and the rules).
 */
function useSwipeAway(ref, away, on) {
  const awayRef = useRef(away)
  awayRef.current = away
  useEffect(() => {
    const el = ref.current
    if (!el || !on) return undefined
    let drag = null
    // Read off one clock, performance.now(), here and at the click: a
    // touch's pointer events and the click after them are two kinds of
    // event, and nothing here should rest on their timeStamps agreeing.
    let noClickUntil = 0
    const down = (e) => {
      if (e.pointerType === 'mouse' || !e.isPrimary) return
      const r = el.getBoundingClientRect()
      const control = e.target?.closest?.('button, a')
      drag = {
        id: e.pointerId,
        x: e.clientX,
        y: e.clientY,
        t: e.timeStamp,
        axis: null,
        dx: 0,
        dy: 0,
        top: r.top + r.height / 2 < window.innerHeight / 2,
        onControl: !!control && el.contains(control),
      }
    }
    const move = (e) => {
      if (!drag || e.pointerId !== drag.id) return
      const dx = e.clientX - drag.x
      const dy = e.clientY - drag.y
      if (!drag.axis) {
        drag.axis = dragAxis(dx, dy, drag.onControl)
        if (!drag.axis) return
        try {
          el.setPointerCapture(drag.id)
        } catch {
          // The pointer has already gone: the drag ends at the next event.
        }
        el.setAttribute('data-dragging', '')
      }
      const at = dragOffset(drag.axis, dx, dy, drag.top)
      drag.dx = at.dx
      drag.dy = at.dy
      el.style.transform = `translate(${drag.dx}px, ${drag.dy}px)`
      el.style.opacity = String(Math.max(0.35, 1 - Math.hypot(drag.dx, drag.dy) / 180))
    }
    const end = (e) => {
      if (!drag || e.pointerId !== drag.id) return
      const d = drag
      drag = null
      if (!d.axis) return
      el.removeAttribute('data-dragging')
      noClickUntil = performance.now() + NO_CLICK_MS
      if (e.type === 'pointerup' && sendsAway(d.axis, d, d.top, e.timeStamp - d.t)) {
        el.style.setProperty('--away-x', `${d.dx * 2}px`)
        el.style.setProperty('--away-y', `${d.dy * 2}px`)
        awayRef.current?.()
        return
      }
      el.style.transform = ''
      el.style.opacity = ''
    }
    const click = (e) => {
      if (performance.now() > noClickUntil) return
      e.stopPropagation()
      e.preventDefault()
    }
    el.addEventListener('pointerdown', down)
    el.addEventListener('pointermove', move)
    el.addEventListener('pointerup', end)
    el.addEventListener('pointercancel', end)
    el.addEventListener('click', click, true)
    return () => {
      el.removeEventListener('pointerdown', down)
      el.removeEventListener('pointermove', move)
      el.removeEventListener('pointerup', end)
      el.removeEventListener('pointercancel', end)
      el.removeEventListener('click', click, true)
    }
  }, [ref, on])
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
  const root = useRef(null)
  const hold = () => holdToast(t.id, focusIn.current || pointerIn.current)
  const closes = t.dismissible !== false
  useSwipeAway(
    root,
    () => {
      keepFocus(focusIn.current)
      dismissToast(t.id)
    },
    closes && !t.leaving,
  )
  useLayoutEffect(() => () => keepFocus(focusIn.current), [])
  // On its way out (state/toastStore.js#dismissToast) it fades for a moment:
  // inert, so focus inside it moves on now rather than when it is gone.
  useLayoutEffect(() => {
    if (t.leaving) keepFocus(focusIn.current)
  }, [t.leaving])
  return (
    <Toast
      ref={root}
      tone={t.type === 'error' ? 'error' : 'default'}
      data-leaving={t.leaving ? '' : undefined}
      inert={t.leaving ? '' : undefined}
      aria-hidden={t.leaving ? 'true' : undefined}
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
        !closes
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
  const held = toasts.some((t) => t.dismissible === false && !t.leaving)
  useHoldHeight(held)
  useBand(toasts.some((t) => !t.leaving))
  useFocusClear(stays, held)
  return (
    <ToastRegion>
      {toasts.map((t) => (
        <ToastItem key={t.id} t={t} />
      ))}
    </ToastRegion>
  )
}
