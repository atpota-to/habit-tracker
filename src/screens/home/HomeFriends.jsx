// Friends on Home: the phone strip ("3 people checked in today", D1) and the
// desktop rail card ("Friends today", DD1). Both read the Following feed from
// the AppView (hooks/useHomeFriends), today only, and say honestly when there
// is nothing to read yet (utils/homeModel.js#friendsQuiet): the AppView not
// set up or not live yet, nobody followed, offline, nobody today.
import { Link } from 'react-router-dom'
import { Avatar, AvatarStack, Card, List, ListRow, Loading, SkeletonRow } from '../../ui'
import { FRIENDS_PATH, profilePath } from '../../app/nav.js'
import { friendsCountText, friendsQuiet } from '../../utils/homeModel.js'
import s from './Home.module.css'

/** The phone strip under the day (D1): faces, a count, to Friends. */
export function FriendsStrip({ className, ...friends }) {
  const { people } = friends
  const quiet = friendsQuiet(friends)
  if (quiet === null) return null
  if (quiet) {
    return <ListRow as="div" variant="card" className={[s.strip, className].filter(Boolean).join(' ')} title={quiet} href={FRIENDS_PATH} linkAs={Link} />
  }
  return (
    <ListRow
      as="div"
      variant="card"
      className={[s.strip, className].filter(Boolean).join(' ')}
      title={friendsCountText(people.length)}
      leading={<AvatarStack names={people.map((p) => p.name)} size={32} />}
      href={FRIENDS_PATH}
      linkAs={Link}
    />
  )
}

/** The desktop rail card (DD1): who logged what today, latest first. */
export function FriendsCard(friends) {
  const { people } = friends
  const quiet = friendsQuiet(friends)
  return (
    <Card title="Friends today" pad="list" action={{ label: 'See all', href: FRIENDS_PATH, linkAs: Link }}>
      {quiet === null && (
        <Loading label="Loading friends">
          <SkeletonRow />
          <SkeletonRow />
        </Loading>
      )}
      {quiet && <p className={s.quiet}>{quiet}</p>}
      {quiet === '' && (
        <List>
          {people.slice(0, 5).map((p) => (
            <ListRow
              key={p.did}
              title={p.name}
              subtitle={p.what ? <span className={s.oneLine}>{p.what}</span> : undefined}
              value={p.time}
              leading={<Avatar name={p.name} src={p.avatar || undefined} size={36} />}
              href={profilePath(p.did)}
              linkAs={Link}
              chevron={false}
              className={s.friendRow}
            />
          ))}
        </List>
      )}
    </Card>
  )
}
