// FocusLayout: the layout for flows (the check-in, New tracker, first run):
// no sidebar and no tabs (spec §4.2 "Focus mode"). The route renders its
// screen through <Outlet/>; the gate passes first run as children.
//
// A flow screen renders FocusScreen, which is its <main id="main"> with the
// FocusBar on top: the way out (Leave or Cancel; Esc), progress or the title,
// and the step count.
//
//   <FocusScreen name="create" title="New tracker" step="1 of 4"
//     exit={{ label: 'Cancel', onClick: cancel }}>
//     <h1>…</h1> …
//   </FocusScreen>
//
// `surface="checkin"` is the check-in's page (the one dark surface in light,
// the raised one in dark; the browser's theme-color follows it while it is
// up); `light` is every other flow.
//
// Flows are where most writes happen, so the sync status (offline, "3
// changes to sync"; spec §10.5) sits on its own line under the FocusBar, at
// both sizes: there is no sidebar or page header here to carry it.
//
// The tab's title follows the screen's h1, as in the shell
// (useHeadingTitle); a flow whose h1 doesn't say where you are (a check-in
// card's question) names itself with useDocumentTitle.
import { Link, Outlet } from 'react-router-dom'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { useHeadingTitle } from '../hooks/useDocumentTitle.js'
import { FocusBar } from '../ui'
import useIsoLayoutEffect from '../ui/useIsoLayoutEffect.js'
import { useShortcuts } from './keyboard.js'
import { setChromeColor } from './theme.js'
import SkipLink from './SkipLink.jsx'
import SyncStatus from './SyncStatus.jsx'
import { useRouteFocus } from './useRouteFocus.js'
import s from './FocusLayout.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

export default function FocusLayout({ children }) {
  useRouteFocus()
  useHeadingTitle()
  return (
    <div className={s.layout} data-shell="app" data-layout="focus">
      <SkipLink />
      {children ?? <Outlet />}
    </div>
  )
}

export function FocusScreen({
  name,
  surface = 'light',
  exit,
  title,
  step,
  progress,
  context,
  labelledBy,
  label,
  className,
  bodyClassName,
  children,
}) {
  const isMobile = useIsMobile()
  const layout = isMobile ? 'phone' : 'desktop'
  const checkin = surface === 'checkin'
  // Esc is the way out (it is not a character key, so it works with the
  // shortcuts setting off; never while typing or with a sheet open).
  useShortcuts({ Escape: exit?.onClick ? () => exit.onClick() : undefined })
  // The browser chrome matches the check-in's dark page, not --page.
  useIsoLayoutEffect(() => {
    if (!checkin) return undefined
    setChromeColor('--checkin-page')
    return () => setChromeColor(null)
  }, [checkin])
  const deskExit = exit && !isMobile && exit.kbd === undefined ? { ...exit, kbd: 'Esc' } : exit
  return (
    <main
      id="main"
      data-screen={name}
      tabIndex={-1}
      aria-labelledby={labelledBy}
      aria-label={labelledBy ? undefined : label}
      className={cx(s.screen, checkin ? s.checkin : s.light, className)}
      data-surface={checkin ? 'dark' : undefined}
    >
      <FocusBar
        surface={checkin ? 'checkin' : 'light'}
        layout={layout}
        exit={deskExit}
        title={title}
        step={step}
        progress={progress}
        context={context}
        linkAs={Link}
      />
      <div className={s.sync}>
        <SyncStatus layout="phone" surface={checkin ? 'checkin' : undefined} />
      </div>
      <div className={cx(s.body, bodyClassName)}>{children}</div>
    </main>
  )
}
