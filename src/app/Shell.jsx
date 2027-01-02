// Shell: the layout of the four places (spec §4; architecture.md). Under
// 1000px a fixed TabBar at the bottom, the plus in its middle opening the
// sheet to log or start something (D-76); from 1000px the Sidebar (brand, the
// four places, New tracker with N, the next check-in on pages other than
// Home, Support the app for someone who isn't a supporter, your account and
// the sync status). Which one shows is CSS, so the
// first paint is right at either size. The running clock sits at the top of
// the content column. The screen itself (its <main id="main">) comes from
// the route, through <Outlet/>.
//
// The shell also owns: the skip link, focus on <main> after a route change
// (useRouteFocus; ScrollRestoration in the root does the scrolling), the
// tab's title from the screen's h1 (useHeadingTitle; FocusLayout and
// PublicLayout run the same), and the app-wide shortcuts (app/keyboard.js;
// D-49): ⌘K or Ctrl K opens Search and commands, as the sidebar's Search
// does; / focuses the page's own search, or opens it where the page has
// none; N new tracker; L log something; G then a letter goes to a place;
// ? lists them all. The place you are in is aria-current="page" in
// the tab bar and the sidebar on its own page, "true" on its sub-pages
// (Settings under You).
//
// `booting` draws the same chrome around a loading screen while the session
// or the first load resolves, so a returning user never sees a bare splash.
// With `tabs={false}` (gate.js#bootChrome's 'side': first run may be what
// comes next) the tab bar isn't drawn, so no tabs show before first run; the
// sidebar still is from 1000px, so the page doesn't move when the app lands.
//
// Signed out (the session resolved, nobody signed in, not booting) the routes
// under it are the public pages (P6.19: gate.js#signedOutView), and Shell
// draws PublicLayout instead: no places, no account, no shortcuts, one bar
// with the way in. The app's chrome is AppShell, so each layout keeps its
// own hooks in order. The same frame, without its bar, is a legal page's
// while an account is being deleted (`HELD`, the root outlet's context then:
// AppRoot).
import { useState } from 'react'
import { Link, Outlet, useLocation, useOutletContext } from 'react-router-dom'
import { useAuth } from '../hooks/useAuth.js'
import { useSignedOut } from '../hooks/useSignedOut.js'
import { useAvatarUrl } from '../hooks/useAvatarUrl.js'
import { useNextCheckin } from '../hooks/useNextCheckin.js'
import { useSupportPlaces } from '../hooks/useSupportPitch.js'
import { useClock, useTrackers } from '../state/trackerStore.js'
import { unreadCount, useNotifications } from '../state/notificationStore.js'
import { useCheckinDevice } from '../state/checkinDevice.js'
import { effectiveProfile } from '../utils/profile.js'
import { DESTINATIONS, Sidebar, TabBar } from '../ui'
import { focusSearch, useShortcuts } from './keyboard.js'
import { NEW_TRACKER_PATH, YOU_PATH, goBindings, openCreate, placeOf } from './nav.js'
import { openAddSheet, openInvite, openLogSheet, openPalette, openShortcuts, openSupport } from './overlays.js'
import { PALETTE_BUTTON, isApplePlatform, paletteKeys } from '../utils/shortcuts.js'
import RunningClock from './RunningClock.jsx'
import SyncStatus from './SyncStatus.jsx'
import SkipLink from './SkipLink.jsx'
import BootScreen from './BootScreen.jsx'
import PublicLayout from './PublicLayout.jsx'
import { useRouteFocus } from './useRouteFocus.js'
import { useHeadingTitle } from '../hooks/useDocumentTitle.js'
import { APP_NAME, APP_STAGE } from '../constants/app.js'
import s from './Shell.module.css'

function useAccount() {
  const { session } = useAuth()
  const { profile } = useTrackers()
  const p = effectiveProfile(profile?.value, session)
  const avatar = useAvatarUrl(session?.did, p.avatarBlob, p.bskyAvatarUrl)
  if (!session) return null
  return {
    name: p.displayName || p.handle || 'You',
    handle: p.handle ? `@${p.handle}` : '',
    avatarSrc: avatar || undefined,
    href: YOU_PATH,
  }
}

// The tab bar's plus. Its sheet and the rest of its words load with it
// (screens/add/, utils/addSheet.js, which check-shell holds to this).
const ADD_LABEL = 'Log or start something'

