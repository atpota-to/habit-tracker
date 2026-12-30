// Toast: the visual toast (spec 5, 10.5; not drawn). Ink on the page's
// surface with a hairline and a soft shadow; an optional action ("Undo");
// an error says so with an icon and plain words, never red text. Timing and
// the queue belong to state/toastStore.js; this only draws one.
//
//   <ToastRegion>
//     {toasts.map((t) => (
//       <Toast key={t.id} action={t.undo && { label: 'Undo', onClick: t.undo }}
//         onDismiss={() => dismiss(t.id)}>{t.message}</Toast>
//     ))}
//   </ToastRegion>
//
// ToastRegion is the live region (role="status", polite; urgent for
// errors that need to interrupt). Keep it mounted, even when empty, so new
// toasts are announced. It renders straight into <body> (marked
// data-toast-region, which an open Sheet or Dialog leaves out of its inert
// sweep, so a toast stays live over a sheet). It sits above the tab bar on a
// phone (at the top while a sheet is open, so it never covers the sheet's
// last lines, or while the check-in's card is up, so it never covers Log)
// and at the bottom right on desktop (narrowed to the band beside the
// centred dialog while one is open; at the top right beside the check-in's
// card); inline draws it in place.
//
// On a phone a toast is as wide as its words (a short confirmation is a
// small thing, and covers less of the list under it); a long one fills the
// row and wraps. One with a close button can be pushed away with a touch
// (app/effects/Toaster.jsx: data-dragging while a finger has it, --away-x
// and --away-y the way it then leaves).
//
// Toast props: children (the message), tone 'default' | 'error', icon
// (overrides the error icon), action { label, onClick }, onDismiss
// (shows a close button, dismissLabel names it); anything else (onFocus,
// onPointerEnter, data-*) goes to the toast's root, where the Toaster holds
// its timer while focus or the pointer is inside. A toast with no onDismiss
// stands for a state and stays while it holds (data-stays): during a
// check-in on a phone those come first in the region, and the card moves
// down under them (--toast-hold, app/effects/Toaster.jsx).
//
// ToastRegion's label is "Messages" (the bell and the Notifications page
// already use "Notifications").
import { forwardRef } from 'react'
import { createPortal } from 'react-dom'
import IconButton from './IconButton.jsx'
import { Icons } from './icons.jsx'
import s from './Toast.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

const Toast = forwardRef(function Toast({ tone = 'default', icon, action, onDismiss, dismissLabel = 'Dismiss', className, children, ...rest }, ref) {
  const lead = icon ?? (tone === 'error' ? <Icons.alert size={20} /> : null)
  return (
    <div ref={ref} {...rest} className={cx(s.toast, tone === 'error' && s.error, className)} data-stays={onDismiss ? undefined : ''}>
      {lead && (
        <span className={s.icon} aria-hidden="true">
          {lead}
        </span>
      )}
      <p className={s.message}>
        {tone === 'error' && <span className="sr">Error: </span>}
        {children}
      </p>
      {action && (
        <button type="button" className={s.action} onClick={action.onClick}>
          {action.label}
        </button>
      )}
      {onDismiss && <IconButton variant="bare" label={dismissLabel} icon={<Icons.close size={18} />} onClick={onDismiss} className={s.dismiss} />}
    </div>
  )
})

export default Toast

export function ToastRegion({ urgent = false, inline = false, label = 'Messages', className, children }) {
  const region = (
    <div
      role={urgent ? 'alert' : 'status'}
      aria-live={urgent ? 'assertive' : 'polite'}
      aria-label={label}
      data-toast-region={inline ? undefined : ''}
      className={cx(s.region, inline && s.inline, className)}
    >
      {children}
    </div>
  )
  if (inline || typeof document === 'undefined') return region
  return createPortal(region, document.body)
}
