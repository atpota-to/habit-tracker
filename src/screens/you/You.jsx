// You (placeholder; P5.5 builds it): your profile, level and badges, and the
// settings rows. Wired already: the rows to the pages under You, and sign
// out (which resets the stores and reloads, hooks/useAuth.js).
import { useState } from 'react'
import { Link } from 'react-router-dom'
import { useAuth } from '../../hooks/useAuth.js'
import { useTrackers } from '../../state/trackerStore.js'
import { unreadCount, useNotifications } from '../../state/notificationStore.js'
import { effectiveProfile } from '../../utils/profile.js'
import { Button, List, ListRow } from '../../ui'
import { CHECKINS_PATH, SETTINGS_PATH } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'
import s from '../Screens.module.css'

export default function You() {
  const { session, logout } = useAuth()
  const { profile, checkins } = useTrackers()
  const { items, lastSeen } = useNotifications()
  const [leaving, setLeaving] = useState(false)
  const p = effectiveProfile(profile?.value, session)
  const unread = unreadCount(items, lastSeen)
  const count = (checkins?.value?.checkins || []).length

  const signOut = async () => {
    setLeaving(true)
    const res = await logout()
    if (!res?.ok) setLeaving(false)
  }

  return (
    <Placeholder
      name="you"
      title={p.displayName || 'You'}
      kicker={p.handle ? `@${p.handle}` : undefined}
      plan="P5.5"
      what="You: your profile, level, badges and settings"
    >
      <List label="You">
        <ListRow title="Check-ins" value={String(count)} href={CHECKINS_PATH} linkAs={Link} />
        <ListRow title="Notifications" value={unread ? `${unread} new` : undefined} href="/notifications" linkAs={Link} />
        <ListRow title="Achievements" href="/achievements" linkAs={Link} />
        <ListRow title="Leaderboard" href="/leaderboard" linkAs={Link} />
        <ListRow title="Edit profile" href="/profile/edit" linkAs={Link} />
        <ListRow title="Settings" href={SETTINGS_PATH} linkAs={Link} />
      </List>
      <div className={s.row}>
        <Button variant="secondary" size="sm" busy={leaving} busyLabel="Signing out" onClick={signOut}>
          Sign out
        </Button>
      </div>
    </Placeholder>
  )
}