// G then a letter: the places (utils/shortcuts.js#GO_KEYS).
const GO = goBindings()

/** The root outlet's context while the account is held still (gate.js#phaseHolds). */
export const HELD = Object.freeze({ held: true })

export default function Shell({ booting = false, tabs = true, children }) {
  const signedOut = useSignedOut()
  const outlet = useOutletContext()
  if (outlet?.held && !booting) return <PublicLayout wayIn={false}>{children}</PublicLayout>
  if (signedOut && !booting) return <PublicLayout>{children}</PublicLayout>
  return (
    <AppShell booting={booting} tabs={tabs || !booting}>
      {children}
    </AppShell>
  )
}

function AppShell({ booting, tabs, children }) {
  const location = useLocation()
  const { pathname } = location
  const { session } = useAuth()
  const { running } = useClock()
  const { items, lastSeen } = useNotifications()
  const { keyboardShortcuts } = useCheckinDevice()
  const next = useNextCheckin()
  const account = useAccount()
  // Support the app, for someone who isn't a supporter (D-47): the sidebar's link, as the card on You.
  const offerSupport = useSupportPlaces().card
  // The place the page is shown in: its address's, or the page that opened it
  // for a page under You (Notifications from Home's bell stays in Home).
  const current = placeOf(location, { did: session?.did, handle: session?.handle })
  const unread = booting ? 0 : unreadCount(items, lastSeen)

  useRouteFocus()
  useHeadingTitle()
  const [apple] = useState(() => isApplePlatform())
  useShortcuts(
    {
      'Mod+k': () => void openPalette(),
      // The page's own search where it has one, else everything.
      '/': () => focusSearch() || void openPalette(),
      n: () => openCreate(),
      l: () => void openLogSheet(),
      g: GO,
      '?': () => void openShortcuts(),
    },
    { enabled: !booting },
  )

  const items4 = DESTINATIONS.map((d) =>
    d.id === 'you' && unread > 0
      ? { ...d, badge: unread, badgeLabel: `${unread} new ${unread === 1 ? 'notification' : 'notifications'}` }
      : d,
  )
  // On the place's own page its link is the page; anywhere under it, the place.
  const here = `/${pathname.replace(/^\/+|\/+$/g, '')}`
  const currentHref = items4.find((d) => d.id === current)?.href
  const currentSub = currentHref != null && currentHref !== here
  const checkin =
    !booting && pathname !== '/' && next
      ? { name: next.name, text: next.text, startLabel: 'Start', href: next.href, ariaLabel: `${next.text}, Start ${next.name}` }
      : undefined

  return (
    <div className={s.shell} data-shell="app" data-tabs={tabs ? undefined : 'off'}>
      <SkipLink />
      <div className={s.side}>
        <Sidebar
          as="aside"
          label="App"
          appName={APP_NAME}
          stage={APP_STAGE}
          items={items4}
          current={current}
          currentSub={currentSub}
          linkAs={Link}
          search={booting ? undefined : { label: PALETTE_BUTTON, onClick: () => openPalette(), kbd: paletteKeys(apple), keys: apple ? 'Meta+K' : 'Control+K' }}
          newTracker={{ label: 'New tracker', href: NEW_TRACKER_PATH, kbd: keyboardShortcuts ? 'N' : null }}
          checkin={checkin}
          invite={booting ? undefined : { label: 'Invite friends', onClick: () => openInvite(), dialog: true }}
          support={!booting && offerSupport ? { label: 'Support the app', onClick: () => openSupport(), dialog: true } : undefined}
          account={account || undefined}
          sync={<SyncStatus layout="sidebar" />}
        />
      </div>
      <div className={s.column}>
        {/* The running clock: drawn at the top (desktop; a page with its own
            foot) or at the bottom over the tab bar; the one in the DOM where it
            is drawn shows, so the tab order follows the page (RunningClock). */}
        {!booting && <RunningClock place="top" />}
        <div className={s.content} data-clock={running && !booting ? '' : undefined}>
          {booting ? <BootScreen /> : (children ?? <Outlet />)}
        </div>
        {!booting && <RunningClock place="bottom" />}
      </div>
      {tabs && (
        <div className={s.tabs}>
          <TabBar
            items={items4}
            current={current}
            currentSub={currentSub}
            linkAs={Link}
            action={{ label: ADD_LABEL, onClick: booting ? undefined : () => openAddSheet() }}
            fixed
          />
        </div>
      )}
    </div>
  )
}
