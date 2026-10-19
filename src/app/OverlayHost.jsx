// OverlayHost: draws the app-wide overlays (app/overlays.js) and registers
// the Bluesky composer hand-off with state/uiStore.js. Mounted once at the
// root, above the gate (data-map §5.2, fix 1), so the store's first-share
// preview has somewhere to go on every screen.
//
// A held overlay (one that arrived during the check-in, or over another
// overlay) opens at the first moment nothing holds it: holdsCompose decides,
// on every route change and every overlay change.
import { Suspense, lazy, useEffect, useState } from 'react'
import { useLocation } from 'react-router-dom'
import { setBskyComposeHandler } from '../state/uiStore.js'
import { closeOverlay, composeHandler, getOverlays, holdsCompose, releaseHeld, useOverlays } from './overlays.js'
import ComposePreview from './ComposePreview.jsx'

const LogSheet = lazy(() => import('../screens/log/LogSheet.jsx'))
const ReportSheet = lazy(() => import('../screens/moderation/ReportSheet.jsx'))

// Long enough for the sheet's exit (--dur-sheet, 240ms) before it unmounts.
const EXIT_MS = 260

// What each overlay kind draws: ({ open, payload, onClose }) => node.
const KINDS = {
  compose: ({ open, payload, onClose }) => <ComposePreview open={open} payload={payload} onClose={onClose} />,
  log: ({ open, payload, onClose }) => (
    <Suspense fallback={null}>
      <LogSheet open={open} {...payload} onClose={onClose} />
    </Suspense>
  ),
  report: ({ open, payload, onClose }) => (
    <Suspense fallback={null}>
      <ReportSheet open={open} target={payload?.target} onClose={onClose} />
    </Suspense>
  ),
}

function Overlay({ overlay }) {
  const [open, setOpen] = useState(true)
  const Draw = KINDS[overlay.kind]
  useEffect(() => {
    // A kind nothing draws must not sit in the store holding everything else back.
    if (!Draw) closeOverlay(overlay.id)
  }, [Draw, overlay.id])
  useEffect(() => {
    if (open) return undefined
    const t = setTimeout(() => closeOverlay(overlay.id), EXIT_MS)
    return () => clearTimeout(t)
  }, [open, overlay.id])
  if (!Draw) return null
  return <Draw open={open} payload={overlay.payload} onClose={() => setOpen(false)} />
}

export default function OverlayHost() {
  const { pathname } = useLocation()
  const overlays = useOverlays()

  useEffect(() => {
    setBskyComposeHandler(composeHandler)
    return () => setBskyComposeHandler(null)
  }, [])

  useEffect(() => {
    if (overlays.held.length && !holdsCompose(pathname, getOverlays())) releaseHeld()
  }, [pathname, overlays])

  return overlays.open.map((o) => <Overlay key={o.id} overlay={o} />)
}
