// Menu: a small menu behind a "more" button (report, block, leave). Spec 8;
// D13, D15, DD5 (the ⋯ buttons; the open menu is not drawn).
//
//   <Menu label="More: block or report" items={[
//     { label: 'Report', icon: <Flag />, onSelect: report },
//     { label: 'Block', icon: <Block />, onSelect: block },
//     { label: 'Leave group', icon: <Leave />, onSelect: leave, separated: true },
//   ]} />
//
// The WAI-ARIA menu button pattern: the trigger has aria-haspopup="menu" and
// aria-expanded; the popup is role="menu" with role="menuitem" buttons.
// Enter, Space or ArrowDown opens it on the first item, ArrowUp on the last;
// arrows move (wrapping), Home and End jump, a letter jumps to the next item
// that starts with it, Esc closes and returns to the trigger, Tab closes and
// moves on, a press outside closes. Choosing an item closes the menu, puts
// focus back on the trigger, then calls onSelect (so a sheet it opens hands
// focus back to the trigger when it closes). Esc is stopped here, so a menu
// inside a sheet closes without closing the sheet.
//
// Props
//   label       the trigger's accessible name (it shows only an icon)
//   items       [{ label, onSelect, icon?, disabled?, separated? }]
//   icon        the trigger's icon (default: three dots)
//   variant     the trigger's IconButton variant ('bare' default, 'fill')
//   align       'end' (default: the popup's right edge on the trigger's) | 'start'
//   placement   'below' (default) | 'above'
//   defaultOpen show it open without moving focus (a static picture)
//   describedBy the id of a line the trigger points at (why its items wait)
//
// Closing, the popup fades out over --dur-quick (LEAVE_MS) rather than
// vanishing: it is inert and aria-expanded is false from the first moment,
// so focus and assistive tech see it closed at once.
//
// The popup is kept inside the viewport sideways: one that would run off an
// edge (a tile's menu in a phone's left column, aligned to the trigger's
// right) slides back in by the overflow, 8px from the edge.
import { useEffect, useId, useRef, useState } from 'react'
import IconButton from './IconButton.jsx'
import { Icons } from './icons.jsx'
import useIsoLayoutEffect from './useIsoLayoutEffect.js'
import s from './Menu.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')
// How long a closing popup stays drawn (Menu.module.css, menuOut).
const LEAVE_MS = 120

