// PublicLayout: the frame of a public page signed out (P6.19, D-22): a
// profile, a tracker, a challenge or a check-in opened from a shared link by
// someone who isn't signed in (nav.js#publicPageOf). Shell draws it instead
// of the app's chrome once the session has resolved and nobody is signed in.
// Everything on the page is already public on the network, read from the
// owner's PDS and the AppView; nothing here writes.
//
// No sidebar, tab bar, running clock, sync status, account or shortcuts
// (Shell's N and / are the app's): the skip link, focus on <main> after a
// route change (useRouteFocus), the tab's title from the screen's h1 until
// the page names itself (useHeadingTitle; the public pages call
// useDocumentTitle, which wins), and the one bar with the way in
// (PublicBar), drawn twice as Shell draws the running clock: a banner
// before the page on desktop, the foot after it on a phone, CSS showing the
// one for the width (the other is display:none, out of the accessibility
// tree). The route's screen brings its own <main id="main">, and the bar
// holds no h1 and no <main>. `wayIn={false}` leaves the bar out: a legal page
// opened while an account is being deleted (app/gate.js#phaseHolds), where
// neither of its buttons would lead anywhere. `data-shell="public"` marks it for the preview
// harness (never "signin", which is the sign-in page).
import { useState } from 'react'
import { Outlet } from 'react-router-dom'
import SkipLink from './SkipLink.jsx'
import PublicBar from './PublicBar.jsx'
import { useRouteFocus } from './useRouteFocus.js'
import { useHeadingTitle } from '../hooks/useDocumentTitle.js'
import { getPendingInvite } from '../services/referralService.js'
import s from './PublicLayout.module.css'

export default function PublicLayout({ children, wayIn = true }) {
  useRouteFocus()
  useHeadingTitle()
  // The foot is taller by the line that says who invited you (D-78).
  const [invited] = useState(() => wayIn && !!getPendingInvite())
  return (
    <div className={invited ? `${s.layout} ${s.hasInvite}` : s.layout} data-shell="public">
      <SkipLink />
      {wayIn && <PublicBar place="top" />}
      <div className={s.content}>{children ?? <Outlet />}</div>
      {wayIn && <PublicBar place="foot" />}
    </div>
  )
}
