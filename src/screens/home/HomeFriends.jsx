// Friends on Home: the phone strip ("3 people checked in today", D1, with
// their pictures and under it their names) and the
// desktop rail card ("Friends today", DD1). Both read the Following feed from
// the AppView (hooks/useHomeFriends), today only, and say honestly when there
// is nothing to read yet (utils/homeModel.js#friendsQuiet): the AppView not
// set up or not live yet, nobody followed, offline, nobody today, or a read
// that didn't come back (ink with the alert icon, spec 10.5; the card offers
// Try again, the strip leads to Friends).
import { useEffect, useId, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { Avatar, AvatarStack, Button, Card, Icons, List, ListRow, Loading, SkeletonRow } from '../../ui'
import { FRIENDS_PATH, profilePath } from '../../app/nav.js'
import { FRIENDS_FAILED, friendsCountText, friendsNames, friendsQuiet } from '../../utils/homeModel.js'
import s from './Home.module.css'

/** The phone strip under the day (D1): faces, a count, who they are, to Friends. */
export function FriendsStrip({ className, ...friends }) {
  const { people } = friends
  const quiet = friendsQuiet(friends)
  if (quiet === null) return null
  if (quiet) {
    const title =
      quiet === FRIENDS_FAILED ? (
        <span className={s.failedWords}>
          <Icons.alert size={16} />
          {quiet}
        </span>
      ) : (
        quiet
      )
    return <ListRow as="div" variant="card" className={[s.strip, className].filter(Boolean).join(' ')} title={title} href={FRIENDS_PATH} linkAs={Link} />
  }
  return (
    <ListRow
      as="div"
      variant="card"
      className={[s.strip, className].filter(Boolean).join(' ')}
      title={friendsCountText(people.length)}
      subtitle={<span className={s.oneLine}>{friendsNames(people)}</span>}
      leading={<AvatarStack names={people.map((p) => p.name)} srcs={people.map((p) => p.avatar)} size={32} />}
      href={FRIENDS_PATH}
      linkAs={Link}
    />
  )
}

/** The desktop rail card (DD1): who logged what today, latest first. */
export function FriendsCard(friends) {
  const { people } = friends
  const quiet = friendsQuiet(friends)
  const headingId = useId()
  // Try again keeps its line (the button busy) while the read runs again, so
  // focus stays on it, and on it again if that read fails too. One that
  // comes back takes the line away: focus goes to the first person, else to
  // See all, rather than falling to the page (spec §8).
  const [retrying, setRetrying] = useState(false)
  if (retrying && !friends.loading) setRetrying(false)
  const failed = quiet === FRIENDS_FAILED || (retrying && quiet === null)
  const wasRetrying = useRef(false)
  useEffect(() => {
    if (retrying) {
      wasRetrying.current = true
      return
    }
    if (!wasRetrying.current) return
    wasRetrying.current = false
    const at = document.activeElement
    if (failed || (at && at !== document.body)) return
    const card = document.getElementById(headingId)?.closest('section')
    ;(card?.querySelector('ul a') || card?.querySelector('a'))?.focus({ preventScroll: true })
  }, [retrying, failed, headingId])
  return (
    <Card id={headingId} title="Friends today" pad="list" action={{ label: 'See all', href: FRIENDS_PATH, linkAs: Link }}>
      {quiet === null && !failed && (
        <Loading label="Loading friends">
          <SkeletonRow />
          <SkeletonRow />
        </Loading>
      )}
      {failed ? (
        <div className={`${s.readError} ${s.inList}`}>
          <p>
            <Icons.alert size={16} />
            {FRIENDS_FAILED}
          </p>
          <Button
            variant="text"
            size="sm"
            busy={retrying}
            busyLabel="Loading"
            onClick={() => {
              setRetrying(true)
              friends.retry?.()
            }}
          >
            Try again
          </Button>
        </div>
      ) : (
        quiet && <p className={s.quiet}>{quiet}</p>
      )}
      {quiet === '' && (
        <List>
          {people.slice(0, 5).map((p) => (
            <ListRow
              key={p.did}
              title={p.name}
              subtitle={p.what ? <span className={s.oneLine}>{p.what}</span> : undefined}
              value={p.time || undefined}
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
