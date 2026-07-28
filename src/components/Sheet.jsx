import GrainSheet from './grain/Sheet.jsx'

// Sheet — now a thin adapter over the GRAIN primitive (`grain/Sheet.jsx`), kept
// at this path with the same prop signature so the 25+ call sites across the app
// are unchanged: { open, onClose, title, header, children, footer,
// scrollResetKey, headerActions } — plus Grain's optional `size`.
//
// Everything load-bearing lives in the primitive: the shared scrim owned by
// Layout, the ref-counted body-ONLY scroll lock (locking <html> flips iOS into
// its shorter layout-viewport regime and shoves the sticky dock into the safe
// area), drag-to-dismiss by the grab zone, focus-in on open / restore on close,
// aria-labelledby, and scrollResetKey → body scrollTop 0. What it loses is the
// glass: no blur, no radius, no shadow — paper and one hairline.
export default function Sheet(props) {
  return <GrainSheet {...props} />
}
