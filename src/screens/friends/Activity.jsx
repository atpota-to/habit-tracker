// One logged entry with its likes and replies (plan P5.1; spec §6), at the
// kept /activity/:did/:rkey and at an entry's record permalink
// (/profile/:did/to.atpota.tracker.entry/:rkey, app/RecordRoute.jsx). A
// permalink whose handle didn't resolve says so (UnresolvedLink).
//
// hooks/useActivityItem finds it: the feed row the app opened it from (in
// history state, with the rest of its card), else your own entry from the
// store (so it works offline, off-profile entries included: it is your
// thread), else someone else's read cold off their PDS with its tracker and
// their Bluesky profile.
//
// The card is the feed's (FriendCard) with the thread always open under it
// (FeedThread): the card shows every entry of the check-in it belongs to
// (the card it was opened from; for your own, the occurrence's entries from
// the store), while its replies and who may respond are this entry's, read
// by the thread. Its like adds up every entry on the card, as the feed's
// does: this entry's likes come from the thread, and the others' from the
// AppView row the card was opened with or, for entries that came without
// one (your own from the store), read here (hooks/useFriendsCounts), so the
// page never prints a figure smaller than the feed card's.
//
// Blocks are enforced here as on every read surface: someone you blocked
// shows only that, with Unblock (until the store has loaded your blocks,
// hooks/useOwnRecords, the AppView's row of your block counts too); someone
// who blocked you (once the AppView can say, hooks/useChallengeBlocks
// #useBlockedBy) shows that the check-in isn't available. Someone else's
// check-in waits for that read, as their tracker, their profile and the feed
// do: still out, the page stays loading; failed, it says it didn't load, with
// Try again. Your own entry carries who can see it and Delete in its More
// menu. A cold read that came back without it says which answer it was:
// gone (no such record or account), or no answer, with Try again (offline,
// that it needs a connection; in a group, a listing of the owner's records
// cut short for good says it can't be opened here, spacesView.js
// #activityFailWords). A check-in in a group that isn't one of yours, from a
// link, asks first and reads nothing until Open it
// (screens/shared/SpaceLinkConfirm), as the group's own page does. On an
// account where private spaces don't work it never asks: it can't be opened
// here (useActivityItem's `refused` 'unsupported'), or, where the spaces
// check had no answer, it says so with Try again (which checks again); a
// refusal the read named says why, never that the server didn't answer.
//
// Signed out (a public page under app/PublicLayout's bar; P6.19, D-22) it
// reads only: the card and its replies with no like button, no reply field,
// no privacy sentence and no More on the card or any reply (FriendCard,
// FeedThread). Back on a cold visit is the owner's profile, labelled
// Profile (app/nav.js#usePublicBack), never Friends, which isn't public; the
// tab is named after the h1 ("Mira Okafor’s check-in · [App name]"). A
// permalink whose handle no account has has no owner to go back to (as
// screens/tracker/Tracker.jsx#PublicTracker): the way on is the landing,
// the back slot's link on a phone opened cold, else the card's ("What is
// [App name]?").
import { useId, useMemo } from 'react'
import { Link, useLocation, useParams } from 'react-router-dom'
import { Button, Empty, Icons, Loading, SkeletonText } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { FRIENDS_PATH, HOME_PATH, profilePath, useBack, useGoBack, usePublicBack } from '../../app/nav.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useActivityItem } from '../../hooks/useActivityItem.js'
import { useFriendsCounts } from '../../hooks/useFriendsCounts.js'
import { useSync } from '../../state/syncStore.js'
import { useSpaces } from '../../state/spaceStore.js'
import { getDefaultEngagement, isFollowing, spaceOf, useTrackers } from '../../state/trackerStore.js'
import { unblockAccount, useBlockedBy } from '../../hooks/useChallengeBlocks.js'
import { useOwnRecords } from '../../hooks/useOwnRecords.js'
import { TRACKER_COLLECTIONS, buildAtUri } from '../../services/trackerService.js'
import { splitAtUri } from '../../utils/permalinks.js'
import { groupKindOf, isSpaceUri, spaceOfUri } from '../../utils/spaceUri.js'
import { activityFailWords, spaceGate } from '../../utils/spacesView.js'
import { myFeedItems } from '../../utils/feedItem.js'
import { cardGate, clusterItems, decorateAppItem, decorateOwnItem, occurrenceIndex, withCounts } from '../../utils/friendsFeed.js'
import { effectiveProfile } from '../../utils/profile.js'
import { useModeration, personWords } from '../profile/Moderation.jsx'
import FriendCard, { personName } from './FriendCard.jsx'
import UnresolvedLink, { unresolved } from './UnresolvedLink.jsx'
import MissingRecord from '../shared/MissingRecord.jsx'
import SpaceLinkConfirm from '../shared/SpaceLinkConfirm.jsx'
import { APP_NAME } from '../auth/Brand.jsx'
import s from './Friends.module.css'