export default function Menu({
  label,
  items = [],
  icon,
  variant = 'bare',
  align = 'end',
  placement = 'below',
  defaultOpen = false,
  describedBy,
  className,
}) {
  const uid = useId()
  const menuId = `${uid}-menu`
  const triggerId = `${uid}-trigger`
  const [open, setOpen] = useState(defaultOpen)
  // Drawn fading out for LEAVE_MS after it closes.
  const [closing, setClosing] = useState(false)
  const leaveTimer = useRef(0)
  useEffect(() => () => clearTimeout(leaveTimer.current), [])
  // Which item to focus once the popup renders: 'first' | 'last' | null.
  const [pendingFocus, setPendingFocus] = useState(null)
  const wrapRef = useRef(null)
  const triggerRef = useRef(null)
  const itemRefs = useRef([])
  const menuRef = useRef(null)
  // How far the popup slides back inside the viewport (px; 0 when it fits).
  const [shift, setShift] = useState(0)
  useIsoLayoutEffect(() => {
    if (!open) {
      if (!closing) setShift(0)
      return
    }
    const el = menuRef.current
    if (!el || typeof document === 'undefined') return
    const r = el.getBoundingClientRect()
    const vw = document.documentElement.clientWidth || window.innerWidth
    const EDGE = 8
    let dx = 0
    if (r.left < EDGE) dx = EDGE - r.left
    else if (r.right > vw - EDGE) dx = vw - EDGE - r.right
    setShift(Math.round(dx))
  }, [open, closing])

  const enabled = items.map((it, i) => (it.disabled ? -1 : i)).filter((i) => i >= 0)

  function focusItem(i) {
    itemRefs.current[i]?.focus()
  }

  useEffect(() => {
    if (!open || !pendingFocus) return
    focusItem(pendingFocus === 'last' ? enabled[enabled.length - 1] : enabled[0])
    setPendingFocus(null)
  })

  // A press outside closes it (focus stays where the press put it).
  useEffect(() => {
    if (!open) return
    function onPointerDown(e) {
      if (!wrapRef.current?.contains(e.target)) hide()
    }
    document.addEventListener('pointerdown', onPointerDown, true)
    return () => document.removeEventListener('pointerdown', onPointerDown, true)
  }, [open])

  function openWith(which) {
    clearTimeout(leaveTimer.current)
    setClosing(false)
    setOpen(true)
    setPendingFocus(which)
  }

  // Closed now; drawn fading out for LEAVE_MS more.
  function hide() {
    setOpen(false)
    setClosing(true)
    clearTimeout(leaveTimer.current)
    leaveTimer.current = setTimeout(() => setClosing(false), LEAVE_MS)
  }

  function close({ restore = true } = {}) {
    hide()
    if (restore) triggerRef.current?.focus()
  }

  // Enter and Space reach onClick as a click (which opens on the first item).
  function onTriggerKeyDown(e) {
    if (e.key === 'ArrowDown') {
      e.preventDefault()
      openWith('first')
    } else if (e.key === 'ArrowUp') {
      e.preventDefault()
      openWith('last')
    }
  }

  function onMenuKeyDown(e) {
    const current = itemRefs.current.indexOf(document.activeElement)
    const pos = enabled.indexOf(current)
    let next = null
    if (e.key === 'ArrowDown') next = enabled[(pos + 1) % enabled.length]
    else if (e.key === 'ArrowUp') next = enabled[(pos - 1 + enabled.length) % enabled.length]
    else if (e.key === 'Home') next = enabled[0]
    else if (e.key === 'End') next = enabled[enabled.length - 1]
    else if (e.key === 'Escape') {
      e.preventDefault()
      e.stopPropagation()
      close()
      return
    } else if (e.key === 'Tab') {
      close({ restore: false })
      return
    } else if (e.key.length === 1 && /\S/.test(e.key)) {
      const ch = e.key.toLowerCase()
      const order = [...enabled.slice(pos + 1), ...enabled.slice(0, pos + 1)]
      next = order.find((i) => String(items[i].label).toLowerCase().startsWith(ch)) ?? null
      if (next === null) return
    } else return
    e.preventDefault()
    focusItem(next)
  }

  function choose(item) {
    if (item.disabled) return
    close()
    item.onSelect?.()
  }

  return (
    <div ref={wrapRef} className={cx(s.wrap, className)}>
      <IconButton
        ref={triggerRef}
        id={triggerId}
        variant={variant}
        label={label}
        icon={icon || <Icons.dots size={22} />}
        aria-haspopup="menu"
        aria-expanded={open}
        aria-controls={open ? menuId : undefined}
        aria-describedby={describedBy}
        onClick={() => (open ? close() : openWith('first'))}
        onKeyDown={onTriggerKeyDown}
      />
      {(open || closing) && (
        <ul
          ref={menuRef}
          id={menuId}
          data-closing={open ? undefined : ''}
          inert={open ? undefined : ''}
          aria-hidden={open ? undefined : 'true'}
          role="menu"
          aria-labelledby={triggerId}
          className={cx(s.menu, align === 'start' ? s.start : s.end, placement === 'above' ? s.above : s.below)}
          style={shift ? { translate: `${shift}px 0` } : undefined}
          onKeyDown={onMenuKeyDown}
        >
          {items.map((item, i) => (
            <li key={item.label} role="none" className={cx(item.separated && s.separated)}>
              <button
                ref={(el) => {
                  itemRefs.current[i] = el
                }}
                type="button"
                role="menuitem"
                tabIndex={-1}
                aria-disabled={item.disabled || undefined}
                className={s.item}
                onClick={() => choose(item)}
              >
                {item.icon && (
                  <span className={s.icon} aria-hidden="true">
                    {item.icon}
                  </span>
                )}
                <span>{item.label}</span>
              </button>
            </li>
          ))}
        </ul>
      )}
    </div>
  )
}
