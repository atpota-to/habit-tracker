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
// phone and at the bottom right on desktop; inline draws it in place.
//
// Toast props: children (the message), tone 'default' | 'error', icon
// (overrides the error icon), action { label, onClick }, onDismiss
// (shows a close button, dismissLabel names it).
import { createPortal } from 'react-dom'
import IconButton from './IconButton.jsx'
import s from './Toast.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

function AlertIcon() {
  return (
    <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" aria-hidden="true" focusable="false">
      <circle cx="12" cy="12" r="8.5" />
      <path d="M12 7.8v4.8M12 16.2h.01" />
    </svg>
  )
}

function CloseIcon() {
  return (
    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" aria-hidden="true" focusable="false">
      <path d="M6 6l12 12M18 6L6 18" />
    </svg>
  )
}

export default function Toast({ tone = 'default', icon, action, onDismiss, dismissLabel = 'Dismiss', className, children }) {
  const lead = icon ?? (tone === 'error' ? <AlertIcon /> : null)
  return (
    <div className={cx(s.toast, tone === 'error' && s.error, className)}>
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
      {onDismiss && <IconButton variant="bare" label={dismissLabel} icon={<CloseIcon />} onClick={onDismiss} className={s.dismiss} />}
    </div>
  )
}

export function ToastRegion({ urgent = false, inline = false, label = 'Notifications', className, children }) {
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
