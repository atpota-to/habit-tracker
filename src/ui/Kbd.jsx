// A key hint ("N", "/", "Esc", "Enter"). Spec 5, Kbd; DD3, DD4.
//
//   <Kbd>N</Kbd>
//
// Always aria-hidden: the shortcut is a convenience, never the only way, and
// the control it sits in already has its name. data-kbd hides it on touch-only
// devices ((hover: none) and (pointer: coarse), base.css). Colours come from
// --kbd-bg, --kbd-edge and --kbd-ink, which [data-surface="dark"] re-points,
// so a hint on the check-in or on an ink button needs no prop.
//
//   <Kbd always>G</Kbd>
//
// `always` keeps it on a touch-only device too: for a list whose content is
// the keys (the shortcuts sheet, D-49), where the caller says each row's
// keys in words for a reader, since the key stays aria-hidden.
import s from './Kbd.module.css'

export default function Kbd({ children, className, always = false }) {
  return (
    <kbd aria-hidden="true" data-kbd={always ? undefined : ''} className={className ? `${s.kbd} ${className}` : s.kbd}>
      {children}
    </kbd>
  )
}
