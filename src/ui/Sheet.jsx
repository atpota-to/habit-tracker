// Sheet: the phone bottom sheet, and the modal engine Dialog and
// ResponsiveSheet share (spec 4.1, 5 "Overlays", 10.4; D4b, D14).
//
//   const [open, setOpen] = useState(false)
//   <Button onClick={() => setOpen(true)}>Log a run</Button>
//   <Sheet open={open} onClose={() => setOpen(false)} title="Log a run"
//     description="This week: 14.1 of 20 km" leading={<RowIcon color="brick" icon={...} />}
//     footer={<><Button variant="secondary" onClick={close}>Cancel</Button>
//              <Button variant="label" color="brick" full>Log 5.9 km</Button></>}>
//     ...
//   </Sheet>
//
// Behaviour (every kind)
// - Rendered in a portal on <body>, over a scrim. role="dialog", aria-modal,
//   labelled by its title and described by its description.
// - On open, focus moves to initialFocus (a ref) or to the panel itself (so a
//   screen reader starts at the title). On a touch device that is never a
//   field that opens the keyboard: the keys would cover the sheet before it
//   was seen, so the panel takes focus and the keyboard waits for a tap on
//   the field (utils/mobileAutofocus.js#sheetFocus). On close focus goes back
//   to whatever had it before, usually the button that opened it. A sheet
//   opened from a sheet that is closing (its button opened this one as it
//   went) gives focus back to that sheet's own opener instead. An opener that
//   is no longer on the page hands it to the screen's <main id="main">.
// - Tab and Shift+Tab cycle inside it. A body that scrolls and holds
//   nothing Tab can reach (a list of words, a listbox whose field keeps the
//   focus) becomes a Tab stop itself, so the arrow keys scroll it (WCAG
//   2.1.1); one with a control in it never is. Esc and a press on the scrim call
//   onClose. Everything else on <body> is inert while it is open, and the
//   page behind does not scroll. Sheets stack: the topmost one owns Esc.
// - It rises over --dur-rise, solid, and sinks over --dur-sink before it
//   unmounts (a 120ms fade under reduced motion). A sheet that opens as
//   another goes takes that one's scrim over at once (data-handoff), so the
//   page behind keeps one dimness through the swap.
// - A bottom sheet on an iPhone, with the keyboard up: iOS ends every fixed
//   layer above the keyboard and its glass, and draws the page on under
//   them. A fill beside the layer in the portal, page content rather than
//   fixed, carries the sheet's surface and the scrim's dimness down there
//   (useKeyboardFill.js). iOS only, from the moment one of the sheet's
//   fields takes focus until the keyboard is down.
//
// Props
//   open, onClose          controlled; onClose runs on Esc, scrim, the close button
//   title, description     the heading (h2) and the line under it
//   leading                a node before the title (the tracker's RowIcon, D4b)
//   showClose              the round close button (default true); closeLabel;
//                          closeDisabled keeps it in place but inert
//                          (aria-disabled), e.g. while a post is on its way
//   footer                 the actions row at the foot (Cancel + the primary);
//                          a button in it whose press can't be undone (Delete,
//                          Discard) is marked data-final: a press on it counts
//                          once the sheet has been up for a moment, so the
//                          second half of the double click that opened the
//                          sheet never answers it unread
//   toolbar                a node that stays put between the heading and the
//                          scrolling body (a picker's search and its tabs)
//   note                   a line that stays put between the scrolling body
//                          and the actions (a log sheet's privacy sentence:
//                          said where the decision is made, never scrolled
//                          out of sight under the buttons)
//   initialFocus           a ref to focus on open (a text field: not on touch)
//   labelledBy             label it by another element instead of the title
//   inline                 render in place with no portal, no focus or inert
//                          handling and no aria-modal: a static picture for the
//                          gallery and docs, inside a position: relative frame
//
// Exports: default Sheet (always a bottom sheet), ResponsiveSheet (a sheet
// under 1000px, a centred dialog from 1000px), and Modal ({ kind:
// 'sheet' | 'dialog' | 'responsive', ...the props above }), which Dialog.jsx
// uses.
import { useCallback, useEffect, useId, useRef, useState } from 'react'
import useLayoutEffect from './useIsoLayoutEffect.js'
import { createPortal } from 'react-dom'
import IconButton from './IconButton.jsx'
import { Icons } from './icons.jsx'
import { useScrollEdges } from './scrollEdges.js'
import useKeyboardFill from './useKeyboardFill.js'
import { sheetFocus } from '../utils/mobileAutofocus.js'
import { wasRead } from '../utils/readFirst.js'
import s from './Sheet.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')
const KINDS = { sheet: s.sheet, dialog: s.dialog, responsive: s.responsive }
// The kinds that are a bottom sheet on a phone, and so have a fill under the
// keyboard there (a responsive one's is off from 1000px, by CSS).
const FILLS = { sheet: s.fill, responsive: cx(s.fill, s.fillResponsive) }