export default function Activity({ uri: routeUri = null, uriStatus, retryUri }) {
  const titleId = useId()
  const params = useParams()
  const location = useLocation()
  const { session } = useAuth()
  const signedOut = useSignedOut()
  const { online } = useSync()
  const { trackers, entriesByTracker, checkins, checkinRecords, profile, blocks } = useTrackers()
  const desktop = !useIsMobile()
  const now = useMinute()
  const mod = useModeration()
  const friendsBack = useBack(FRIENDS_PATH, 'Friends')
  const leave = useGoBack(FRIENDS_PATH)

  const parts = routeUri ? splitAtUri(routeUri) : null
  const did = parts?.did || params.did || null
  const rkey = parts?.rkey || params.rkey || null
  const given = location.state?.hint?.item || null
  const givenItems = Array.isArray(location.state?.hint?.items) ? location.state.hint.items : null
  const { item, loading, failed, busy, retry, confirm, open, cut, refused } = useActivityItem(did, rkey, { given, uri: routeUri || null })
  const sp = useSpaces()
  const viewer = session?.did || null
  const owner = item?.actorDid || did
  const mine = !!viewer && owner === viewer
  // Signed out the way back is the owner's profile (the permalink's actor
  // until its handle resolves), the page's public parent; a handle no
  // account has has none.
  const noAccount = !routeUri && uriStatus === 'missing'
  const ownerRef = noAccount ? null : owner || params.actor || null
  const publicBack = usePublicBack(ownerRef ? { href: profilePath(ownerRef), label: 'Profile' } : null)
  const back = signedOut ? publicBack : friendsBack
  const own = useOwnRecords()
  const by = useBlockedBy(mine ? null : viewer, owner)
  const blockedByMe = !!viewer && !mine && !!owner && ((blocks || []).some((b) => b.value?.subject === owner) || (own !== 'known' && by.iBlocked))
  const blockedByThem = !mine && !blockedByMe && by.blocked
  // Until the block read can say, nothing of theirs is shown.
  const blockHeld = !mine && !blockedByMe && !by.known && !by.failed
  const blockFailed = !mine && !blockedByMe && !by.known && !!by.failed

  // Your name on your own entries, as the feed prints it.
  const myName = effectiveProfile(profile?.value || null, session).displayName || session?.handle || ''
  const occurrenceOf = useMemo(() => (mine ? occurrenceIndex(checkinRecords || [], checkins) : () => null), [mine, checkinRecords, checkins])

  // Your own entries as feed items (off your profile included: it is your
  // page), so the card can show the rest of the check-in this one was part of.
  const ownItems = useMemo(() => {
    if (!mine || given) return []
    const shown = (trackers || []).filter((t) => !spaceOf(t))
    const byUri = new Map(shown.map((t) => [t.uri, t]))
    const def = getDefaultEngagement()
    return myFeedItems(shown, entriesByTracker, { did: viewer, handle: session?.handle || null, includeUnlisted: true })
      .filter((it) => it.type === 'entry')
      .map((it) => {
        const uri = it.entry?.uri || (it.rkey ? buildAtUri(viewer, TRACKER_COLLECTIONS.entry, it.rkey) : null)
        return decorateOwnItem({ ...it, uri, id: uri || it.id, actorName: myName, actorAvatar: session?.avatar || '' }, byUri.get(it.trackerUri), def)
      })
      .filter((it) => it.uri)
  }, [mine, given, trackers, entriesByTracker, viewer, session?.handle, session?.avatar, myName])

  const base = useMemo(() => {
    if (!item) return null
    let shown = item
    if (mine && !given) {
      const t = (trackers || []).find((x) => x.uri === item.trackerUri)
      shown = decorateOwnItem({ ...item, actorName: item.actorName || myName, actorAvatar: item.actorAvatar || session?.avatar || '' }, t, getDefaultEngagement())
    } else if (!given) {
      shown = decorateAppItem(item)
    }
    let items = [shown]
    if (givenItems?.length && givenItems.some((i) => i?.uri === shown.uri)) {
      items = givenItems.map((i) => (i?.uri === shown.uri ? shown : i))
    } else if (mine && !given) {
      // The rest of its check-in, as the feed shows it: the public entries
      // (an off-profile one of yours shows only on its own page).
      const occ = occurrenceOf(shown)
      const isPublic = (i) => (i.entry?.value?.visibility || i.tracker?.value?.visibility) === 'public'
      if (occ) items = [shown, ...ownItems.filter((i) => i.uri !== shown.uri && isPublic(i) && occurrenceOf(i)?.key === occ.key)]
    }
    const cards = clusterItems(items, { occurrenceOf: mine ? occurrenceOf : () => null })
    const c = cards.find((x) => x.items.some((i) => i.uri === shown.uri)) || clusterItems([shown])[0]
    if (!c) return null
    // The page is this entry's thread: it is the card's lead, whatever the card's newest is.
    const lead = c.items.find((i) => i.uri === shown.uri) || shown
    const out = { ...c, lead }
    out.gate = cardGate(out, { viewerDid: viewer, follows: isFollowing, own })
    return out
    // session fields are read through myName and viewer
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [item, mine, given, givenItems, trackers, ownItems, occurrenceOf, viewer, myName, own])

  // The other entries' counts, for those that came without (the lead's are
  // its thread's own).
  const others = useMemo(() => (base ? base.items.filter((i) => i.uri !== base.lead.uri) : []), [base])
  const { counts, ready: countsReady } = useFriendsCounts(others)
  const card = useMemo(() => {
    if (!base || !counts.size) return base
    const items = withCounts(base.items, counts)
    return { ...base, items, lead: items.find((i) => i.uri === base.lead.uri) || base.lead }
  }, [base, counts])

  const ownerName = card ? personName(card) : ''
  const title = blockedByMe || blockedByThem || blockHeld || blockFailed ? 'Check-in' : card ? (mine ? 'Your check-in' : `${ownerName}’s check-in`) : 'Check-in'
  const who = personWords({ handle: item?.actorHandle || undefined, name: item?.actorName || undefined })
  useDocumentTitle(signedOut ? `${title} · ${APP_NAME}` : null)

  let content
  if (!routeUri && unresolved(uriStatus)) {
    // A permalink whose handle didn't resolve (app/RecordRoute.jsx): said, not
    // loaded forever. A visitor's way on is the landing, unless the back slot
    // already is that link (a phone, opened cold: nav.js#usePublicBack `link`).
    content = (
      <UnresolvedLink
        status={uriStatus}
        retry={retryUri}
        what="check-in"
        action={
          signedOut && !publicBack?.link ? (
            <Button variant="secondary" size="sm" href={HOME_PATH} linkAs={Link}>
              What is {APP_NAME}?
            </Button>
          ) : undefined
        }
      />
    )
  } else if (!routeUri && uriStatus === 'resolving') {
    content = (
      <Loading label="Loading the check-in">
        <SkeletonText lines={3} />
      </Loading>
    )
  } else if (blockedByMe) {
    content = (
      <Empty
        icon={<Icons.block size={22} />}
        title={`You blocked ${who}`}
        action={
          <Button variant="secondary" size="sm" onClick={() => unblockAccount(viewer, owner)}>
            Unblock
          </Button>
        }
      >
        You won’t see each other’s check-ins, likes or replies here.
      </Empty>
    )
  } else if (blockedByThem) {
    content = (
      <Empty icon={<Icons.block size={22} />} title="This check-in isn’t available" live>
        You and this account can’t see each other’s check-ins, likes or replies here.
      </Empty>
    )
  } else if (confirm && !card) {
    // A check-in in a group that isn't one of yours, from a link: nothing of
    // the group is read until you say to (useActivityItem's `confirm`).
    return <SpaceLinkConfirm name="activity" uri={spaceOfUri(routeUri)} back={back} onOpen={open} />
  } else if (blockFailed) {
    content =
      online === false ? (
        <MissingRecord why="offline" title="This check-in needs a connection">
          It opens once you’re back online.
        </MissingRecord>
      ) : (
        <MissingRecord why="failed" title="This check-in didn’t load" onRetry={by.retry} busy={!!by.busy} />
      )
  } else if (blockHeld) {
    content = (
      <Loading label="Loading the check-in">
        <SkeletonText lines={3} />
      </Loading>
    )
  } else if (card) {
    content = (
      <FriendCard
        card={card}
        viewerDid={viewer}
        now={now}
        layout={desktop ? 'desktop' : 'phone'}
        headingLevel={2}
        mod={signedOut ? null : mod}
        thread="open"
        countsReady={countsReady}
        onDeleted={leave}
      />
    )
  } else if (loading) {
    content = (
      <Loading label="Loading the check-in">
        <SkeletonText lines={3} />
      </Loading>
    )
  } else if (failed) {
    // The owner's server didn't answer (useActivityItem): offline it waits
    // for the connection (and reads again once back), else Try again. In a
    // group, a listing of the owner's records that stopped short of it for
    // good (`cut`: they hold more there than one read brings back) says so,
    // Try again kept (activityFailWords). In a space where private spaces
    // don't work (or their check had no answer) it is worded by the gate,
    // and a refusal the read named by its code.
    const inSpace = isSpaceUri(routeUri)
    const known = sp.status === 'ready' || sp.status === 'unsupported'
    const gate = inSpace && !signedOut && (refused === 'unsupported' || (!refused && known && !sp.supported)) ? spaceGate(sp, { online: online !== false }) : null
    const words = activityFailWords({ offline: online === false, cut, refused, gate, group: inSpace ? groupKindOf(spaceOfUri(routeUri)) : null })
    content = (
      <MissingRecord why={words.why} title={words.title} onRetry={words.why === 'failed' ? retry : undefined} busy={busy}>
        {words.line}
      </MissingRecord>
    )
  } else {
    // An answer without it (no such record, no such account), after the loading page: announced.
    content = (
      <MissingRecord why="gone" title="This check-in is gone" live>
        It may have been deleted, or the link is wrong.
      </MissingRecord>
    )
  }

  return (
    <Screen name="activity" labelledBy={titleId}>
      <ScreenHeader back={back} title={title} titleId={titleId} />
      <ScreenBody className={s.activityBody}>
        <div className={s.narrow}>{content}</div>
      </ScreenBody>
      {!signedOut && mod.dialogs}
    </Screen>
  )
}
