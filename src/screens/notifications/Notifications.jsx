// Notifications (/notifications; plan P6.11; not drawn, built from rows):
// newest first, grouped by day (Today, Yesterday, then the date), each line
// saying who did what ("Sam Lee replied": their name, as every other screen
// names people, else their handle), a reply's own words under it at body
// weight, then when ("New · 6:50 PM"), and opening it: a profile for a follow
// or an invite that worked, the challenge for an invite or a join, the
// entry's thread for a like or a reply (utils/notifications.js#targetFor,
// utils/youNotifications.js for the words). Avatars are the actors' own
// pictures and initials when Bluesky answers, else neutral initials from the
// handle.
//
// Opening the page reads the list again (not while offline; a read that
// fails keeps what was already loaded, state/notificationStore.js) and, a
// moment later, marks it all seen, so the unread badge on You clears; lines
// that were new when the page opened stay marked New until you leave. Read
// state is per device. Only that first read shows the loading shape: Try
// again keeps the page it has (busy), and coming back online after a read
// that failed reads it again.
//
// They come from the AppView, which is dark until the consumer deploys: with
// no AppView configured the page says the feed is coming online; configured
// but empty, "Nothing yet" says what will show here.
// Groups add rows of their own (an invite, being let in, people waiting to
// join a group you run), which need no AppView and lead to the group's page.
// So do the updates about the app (D-68): the app's mark, "Ethogram posted an
// update", its title, leading to the update; and the community challenges
// (D-81), "Ethogram started a community challenge", leading to the challenge.
// Opening the page asks for both too, before anything is marked seen.
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { Avatar, BrandMark, Button, Empty, Icons, List, ListRow, Loading, Section, SkeletonRow, SubColumn } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { activityPath, challengePath, groupPagePath, profilePath } from '../../app/nav.js'
import { newsItemPath, newsRkey } from '../../utils/news.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useYouBack } from '../../hooks/useYouBack.js'
import { useGroupAvatar } from '../../hooks/useAtGroups.js'
import { useRetryFocus } from '../../hooks/useRetryFocus.js'
import ReadFailed from '../friends/ReadFailed.jsx'
import { markAllRead, refreshNotifications, tsOf, useNotifications } from '../../state/notificationStore.js'
import { useGroupStore } from '../../state/groupStore.js'
import { refreshCommunity } from '../../state/communityStore.js'
import { refreshNews } from '../../state/newsStore.js'
import { useOnline } from '../../state/syncStore.js'
import { supabase } from '../../services/supabase.js'
import { recordPathForUri } from '../../utils/permalinks.js'
import { groupByDay, targetFor } from '../../utils/notifications.js'
import { actorInitials, notificationMeta, notificationQuote, notificationTitle } from '../../utils/youNotifications.js'
import s from './Notifications.module.css'

const SEEN_AFTER_MS = 800
const OURS_MAX_AGE_MS = 60 * 1000

/** Everything the page lists, asked for again. Never rejects. */
const readAgain = () => Promise.all([refreshNotifications().catch(() => {}), refreshNews({ maxAge: OURS_MAX_AGE_MS, few: true }), refreshCommunity({ maxAge: OURS_MAX_AGE_MS })])

/** Read the list again, then mark it seen (the unread badge clears). */
export function useMarkNotificationsRead() {
  useEffect(() => {
    let live = true
    let t = 0
    readAgain().then(() => {
      if (live) t = setTimeout(markAllRead, SEEN_AFTER_MS)
    })
    return () => {
      live = false
      clearTimeout(t)
    }
  }, [])
}

/** Where a line leads, as a path ('' when nowhere). */
function pathFor(n) {
  const t = targetFor(n)
  if (!t) return ''
  if (t.kind === 'profile') return profilePath(t.handle || t.did)
  if (t.kind === 'challenge') return challengePath(t.uri)
  if (t.kind === 'activity') return activityPath(t.uri)
  if (t.kind === 'group') return groupPagePath(t.ref)
  if (t.kind === 'news') return newsItemPath(newsRkey(t.uri))
  return recordPathForUri(t.uri) || ''
}

const isGroupRow = (n) => String(n?.type || '').startsWith('group_')
// The app's own rows, which lead with its mark: an update, a community challenge.
const isOurs = (n) => n?.type === 'news' || n?.type === 'community'

/** A group's row leads with the group's own picture, as its page does. */
function GroupAvatar({ did, name }) {
  const { groups } = useGroupStore()
  const url = useGroupAvatar(did, groups[did]?.profile?.about?.avatar)
  return <Avatar name={name || '?'} src={url || undefined} size={40} />
}

