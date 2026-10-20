// DD5's last rail card, "You follow them on Bluesky": people you follow on
// Bluesky who use this app and whom you don't follow here yet, each with
// what they track ("Tracks climbing, sleep") and Follow (hooks/
// useFriendsBluesky). Hidden while there is nobody to show: the AppView
// dark, your follows unread, or none of them here yet (never a guess).
import { Link } from 'react-router-dom'
import { Avatar, Card, List, ListRow } from '../../ui'
import { profilePath } from '../../app/nav.js'
import { useFriendsBluesky } from '../../hooks/useFriendsBluesky.js'
import FollowButton from '../profile/FollowButton.jsx'
import s from './Friends.module.css'

export default function BlueskyCard() {
  const { people } = useFriendsBluesky()
  if (!people.length) return null
  return (
    <Card title="You follow them on Bluesky" pad="list">
      <List label="People you follow on Bluesky">
        {people.map((p) => {
          const name = p.displayName || (p.handle ? `@${p.handle}` : 'An account')
          return (
            <ListRow
              key={p.did}
              title={name}
              subtitle={p.line}
              leading={<Avatar name={p.displayName || p.handle || ''} src={p.avatar || undefined} size={36} />}
              href={profilePath(p.did)}
              linkAs={Link}
              chevron={false}
              className={s.railRow}
              trailing={<FollowButton did={p.did} name={name} size="sm" variant="secondary" />}
            />
          )
        })}
      </List>
    </Card>
  )
}