// Open modals, topmost last; and the scroll lock they share.
const stack = []
let lockCount = 0
let savedOverflow = ''
// Each modal's host → { active, opener }: when one opens as another closes
// (a sheet whose button opens the next sheet as it goes), focus is still on
// the closing one's button, which is about to leave the page. The new one
// hands focus back to where the closing one would have.
const modals = new WeakMap()

const FOCUSABLE = [
  'a[href]',
  'area[href]',
  'button:not([disabled])',
  'input:not([disabled]):not([type="hidden"])',
  'select:not([disabled])',
  'textarea:not([disabled])',
  'iframe',
  'audio[controls]',
  'video[controls]',
  '[contenteditable]:not([contenteditable="false"])',
  '[tabindex]',
].join(',')

// What Tab can reach inside root, in order: visible, not inert, tabIndex >= 0,
// and one radio per named group (the checked one, else the first).
export function tabbables(root) {
  const seenGroups = new Map()
  const out = []
  for (const el of root.querySelectorAll(FOCUSABLE)) {
    if (el.tabIndex < 0 || el.closest('[inert]')) continue
    if (!(el.offsetWidth || el.offsetHeight || el.getClientRects().length)) continue
    if (getComputedStyle(el).visibility === 'hidden') continue
    if (el.type === 'radio' && el.name) {
      const key = el.name
      const prev = seenGroups.get(key)
      if (prev) {
        if (el.checked && !prev.checked) out[out.indexOf(prev)] = el
        if (el.checked) seenGroups.set(key, el)
        continue
      }
      seenGroups.set(key, el)
    }
    out.push(el)
  }
  return out
}