function Line({ n, isNew, profile }) {
  const href = pathFor(n)
  const quote = notificationQuote(n)
  const clock = notificationMeta(n, false)
  const group = isGroupRow(n)
  const name = group ? n.group_name || '' : profile?.displayName || ''
  return (
    <ListRow
      title={notificationTitle(n, name)}
      subtitle={
        quote || clock || isNew ? (
          <>
            {quote && <span className={s.quote}>{quote}</span>}
            <span className={s.meta}>
              {isNew && <strong className={s.newWord}>New</strong>}
              {isNew && clock ? ' · ' : ''}
              {clock}
            </span>
          </>
        ) : undefined
      }
      leading={
        // A new line wears the bell's dot on its face (the word New says it
        // to a reader; the dot is what the eye finds down a list).
        <span className={isNew ? s.newLead : s.lead}>
          {isOurs(n) ? (
            <BrandMark size={40} />
          ) : group ? (
            <GroupAvatar did={n.actor_did} name={name} />
          ) : (
            <Avatar name={name || n.actor_handle || ''} initials={name || n.actor_handle ? undefined : actorInitials(n)} src={profile?.avatar || undefined} size={40} />
          )}
        </span>
      }
      href={href || undefined}
      linkAs={href ? Link : undefined}
    />
  )
}

export default function Notifications() {
  // Home's bell, You's and Settings' row all open it: Back names the one it pops to
  // (a cold open is a plain link up to You).
  const back = useYouBack('you')
  const titleId = useId()
  const { items, lastSeen, loading, failed } = useNotifications()
  const online = useOnline()
  const now = useMinute()
  // What was unread when the page opened stays marked while you read.
  const seenAtOpen = useRef(lastSeen)
  useMarkNotificationsRead()
  // This page's first read has come back: from then on a read keeps the page it has.
  const [settled, setSettled] = useState(false)
  const sawLoading = useRef(false)
  useEffect(() => {
    if (loading) sawLoading.current = true
    else if (sawLoading.current) setSettled(true)
  }, [loading])
  // Back online after a read that failed: read it again.
  useEffect(() => {
    if (online !== false && failed) readAgain()
    // Only the change back to online asks again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [online])
  // A Try again that brings lines back takes its button away: focus goes to <main>.
  const wrap = useRetryFocus()
  const retry = wrap(readAgain)
  const groups = useMemo(() => groupByDay(items, now), [items, now])
  const actorDids = useMemo(() => [...new Set(items.filter((n) => !isGroupRow(n) && !isOurs(n)).map((n) => n.actor_did).filter(Boolean))], [items])
  const profiles = useProfiles(actorDids)
  const profileOf = useMemo(() => new Map(profiles.filter((p) => p?.did).map((p) => [p.did, p])), [profiles])

  let body
  if (!supabase && !items.length) {
    body = (
      <Empty icon={<Icons.bell size={22} />} title="Notifications are coming online">
        When someone follows you, likes or replies to what you logged, or invites you to a challenge, it shows here once the social side is switched on.
      </Empty>
    )
  } else if (loading && !items.length && !settled) {
    body = (
      <Loading label="Loading your notifications">
        <SkeletonRow />
        <SkeletonRow />
        <SkeletonRow />
      </Loading>
    )
  } else if (!items.length) {
    const offline = online === false
    const couldnt = !offline && failed
    body = (
      <Empty
        icon={offline ? <Icons.offline size={22} /> : couldnt ? <Icons.alert size={22} /> : <Icons.bell size={22} />}
        title={offline ? 'You’re offline' : couldnt ? 'Couldn’t load your notifications' : 'Nothing yet'}
        live
        action={
          offline ? undefined : (
            <Button variant="secondary" size="sm" onClick={retry} busy={loading} busyLabel="Loading again">
              {couldnt ? 'Try again' : 'Check again'}
            </Button>
          )
        }
      >
        {offline
          ? 'Notifications need a connection. They show here when you’re back.'
          : couldnt
            ? 'The social feed didn’t answer just now.'
            : 'When someone follows you, likes or replies to what you logged, or invites you to a challenge, it shows here.'}
      </Empty>
    )
  } else {
    body = (
      <div className={s.days}>
        {failed && (
          <ReadFailed onRetry={readAgain} busy={loading} offline="You’re offline. These are from earlier." className={s.stale}>
            Couldn’t check for new ones. These are from earlier.
          </ReadFailed>
        )}
        {/* Each day is a heading over its list, not a landmark: a region a day crowds the landmarks out. */}
        {groups.map((g) => (
          <Section key={g.key} as="div" title={g.label} meta={<span className="sr">{g.countText}</span>} className={s.panel}>
            <List label={g.label}>
              {g.rows.map(({ n }) => (
                <Line
                  key={n.id || n.key || `${n.type}-${tsOf(n)}-${n.actor_did}`}
                  n={n}
                  isNew={tsOf(n) > seenAtOpen.current}
                  profile={profileOf.get(n.actor_did)}
                />
              ))}
            </List>
          </Section>
        ))}
      </div>
    )
  }

  return (
    <Screen name="notifications" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader title="Notifications" back={back} titleId={titleId} />
        <ScreenBody>{body}</ScreenBody>
      </SubColumn>
    </Screen>
  )
}
