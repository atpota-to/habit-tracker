// Friends (plan P5.1; spec §6; artboards D11 phone, DD5 desktop): friends'
// check-ins, groups and challenges, and people to find.
//
// Phone (D11): the title with Find people and Invite (a word, and one press:
// the Invite sheet, D-78); the Following | All |
// Discover filter; "Groups and challenges" as a row of cards (See all); then
// the feed, one card per person per check-in session, each reply thread a
// page of its own (the activity screen).
// Desktop (DD5): the feed column with the title, the people search and the
// filter, the reply thread opening inline on a card; and a rail with groups
// and challenges and the next challenge you could join.
//
// Following and All read the AppView (hooks/useFriendsFeed), which is dark
// until the consumer deploys: the screen says so plainly and keeps working.
// All also carries your own public check-ins from the store, so it is never
// empty of you, offline included. A check-in of yours that you delete or take
// off your profile leaves at once, whatever the AppView still answers, and
// Undo brings it back; a card that leaves closes up and one that arrives
// among the cards shown opens its place (ui/Presence; never the first draw
// or an older page). Pull down on a phone to read the feed
// again (it also does when the app comes back after a while away). While
// you follow nobody, Following offers people to follow, each with Follow.
// All stands in for Following while nobody you follow has logged anything in
// three days, or you follow nobody, and a line over it says so (D-65;
// hooks/useFriendsScope). A press on Following shows it as it is.
// Discover lists public trackers other people made (hooks/useFriendsDiscover),
// each a "Track this too" away, searchable and narrowed by kind.
//
// "/" focuses Find people (spec §8): the header's field on desktop, and on
// a phone it opens the search row under the title.
//
// "You follow them on Bluesky" (D-56; DD5's last rail card, BlueskyCard.jsx):
// people you follow on Bluesky who use the app and whom you don't follow
// here yet, each with Follow, and Follow all, which counts your Bluesky
// follows here (D-36). The rail's card on desktop, one row over the Following
// feed (or All standing in for it) on a phone, each opening the sheet of all
// of them; where you follow nobody, a line when none of them is here so far. Hidden
// while the AppView can't say who uses it. hooks/useFriendsBluesky is called
// once, here.
//
// Every card names the check-in it was answered in ("Evening check-in ·
// 8:12 PM"): yours from the store, anyone else's off their PDS
// (hooks/useFriendsFeed). Until a scope's first read comes back the feed
// shows its loading state, never your own cards alone as if they were all
// there is.
import { useEffect, useId, useLayoutEffect, useRef, useState } from 'react'
import { Button, Empty, IconButton, Icons, MainColumn, PageColumns, Presence, Rail, Segmented, Swap, usePresence } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { useShortcuts } from '../../app/keyboard.js'
import { openInvite } from '../../app/overlays.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useFriendsFeed } from '../../hooks/useFriendsFeed.js'
import { useFriendsBluesky } from '../../hooks/useFriendsBluesky.js'
import { useFriendsGroups } from '../../hooks/useFriendsGroups.js'
import { useFriendsScope } from '../../hooks/useFriendsScope.js'
import { THRESHOLD, useFriendsPull } from '../../hooks/useFriendsPull.js'
import { quietFollowing } from '../../utils/friendsFeed.js'
import { useModeration } from '../profile/Moderation.jsx'
import FriendCard from './FriendCard.jsx'
import FeedSkeleton from './FeedSkeleton.jsx'
import ReadFailed from './ReadFailed.jsx'
import { useRetryFocus } from '../../hooks/useRetryFocus.js'
import { useOlder } from './useOlder.js'
import PeopleSearch from './PeopleSearch.jsx'
import FindPeople from './FindPeople.jsx'
import { BlueskyCard, BlueskyNone, BlueskyRow } from './BlueskyCard.jsx'
import Discover, { DISCOVER_DEFAULTS } from './Discover.jsx'
import { FeaturedChallenge, GroupsCard, GroupsCarousel } from './GroupsStrip.jsx'
import InviteCard from '../invite/InviteCard.jsx'
import s from './Friends.module.css'

const SCOPES = [
  { value: 'following', label: 'Following' },
  { value: 'all', label: 'All' },
  { value: 'discover', label: 'Discover' },
]

/** Invite: the Invite sheet (D-78), where what it is to is picked. */
function InviteButton({ variant = 'secondary' }) {
  return (
    <Button variant={variant} size="sm" pill icon={<Icons.invite size={18} />} aria-label="Invite friends" aria-haspopup="dialog" onClick={() => openInvite()}>
      Invite
    </Button>
  )
}

