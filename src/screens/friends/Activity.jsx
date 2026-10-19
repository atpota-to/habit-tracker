// One logged entry with its likes and replies (plan P5.1; spec §6), at the
// kept /activity/:did/:rkey and at an entry's record permalink
// (/profile/:did/to.atpota.tracker.entry/:rkey, app/RecordRoute.jsx).
//
// hooks/useActivityItem finds it: the feed row the app opened it from (in
// history state), else your own entry from the store (so it works offline,
// off-profile entries included: it is your thread), else someone else's read
// cold off their PDS with its tracker and their Bluesky profile. The card is
// the feed's (FriendCard) with the thread always open under it (FeedThread):
// the replies, a Reply field and "Replies are public, like the check-in.",
// or, where the owner limits who can reply, the replies and who can.
import { useId } from 'react'
import { useLocation, useParams } from 'react-router-dom'
import { Empty, Icons, Loading, SkeletonText } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { FRIENDS_PATH, useBack } from '../../app/nav.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useActivityItem } from '../../hooks/useActivityItem.js'
import { useSync } from '../../state/syncStore.js'
import { isFollowing, useTrackers } from '../../state/trackerStore.js'
import { splitAtUri } from '../../utils/permalinks.js'
import { cardGate, clusterItems, decorateOwnItem, occurrenceIndex } from '../../utils/friendsFeed.js'
import { effectiveProfile } from '../../utils/profile.js'
import { useModeration } from '../profile/Moderation.jsx'
import FriendCard, { personName } from './FriendCard.jsx'
import s from './Friends.module.css'

export default function Activity({ uri: routeUri = null }) {
  const titleId = useId()
  const params = useParams()
  const location = useLocation()
  const { session } = useAuth()
  const { online } = useSync()
  const { trackers, checkins, checkinRecords, profile } = useTrackers()
  const desktop = !useIsMobile()
  const now = useMinute()
  const mod = useModeration()
  const back = useBack(FRIENDS_PATH, 'Friends')

  const parts = routeUri ? splitAtUri(routeUri) : null
  const did = parts?.did || params.did || null
  const rkey = parts?.rkey || params.rkey || null
  const given = location.state?.hint?.item || null
  const { item, loading } = useActivityItem(did, rkey, { given, uri: routeUri || null })
  const viewer = session?.did || null
  const mine = !!viewer && item?.actorDid === viewer

  // Your own entry reads as the feed does: your name, its tracker's colour
  // and the check-in that asked for it.
  let shown = item
  if (item && mine && !given) {
    const t = (trackers || []).find((x) => x.uri === item.trackerUri)
    const name = effectiveProfile(profile?.value || null, session).displayName || session?.handle || ''
    shown = decorateOwnItem({ ...item, actorName: item.actorName || name, actorAvatar: item.actorAvatar || session?.avatar || '' }, t)
  }
  const occurrenceOf = mine ? occurrenceIndex(checkinRecords || [], checkins) : () => null
  const card = shown ? clusterItems([shown], { occurrenceOf })[0] : null
  if (card) card.gate = cardGate(card, { viewerDid: viewer, follows: isFollowing })

  const title = card ? (mine ? 'Your check-in' : `${personName(card)}’s check-in`) : 'Check-in'

  let content
  if (card) {
    content = <FriendCard card={card} viewerDid={viewer} now={now} layout={desktop ? 'desktop' : 'phone'} headingLevel={2} mod={mod} thread="open" />
  } else if (loading) {
    content = (
      <Loading label="Loading the check-in">
        <SkeletonText lines={3} />
      </Loading>
    )
  } else {
    content = (
      <Empty icon={<Icons.bubble size={22} />} title="This check-in can’t be shown" live>
        {online === false
          ? 'It needs a connection to load. Try again once you’re back online.'
          : 'It may have been deleted, or the server that hosts it didn’t answer. Try again later.'}
      </Empty>
    )
  }

  return (
    <Screen name="activity" labelledBy={titleId}>
      <ScreenHeader back={back} title={title} titleId={titleId} />
      <ScreenBody className={s.activityBody}>
        <div className={s.narrow}>{content}</div>
      </ScreenBody>
      {mod.dialogs}
    </Screen>
  )
}
