// OverlayHost: draws the app-wide overlays (app/overlays.js) and registers
// the Bluesky composer hand-off with state/uiStore.js. Mounted once at the
// root, above the gate (data-map §5.2, fix 1), so the store's first-share
// preview has somewhere to go on every screen.
//
// A held overlay (one that arrived during the check-in, or over another
// overlay) opens at the first moment nothing holds it: holdsCompose decides,
// on every route change and every overlay change.
//
// Signed out (a public page, P6.19) the kinds that need an account (the
// composer posts, the log sheet and the plus's log, a report is sent as you, an import
// writes workouts, Accounts switches, the library sheet keeps a book or a
// film, support is yours, an invite is, a copy is made in your repo, Search and commands
// lists your account, an area or a board is made in it:
// overlays.js#OVERLAY_NEEDS_ACCOUNT) never open: one asked for is closed at once, before it draws, so a stray control
// can't put a sheet over a page that writes nothing.
import { Component, Suspense, lazy, useEffect, useState } from 'react'
import { useLocation } from 'react-router-dom'
import { useSignedOut } from '../hooks/useSignedOut.js'
import { setBskyComposeHandler, setLeaveHandler } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { OVERLAY_NEEDS_ACCOUNT, closeOverlay, composeHandler, getOverlays, holdsCompose, leaveHandler, releaseHeld, useOverlays } from './overlays.js'
import { boardPath, go } from './nav.js'
import { S } from './screens.jsx'
import Composer from './Composer.jsx'
import LeaveSheet from '../screens/accounts/LeaveSheet.jsx'
import { loadChunk } from '../utils/chunkFiles.js'

const LogSheet = lazy(() => loadChunk(() => import('../screens/log/LogSheet.jsx')))
const ReportSheet = lazy(() => loadChunk(() => import('../screens/moderation/ReportSheet.jsx')))
const ModerateSheet = lazy(() => loadChunk(() => import('../screens/moderation/ModerateSheet.jsx')))
const ImportSheet = lazy(() => loadChunk(() => import('../screens/tracker/workout/ImportSheet.jsx')))
const AccountsSheet = lazy(() => loadChunk(() => import('../screens/accounts/AccountsSheet.jsx')))
const LibrarySheet = lazy(() => loadChunk(() => import('../screens/library/LibrarySheet.jsx')))
const SupportSheet = lazy(() => loadChunk(() => import('../screens/settings/SupportSheet.jsx')))
const InviteSheet = lazy(() => loadChunk(() => import('../screens/invite/InviteSheet.jsx')))
const ReferralSheet = lazy(() => loadChunk(() => import('../screens/settings/ReferralSheet.jsx')))
const SupporterSheet = lazy(() => loadChunk(() => import('../screens/you/SupporterSheet.jsx')))
const AppSheet = lazy(() => loadChunk(() => import('../screens/bluesky/AppSheet.jsx')))
const WhoCanSeeSheet = lazy(() => loadChunk(() => import('../screens/shared/WhoCanSeeSheet.jsx')))
const Palette = lazy(() => loadChunk(() => import('../screens/palette/Palette.jsx')))
const ShortcutsSheet = lazy(() => loadChunk(() => import('../screens/palette/ShortcutsSheet.jsx')))
const NewAreaSheet = lazy(() => loadChunk(() => import('../screens/trackers/NewArea.jsx')))
const NewBoardSheet = lazy(() => loadChunk(() => import('../screens/boards/BoardSheets.jsx')).then((m) => ({ default: m.BoardNameSheet })))
const FeedbackSheet = lazy(() => loadChunk(() => import('../screens/feedback/FeedbackSheet.jsx')))

// Long enough for the sheet's exit (--dur-sink, 280ms) before it unmounts.
const EXIT_MS = 320

// A sheet that fails to load (its chunk isn't cached and the device is
// offline) or throws while drawing closes with a toast, rather than taking
// the screen under it to the route's error page.
class OverlayBoundary extends Component {
  state = { failed: false }
  static getDerivedStateFromError() {
    return { failed: true }
  }
  componentDidCatch(error) {
    const offline = typeof navigator !== 'undefined' && navigator.onLine === false
    pushToast(offline ? 'That needs a connection the first time. Try again when you’re back online.' : 'Couldn’t open that. Try again.', 'error', 5000)
    if (import.meta.env?.DEV) console.warn('Overlay failed:', error)
    this.props.onFail()
  }
  render() {
    return this.state.failed ? null : this.props.children
  }
}