const people = (n) => `${n} ${n === 1 ? 'person' : 'people'}`

/** What an empty feed says, honestly (data-map §3.1): dark, offline, nobody followed, or quiet. */
function FeedEmpty({ scope, standIn, feed, bluesky, onFind, wrap = (fn) => fn }) {
  const find = (
    <Button variant="secondary" size="sm" icon={<Icons.search size={16} />} onClick={onFind}>
      Find people
    </Button>
  )
  if (!feed.online) {
    return (
      <Empty icon={<Icons.offline size={22} />} title="You’re offline" live>
        Friends’ check-ins load when you’re back online.
      </Empty>
    )
  }
  // The AppView answered with an error: say so, never "nothing yet".
  if (feed.failed) {
    return (
      <Empty
        icon={<Icons.alert size={22} />}
        title="Couldn’t load check-ins"
        live
        action={
          <Button variant="secondary" size="sm" onClick={wrap(() => feed.refresh())} busy={feed.refreshing} busyLabel="Loading again">
            Try again
          </Button>
        }
      >
        The social feed didn’t answer just now.
      </Empty>
    )
  }
  // Following nobody: people to follow, right here.
  const nobody = scope === 'following' && feed.followingCount === 0
  if (!feed.configured) {
    return (
      <>
        <Empty icon={<Icons.people size={22} />} title="Friends’ check-ins are coming online" action={nobody ? undefined : find}>
          {feed.followingCount > 0
            ? `You follow ${people(feed.followingCount)}. Their public check-ins will show here once the social feed is switched on.`
            : 'Find people to follow now. Their public check-ins will show here once the social feed is switched on.'}
        </Empty>
        {nobody && <BlueskyNone bluesky={bluesky} />}
        {nobody && <FindPeople />}
      </>
    )
  }
  if (nobody) {
    return (
      <>
        <Empty icon={<Icons.people size={22} />} title="You don’t follow anyone yet">
          Find people by name or handle, or see everyone’s check-ins in All.
        </Empty>
        <BlueskyNone bluesky={bluesky} />
        <FindPeople />
      </>
    )
  }
  return (
    <>
      <Empty icon={<Icons.people size={22} />} title="Nothing here yet">
        {feed.live
          ? scope === 'following'
            ? 'The people you follow haven’t shared a check-in lately.'
            : 'No one has shared a public check-in lately.'
          : 'Check-ins show here once people share them. The social feed may still be coming online.'}
      </Empty>
      {standIn === 'nobody' && <FindPeople />}
    </>
  )
}

/** The pull-to-refresh strip at the top of the feed (touch only). */
function PullStrip({ pull }) {
  const words = pull.phase === 'armed' ? 'Release to refresh' : pull.phase === 'refreshing' ? 'Refreshing' : 'Pull to refresh'
  return (
    <>
      {pull.phase !== 'idle' && (
        <div className={s.pull} data-phase={pull.phase} style={{ height: pull.offset }} aria-hidden="true">
          {pull.offset > THRESHOLD / 3 && (
            <span className={s.pullWords}>
              <span className={s.pullIcon}>
                <Icons.chevronDown size={16} />
              </span>
              {words}
            </span>
          )}
        </div>
      )}
      <span role="status" className="sr">
        {pull.phase === 'refreshing' ? 'Refreshing check-ins' : ''}
      </span>
    </>
  )
}

// A card's key, and the entries it is made of: a card is keyed by its first
// entry, so one that loses that entry is the same card under a new key, and
// stays the card on the page (focus on its More button included).
const cardKey = (c) => c.id
const cardParts = (c) => c.items.map((i) => i.uri || i.id)