export function Modal({
  kind = 'sheet',
  open,
  onClose,
  title,
  description,
  leading,
  showClose = true,
  closeLabel = 'Close',
  closeDisabled = false,
  footer,
  toolbar,
  note,
  initialFocus,
  labelledBy,
  inline = false,
  className,
  children,
}) {
  const uid = useId()
  const titleId = `${uid}-title`
  const descId = `${uid}-desc`
  const panelRef = useRef(null)
  const layerRef = useRef(null)
  const fillRef = useRef(null)
  // The body fades at an edge while more of it is hidden there (base.css).
  const bodyEdges = useScrollEdges('y')
  const bodyRef = useRef(null)
  const setBody = useCallback(
    (el) => {
      bodyRef.current = el
      bodyEdges(el)
    },
    [bodyEdges],
  )
  const onCloseRef = useRef(onClose)
  onCloseRef.current = onClose

  // Mounted while open and while the exit plays.
  const [mounted, setMounted] = useState(!!open)
  const [closing, setClosing] = useState(false)
  const [prevOpen, setPrevOpen] = useState(!!open)
  if (!!open !== prevOpen) {
    setPrevOpen(!!open)
    if (open) {
      setMounted(true)
      setClosing(false)
    } else if (mounted) {
      setClosing(true)
    }
  }

  const [host] = useState(() => (inline || typeof document === 'undefined' ? null : document.createElement('div')))
  const active = mounted && !closing && !inline

  useLayoutEffect(() => {
    if (!host || !mounted) return
    host.setAttribute('data-overlay', '')
    document.body.appendChild(host)
    return () => host.remove()
  }, [host, mounted])
  // Opening as another sheet goes (that one's button opened this one): once
  // this commit is done both are on the page, and before the first paint
  // this one's scrim takes over from the other's (Sheet.module.css).
  useLayoutEffect(() => {
    if (!host || !mounted) return
    host.removeAttribute('data-handoff')
    queueMicrotask(() => {
      if (!host.isConnected || host.getAttribute('data-overlay') !== '') return
      const leaving = [...document.querySelectorAll('[data-overlay="closing"]')].filter((el) => el !== host && !el.hasAttribute('data-handoff'))
      if (!leaving.length) return
      host.setAttribute('data-handoff', 'in')
      for (const el of leaving) el.setAttribute('data-handoff', 'out')
    })
  }, [host, mounted])

  // data-overlay="closing" while the exit plays, so page-level CSS (toasts
  // over an open sheet, ui/Toast.module.css) can tell a sheet on its way out.
  useLayoutEffect(() => {
    if (host && mounted) host.setAttribute('data-overlay', closing ? 'closing' : '')
  }, [host, mounted, closing])

  // A body that scrolls with nothing in it to Tab to is a Tab stop itself
  // (the header has the rest). Read from what the edges watcher already
  // writes: the body has data-more-start or data-more-end exactly while part
  // of it is out of view, so nothing is measured here but what Tab reaches,
  // and only while it scrolls.
  useEffect(() => {
    const body = bodyRef.current
    if (!mounted || inline || !body || typeof MutationObserver !== 'function') return
    let frame = 0
    const settle = () => {
      frame = 0
      const scrolls = body.hasAttribute('data-more-start') || body.hasAttribute('data-more-end')
      // tabbables reads what is inside it, never the body's own tabindex.
      const own = scrolls && tabbables(body).length === 0
      if (own) {
        if (body.getAttribute('tabindex') !== '0') body.setAttribute('tabindex', '0')
      } else if (body.hasAttribute('tabindex') && document.activeElement !== body) {
        // Not from under the focus: it goes at the next change once focus has left.
        body.removeAttribute('tabindex')
      }
    }
    const queue = () => {
      if (!frame) frame = requestAnimationFrame(settle)
    }
    settle()
    const seen = new MutationObserver(queue)
    seen.observe(body, { attributes: true, attributeFilter: ['data-more-start', 'data-more-end'], childList: true, subtree: true })
    return () => {
      seen.disconnect()
      if (frame) cancelAnimationFrame(frame)
    }
  }, [mounted, inline, host])

  // On an iPhone with the keyboard up the page shows under the sheet, where
  // no fixed layer can draw: the fill covers it (useKeyboardFill.js), from
  // the rise to the end of the exit. After the effect that puts the host on
  // the page, so its first measure has something to read.
  const fillClass = inline ? null : FILLS[kind in KINDS ? kind : 'sheet']
  useKeyboardFill(layerRef, panelRef, fillRef, mounted && !!fillClass)

  // While active: inert the rest of the page, lock scroll, move focus in;
  // on the way out, undo all three and give focus back.
  const activeRef = useRef(false)
  // The element that had focus before the sheet opened. Kept in a ref so
  // StrictMode's second run of the effect below cannot replace it: by then
  // focus is on the panel, or on <body> (the simulated unmount took the host,
  // and the focused panel with it, out of the page).
  const openerRef = useRef(null)
  const cameUpRef = useRef(0)
  useLayoutEffect(() => {
    if (!active) return
    cameUpRef.current = performance.now()
    const me = uid
    activeRef.current = true
    stack.push(me)
    const had = document.activeElement
    if (had && had !== document.body && !(host && host.contains(had))) {
      const owner = had.closest?.('[data-overlay]')
      const info = owner && owner !== host ? modals.get(owner) : null
      openerRef.current = info && !info.active && info.opener ? info.opener : had
    }
    const previous = openerRef.current
    if (host) modals.set(host, { active: true, opener: previous })
    const madeInert = []
    for (const el of document.body.children) {
      if (el === host || el.inert || el.hasAttribute('data-toast-region')) continue
      if (['SCRIPT', 'STYLE', 'TEMPLATE', 'LINK'].includes(el.tagName)) continue
      el.inert = true
      madeInert.push(el)
    }
    if (lockCount++ === 0) {
      savedOverflow = document.documentElement.style.overflow
      document.documentElement.style.overflow = 'hidden'
    }
    sheetFocus(initialFocus?.current, panelRef.current)?.focus({ preventScroll: true })

    function onKeyDown(e) {
      if (stack[stack.length - 1] !== me || e.defaultPrevented) return
      const panel = panelRef.current
      if (!panel) return
      if (e.key === 'Escape') {
        e.preventDefault()
        onCloseRef.current?.()
        return
      }
      if (e.key !== 'Tab') return
      const items = tabbables(panel)
      const current = document.activeElement
      if (!items.length) {
        e.preventDefault()
        panel.focus({ preventScroll: true })
        return
      }
      const first = items[0]
      const last = items[items.length - 1]
      const inside = panel.contains(current)
      if (e.shiftKey && (!inside || current === first || current === panel)) {
        e.preventDefault()
        last.focus()
      } else if (!e.shiftKey && (!inside || current === last)) {
        e.preventDefault()
        first.focus()
      }
    }
    document.addEventListener('keydown', onKeyDown)

    return () => {
      document.removeEventListener('keydown', onKeyDown)
      const i = stack.lastIndexOf(me)
      if (i >= 0) stack.splice(i, 1)
      for (const el of madeInert) el.inert = false
      if (--lockCount === 0) document.documentElement.style.overflow = savedOverflow
      activeRef.current = false
      const info = host ? modals.get(host) : null
      if (info) info.active = false
      // Give focus back after the commit: React puts focus back where it was
      // before a commit (the panel), which would undo a move made here. Skip
      // it if this sheet is active again (StrictMode re-runs the effect) or
      // if something outside it has already taken focus on purpose. When the
      // opener has gone (Join became Log Run, or it was on the page left
      // behind), focus goes to the screen's <main id="main">, so the next
      // Tab carries on in the page rather than at the skip link.
      queueMicrotask(() => {
        if (activeRef.current) return
        const now = document.activeElement
        const free = !now || now === document.body || (host && host.contains(now))
        if (!free) return
        if (previous && previous.isConnected && typeof previous.focus === 'function') {
          previous.focus({ preventScroll: true })
        } else {
          document.getElementById('main')?.focus({ preventScroll: true })
        }
      })
    }
    // initialFocus is read once, on open, so it is not a dependency.
  }, [active, host, uid])

  // The exit: unmount when the panel's animation ends, or after a beat if
  // there is none.
  useEffect(() => {
    if (!closing) return
    const t = setTimeout(() => {
      setMounted(false)
      setClosing(false)
    }, 400)
    return () => clearTimeout(t)
  }, [closing])

  // A press on a data-final button before its words could be read is dropped
  // here, on its way down. When it was made counts, not when it is heard: a
  // busy page hears it late. A key's press (detail 0) is let through: focus
  // starts on the panel, so it was moved to the button on purpose.
  function holdFinal(e) {
    if (!e.detail || inline || !e.target.closest('[data-final]') || wasRead(e.timeStamp, cameUpRef.current)) return
    e.preventDefault()
    e.stopPropagation()
  }

  if (!mounted) return null

  const hasHead = title || leading || showClose
  const node = (
    <div ref={layerRef} className={cx(s.layer, KINDS[kind] || s.sheet, inline && s.inline, closing && s.closing)}>
      <div className={s.scrim} aria-hidden="true" onClick={inline ? undefined : () => onCloseRef.current?.()} />
      <div
        ref={panelRef}
        role="dialog"
        aria-modal={inline ? undefined : 'true'}
        aria-labelledby={labelledBy || (title ? titleId : undefined)}
        aria-describedby={description ? descId : undefined}
        tabIndex={inline ? undefined : -1}
        className={cx(s.panel, className)}
        onClickCapture={holdFinal}
        // A form submitted in a sheet is the sheet's own: React carries the
        // event up through the portal, so a sheet opened from inside a
        // page's form would otherwise submit that form too.
        onSubmit={inline ? undefined : (e) => e.stopPropagation()}
        onAnimationEnd={(e) => {
          if (closing && e.target === e.currentTarget) {
            setMounted(false)
            setClosing(false)
          }
        }}
      >
        <span className={s.grabber} aria-hidden="true" />
        {hasHead && (
          <div className={cx(s.head, leading && s.withLeading)}>
            {leading && <span className={s.leading}>{leading}</span>}
            <div className={s.titles}>
              {title && (
                <h2 id={titleId} className={s.title}>
                  {title}
                </h2>
              )}
              {description && (
                <p id={descId} className={s.desc}>
                  {description}
                </p>
              )}
            </div>
            {showClose && (
              <IconButton
                className={s.close}
                label={closeLabel}
                icon={<Icons.close size={18} />}
                aria-disabled={closeDisabled ? 'true' : undefined}
                onClick={() => {
                  if (!closeDisabled) onCloseRef.current?.()
                }}
              />
            )}
          </div>
        )}
        {toolbar && <div className={s.toolbar}>{toolbar}</div>}
        <div ref={setBody} className={s.body}>
          {children}
        </div>
        {note && <div className={s.note}>{note}</div>}
        {footer && <div className={s.foot}>{footer}</div>}
      </div>
    </div>
  )
  if (!host) return node
  return createPortal(
    <>
      {fillClass && <div ref={fillRef} className={cx(fillClass, closing && s.fillClosing)} aria-hidden="true" />}
      {node}
    </>,
    host,
  )
}

export default function Sheet(props) {
  return <Modal {...props} kind="sheet" />
}

export function ResponsiveSheet(props) {
  return <Modal {...props} kind="responsive" />
}