// What each overlay kind draws: ({ open, payload, onClose }) => node.
const KINDS = {
  compose: ({ open, payload, onClose }) => <Composer open={open} payload={payload} onClose={onClose} />,
  leave: ({ open, payload, onClose }) => <LeaveSheet open={open} {...payload} onClose={onClose} />,
  who: ({ open, payload, onClose }) => (
    <Suspense fallback={null}>
      <WhoCanSeeSheet open={open} {...payload} onClose={onClose} />
    </Suspense>
  ),
  // Loaded ahead with the places (gate.js#screensAhead), so it is up at once.
  add: ({ open, onClose }) => (
    <Suspense fallback={null}>
      <S.AddSheet open={open} onClose={onClose} />
    </Suspense>
  ),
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
  moderate: ({ open, payload, onClose }) => (
    <Suspense fallback={null}>
      <ModerateSheet open={open} target={payload?.target} choice={payload?.choice} onClose={onClose} />
    </Suspense>
  ),
  import: ({ open, payload, onClose }) => (
    <Suspense fallback={null}>
      <ImportSheet open={open} trackerUri={payload?.trackerUri ?? null} onClose={onClose} />
    </Suspense>
  ),
  accounts: ({ open, payload, onClose }) => (
    <Suspense fallback={null}>
      <AccountsSheet open={open} intent={payload?.intent ?? null} onClose={onClose} />
    </Suspense>
  ),
  support: ({ open, onClose }) => (
    <Suspense fallback={null}>
      <SupportSheet open={open} onClose={onClose} />
    </Suspense>
  ),
  invite: ({ open, payload, onClose }) => (
    <Suspense fallback={null}>
      <InviteSheet open={open} to={payload?.to ?? null} onClose={onClose} />
    </Suspense>
  ),
  referral: ({ open, payload, onClose }) => (
    <Suspense fallback={null}>
      <ReferralSheet open={open} referrer={payload?.referrer ?? null} onClose={() => onClose()} />
    </Suspense>
  ),
  supporter: ({ open, payload, onClose }) => (
    <Suspense fallback={null}>
      <SupporterSheet open={open} name={payload?.name ?? ''} own={!!payload?.own} onClose={onClose} />
    </Suspense>
  ),
  bskyApps: ({ open, payload, onClose }) => (
    <Suspense fallback={null}>
      <AppSheet open={open} target={payload?.target ?? null} onOpened={payload?.onOpened} onClose={onClose} />
    </Suspense>
  ),
  library: ({ open, payload, onClose }) => (
    <Suspense fallback={null}>
      <LibrarySheet open={open} trackerUri={payload?.trackerUri ?? null} uri={payload?.uri ?? null} film={payload?.film ?? null} add={payload?.add ?? null} onClose={onClose} />
    </Suspense>
  ),
  palette: ({ open, payload, onClose }) => (
    <Suspense fallback={null}>
      <Palette open={open} initialQuery={payload?.query || ''} onClose={onClose} />
    </Suspense>
  ),
  shortcuts: ({ open, onClose }) => (
    <Suspense fallback={null}>
      <ShortcutsSheet open={open} onClose={onClose} />
    </Suspense>
  ),
  newArea: ({ open, onClose }) => (
    <Suspense fallback={null}>
      <NewAreaSheet open={open} onClose={onClose} />
    </Suspense>
  ),
  feedback: ({ open, payload, onClose }) => (
    <Suspense fallback={null}>
      <FeedbackSheet open={open} uri={payload?.uri ?? null} onClose={onClose} />
    </Suspense>
  ),
  // The board it makes opens on Trackers (its own Select picks it there).
  newBoard: ({ open, onClose }) => (
    <Suspense fallback={null}>
      <NewBoardSheet open={open} onClose={onClose} onDone={(d) => d?.rkey && go(boardPath(d.rkey))} />
    </Suspense>
  ),
}

const NEEDS_ACCOUNT = new Set(OVERLAY_NEEDS_ACCOUNT)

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
  return (
    <OverlayBoundary onFail={() => closeOverlay(overlay.id)}>
      <Draw open={open} payload={overlay.payload} onClose={() => setOpen(false)} />
    </OverlayBoundary>
  )
}

export default function OverlayHost() {
  const { pathname } = useLocation()
  const overlays = useOverlays()
  const signedOut = useSignedOut()
  const refused = (o) => signedOut && NEEDS_ACCOUNT.has(o.kind)

  useEffect(() => {
    setBskyComposeHandler(composeHandler)
    setLeaveHandler(leaveHandler)
    return () => {
      setBskyComposeHandler(null)
      setLeaveHandler(null)
    }
  }, [])

  useEffect(() => {
    if (overlays.held.length && !holdsCompose(pathname, getOverlays())) releaseHeld()
  }, [pathname, overlays])

  // Signed out, one that needs an account leaves the store at once (held ones
  // are released into it first), so it never holds anything else back.
  useEffect(() => {
    if (!signedOut) return
    for (const o of getOverlays().open) if (NEEDS_ACCOUNT.has(o.kind)) closeOverlay(o.id)
  }, [signedOut, overlays])

  return overlays.open.map((o) => (refused(o) ? null : <Overlay key={o.id} overlay={o} />))
}