function Feed({ scope, standIn, line, judge, waiting, now, desktop, viewerDid, mod, bluesky, onFind }) {
  const feed = useFriendsFeed(scope, { now })
  // Following tells what its first read came to, before it is painted: a quiet
  // one gives way to All (hooks/useFriendsScope). One that failed tells nothing.
  const { newest, followingCount: following } = feed
  const read = feed.configured && feed.online && feed.settled && !feed.refreshing && !feed.failed
  useLayoutEffect(() => {
    if (read) judge?.({ following, newest })
  }, [read, judge, following, newest])
  const held = !!(waiting && read && quietFollowing({ following, newest, now }))
  const pull = useFriendsPull({ onRefresh: feed.refresh })
  // A Try again that brings the cards back takes the empty state's button away.
  const wrap = useRetryFocus()
  const [open, setOpen] = useState(() => new Set())
  const [counts, setCounts] = useState({})
  const toggle = (id) =>
    setOpen((prev) => {
      const next = new Set(prev)
      if (next.has(id)) next.delete(id)
      else next.add(id)
      return next
    })
  const headId = useId()

  // The hook leaves out a card with nothing worth showing (only a "No").
  const cards = feed.cards
  // The cards to draw: those, and any that has just left, while it closes up.
  const shown = usePresence(cards, { keyOf: cardKey, partsOf: cardParts, ready: feed.settled })
  const older = useOlder({ count: cards.length, loading: feed.loadingMore, load: feed.loadMore })
  return (
    <section aria-labelledby={headId} className={s.feedSection}>
      <h2 id={headId} className="sr">
        Check-ins
      </h2>
      <PullStrip pull={pull} />
      {standIn && feed.settled && feed.others && (
        <>
          {line && <p className={s.feedNote}>{line}</p>}
          {standIn === 'nobody' && <BlueskyNone bluesky={bluesky} note />}
        </>
      )}
      {feed.ownOnly && cards.length > 0 && (
        <p className={s.feedNote}>{feed.configured ? 'Only your own check-ins show here so far.' : 'Only your own public check-ins show here until the social feed comes online.'}</p>
      )}
      {feed.failed && cards.length > 0 && (
        <ReadFailed onRetry={() => feed.refresh()} busy={feed.refreshing} offline="You’re offline. These are from earlier." className={`${s.feedNote} ${s.feedRetry}`}>
          Couldn’t load other people’s check-ins.
        </ReadFailed>
      )}
      {!feed.settled || held ? (
        <FeedSkeleton />
      ) : shown.rows.length ? (
        <ul ref={older.listRef} role="list" className={s.feed}>
          {shown.rows.map(({ key, id, item: c, phase }) => (
            <Presence as="li" key={id} phase={phase} onDone={() => shown.done(key)}>
              <FriendCard
                card={c}
                viewerDid={viewerDid}
                now={now}
                layout={desktop ? 'desktop' : 'phone'}
                headingLevel={3}
                expanded={open.has(c.id)}
                onToggleThread={toggle}
                threadCount={counts[c.id]}
                onThreadCount={(n) => setCounts((m) => (m[c.id] === n ? m : { ...m, [c.id]: n }))}
                mod={mod}
              />
            </Presence>
          ))}
        </ul>
      ) : (
        <FeedEmpty scope={scope} standIn={standIn} feed={feed} bluesky={bluesky} onFind={onFind} wrap={wrap} />
      )}
      {feed.hasMore && cards.length > 0 && !held && (
        <div className={s.more}>
          {/* A page that didn't come back says so here, and the same button tries it again (online: offline it can only fail). */}
          <p id={`${headId}-older`} className={s.moreNote} role="status">
            {(feed.moreFailed || (!feed.online && feed.moreNeedsNet)) && (
              <>
                {feed.online ? <Icons.alert size={16} /> : <Icons.offline size={16} />}
                <span>{feed.online ? 'Couldn’t load older check-ins.' : 'Older check-ins need a connection.'}</span>
              </>
            )}
          </p>
          <Button
            variant="secondary"
            size="sm"
            busy={feed.loadingMore}
            busyLabel="Loading older check-ins"
            aria-disabled={(!feed.online && feed.moreNeedsNet) || undefined}
            aria-describedby={!feed.online && feed.moreNeedsNet ? `${headId}-older` : undefined}
            onClick={feed.online || !feed.moreNeedsNet ? older.load : undefined}
          >
            {feed.moreFailed && feed.online ? 'Try again' : 'Show older'}
          </Button>
        </div>
      )}
      {/* Out of the button's box, so it stays when the last page takes the button away. */}
      <span role="status" className="sr">
        {older.said.text && <span key={older.said.n}>{older.said.text}</span>}
      </span>
    </section>
  )
}

export default function Friends() {
  const titleId = useId()
  const searchId = useId()
  const desktop = !useIsMobile()
  const now = useMinute()
  const { session } = useAuth()
  const viewerDid = session?.did || null
  const view = useFriendsScope(now)
  const { scope, standIn } = view
  const groups = useFriendsGroups(now)
  // The people you follow on Bluesky: read once, for the card, the row and the empty feed.
  const bluesky = useFriendsBluesky()
  const mod = useModeration()
  // Discover's search and narrowing, kept across a switch of scope.
  const [discover, setDiscover] = useState(DISCOVER_DEFAULTS)

  // The phone's search row: the Find people button opens it under the title.
  const [searching, setSearching] = useState(false)
  const searchRef = useRef(null)
  const findRef = useRef(null)
  const deskSearchRef = useRef(null)
  useEffect(() => {
    if (searching) searchRef.current?.focus()
  }, [searching])
  const closeSearch = () => {
    setSearching(false)
    findRef.current?.focus()
  }
  const onFind = () => {
    if (desktop) deskSearchRef.current?.focus()
    else if (searching) searchRef.current?.focus()
    else setSearching(true)
  }
  // "/" on a phone-width window opens the search row (its field mounts with
  // it, so the shell's focusSearch would find nothing); on desktop the
  // shell's own "/" focuses the header field.
  useShortcuts({
    '/': () => {
      if (desktop) return false
      onFind()
      return true
    },
  })

  const filter = (
    <Segmented
      kind="filter"
      // Not "check-ins from": Discover shows trackers.
      label="Show"
      items={SCOPES}
      value={scope}
      onChange={view.pick}
      stretch={!desktop}
      className={desktop ? s.filterDesk : s.filter}
    />
  )
  // The scope is held in state, so no route change draws the switch: the
  // view a press picks fades in (ui/Swap).
  const body = (
    <Swap view={String(view.step)}>
      {scope === 'discover' ? (
        <Discover mod={mod} filters={discover} onFilters={setDiscover} />
      ) : (
        // One feed per scope: a switch starts from its own first read.
        <Feed
          key={scope}
          scope={scope}
          standIn={standIn}
          line={view.line}
          judge={scope === 'following' ? view.judge : null}
          waiting={scope === 'following' && view.waiting}
          now={now}
          desktop={desktop}
          viewerDid={viewerDid}
          mod={mod}
          bluesky={bluesky}
          onFind={onFind}
        />
      )}
    </Swap>
  )

  if (desktop) {
    return (
      <Screen name="friends" labelledBy={titleId}>
        <ScreenBody className={s.deskBody}>
          <PageColumns>
            <MainColumn className={s.main}>
              <header className={s.deskHead}>
                <h1 id={titleId} className={s.deskTitle}>
                  Friends
                </h1>
                <div className={s.deskTools}>
                  <PeopleSearch ref={deskSearchRef} float size="sm" kbd="/" className={s.deskSearch} />
                  <InviteButton variant="outline" />
                </div>
              </header>
              {filter}
              {body}
            </MainColumn>
            {/* Named for all it holds, not the first card's heading (that card is a region of its own). */}
            <Rail label="Groups, challenges and people" className={s.rail}>
              <InviteCard />
              <GroupsCard entries={groups.entries} groups={groups.groups} own={groups.own} />
              <FeaturedChallenge entry={groups.featured} />
              <BlueskyCard bluesky={bluesky} />
            </Rail>
          </PageColumns>
        </ScreenBody>
        {mod.dialogs}
      </Screen>
    )
  }

  return (
    <Screen name="friends" labelledBy={titleId}>
      <ScreenHeader
        title="Friends"
        titleId={titleId}
        actions={
          <>
            <IconButton
              ref={findRef}
              label="Find people"
              icon={<Icons.search size={20} />}
              aria-expanded={searching}
              aria-controls={searchId}
              onClick={() => (searching ? closeSearch() : setSearching(true))}
            />
            <InviteButton />
          </>
        }
      />
      <div id={searchId} role="search" aria-label="Find people" className={s.phoneSearch} hidden={!searching}>
        {searching && (
          <div className={s.phoneSearchRow}>
            <PeopleSearch ref={searchRef} tapFocus onLeave={closeSearch} className={s.phoneSearchField} />
            <Button variant="text" size="sm" onClick={closeSearch} className={s.phoneSearchCancel}>
              Cancel
            </Button>
          </div>
        )}
      </div>
      <ScreenBody className={s.body}>
        {filter}
        <GroupsCarousel entries={groups.entries} offer={groups.community} groups={groups.groups} own={groups.own} />
        <InviteCard className={s.inviteCard} />
        {(scope === 'following' || standIn) && <BlueskyRow bluesky={bluesky} />}
        {body}
      </ScreenBody>
      {mod.dialogs}
    </Screen>
  )
}
