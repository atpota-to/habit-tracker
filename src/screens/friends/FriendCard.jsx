// One person's check-in in the feed (spec §5 FeedCard, D11, DD5): a card
// model from utils/friendsFeed.js drawn with ui/FeedCard.
//
// - The name opens their profile (yours opens You), carrying what the card
//   already knows so the profile's head paints at once.
// - Like counts every entry on the card (`cardLikes`): pressed when you like
//   any of them, and Unlike clears them all. A new like goes on the lead
//   (the card's earliest entry, which "Show older" and a refresh never move:
//   utils/friendsFeed.js clusterItems). It toggles at once through the
//   offline-first store.
// - The figures beside like and replies print only where the app knows them,
//   and only above 0 (D11 and DD5 draw a card nobody has answered without
//   figures; the buttons stay, named "Like" and "Replies") (`cardFigures`):
//   not while the AppView hasn't answered this session
//   (other people's likes can't be read then, so a 0 would be made up), and
//   on the activity page not before its thread and the other entries' counts
//   (`countsReady`) have come back.
// - Replies: on a phone a link to the lead entry's own page (the thread; a
//   new tab works), carrying the card's entries on a plain click so the
//   page shows what the card showed; on desktop the thread opens inline
//   under the card (FeedThread). While a thread is open, the card takes its
//   figures and its gate from it, so the counts and the buttons always agree
//   with the thread under them.
// - A press on a chip, on its note or on the route opens what was logged
//   with that tracker as a sheet over the feed (LoggedSheet.jsx): the log in
//   full, the tracker, the card's own like and replies, and Track this too.
//   While it is open and no thread is under the card, the card's figures and
//   gate come from the sheet's thread, as they do from an inline one.
// - Where the owner limits who can respond, the buttons give way to a
//   gentle line saying who can (utils/engagement.js).
// - A supporter wears the supporter badge beside their name (P6.15).
// - More begins with Share (P19.7): the link to what was logged, its own page
//   and card. A card of several asks which (ShareSheet.jsx), since each log
//   has a link and the card has none; one off a profile has none to give
//   (utils/recordShare.js). The sheet a chip opens has the same for its log.
// - Then, on someone else's card, report each entry on it (the one report
//   sheet; "Report this check-in" when there is one) or block them, and each
//   reply in the thread has its own (report it, block its author); on your
//   own, for each of your entries on it, who can see it (Public or Off your
//   profile; taking one off says so with Undo, since in a feed the entry
//   leaves with it) and Delete, with Undo (an entry with photos asks first
//   and has no Undo: the PDS lets go of the photos with the record, data-map
//   §2.3).
//   On a card of several entries each
//   choice names its entry ("Take Water off your profile", "Delete Run
//   8.4 km"); the lead comes first.
// - Signed out (a public page: the profile's check-ins, the activity page;
//   P6.19, D-22) the card reads only, wherever it is drawn: the likes are a
//   figure, not a button (only where the count is known, as above), Replies
//   still opens the thread (the entry's page on a phone, inline and read
//   only on desktop; on the activity page, where the thread is always open,
//   the replies are a figure too), and there is no More, no gate line and
//   no reply field (utils/friendsFeed.js cardGate, hooks/useThread).
// - A workout's public route (P8.6, D-28) draws after the notes, the first
//   routed item on the card (utils/friendsFeed.js cardRoute): a line in the
//   tracker's colour, no map. Only a public route ever reaches an item, so
//   a private one never draws here, yours included.
import { useEffect, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { FeedCard, FeedLike, Icons, Menu } from '../../ui'
import { YOU_PATH, activityPath, go, openProfile, profilePath } from '../../app/nav.js'
import {
  clearDay,
  deleteGameSession,
  deleteListEntry,
  deleteRow,
  deleteTimeEntry,
  likeSubject,
  restoreEntry,
  setEntryVisibility,
  spaceOf,
  toggleMilestone,
  useTrackers,
} from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useAuth } from '../../hooks/useAuth.js'
import { FEED_SUBJECT_COLLECTION } from '../../services/feedService.js'
import { useFriendsAppView } from '../../hooks/useFriendsAppView.js'
import { useOwnRecords } from '../../hooks/useOwnRecords.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { unlike, useUnliked } from '../../hooks/useUnliked.js'
import { primeSupporters, useIsSupporter } from '../../hooks/useSupporters.js'
import { deleteEntry } from '../../utils/entryActions.js'
import { photosOf } from '../../utils/journal.js'
import { entryOnProfile } from '../../utils/feedItem.js'
import { cardFigures, cardLog, cardWords, chipIdOf, entryNames, hasCounts, listWords, offProfileWords, routeChipOf } from '../../utils/friendsFeed.js'
import { itemHasCard, shareOneWords, shareWords } from '../../utils/recordShare.js'
import { moderatorItems, reportItem } from '../moderation/items.jsx'
import { useModerator } from '../../hooks/useModerator.js'
import { personWords } from '../../utils/moderation.js'
import SupporterBadge from '../you/SupporterBadge.jsx'
import FeedThread from './FeedThread.jsx'
import LoggedSheet from './LoggedSheet.jsx'
import ShareSheet from './ShareSheet.jsx'
import { canShare } from './share.js'
import { shareEntry, shareIcon } from '../shared/shareItems.jsx'
import RouteFigure from '../shared/RouteFigure.jsx'
import DeletePhotosSheet from '../tracker/journal/DeletePhotosSheet.jsx'
import s from './Friends.module.css'

const modified = (e) => e && (e.defaultPrevented || e.button > 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey)
const ACTIONS = { clearDay, deleteTimeEntry, deleteListEntry, deleteRow, deleteGameSession, toggleMilestone, restoreEntry }

export function personName(card) {
  return card?.actorName || (card?.actorHandle ? `@${card.actorHandle}` : 'Someone')
}

/**
 * Your own entry behind one of a card's items, from the store: `{ item, tracker,
 * entry, visibility, trackerOff }` or null. `visibility` is where it shows now;
 * `trackerOff`: its tracker is off your profile, so it is too, whatever it says
 * itself, and only the tracker's setting can bring it back (D-38).
 */
export function ownEntryOf(item, trackers, entriesByTracker) {
  if (!item?.uri || item.type === 'milestone' || item.live) return null
  const tracker = (trackers || []).find((t) => t.uri === item.trackerUri)
  if (!tracker || spaceOf(tracker)) return null
  const rkey = String(item.uri).split('/').pop()
  const entry = (entriesByTracker?.[tracker.uri] || []).find((e) => e.uri === item.uri || e.rkey === rkey) || null
  if (!entry) return null
  const visibility = entryOnProfile(tracker, entry) ? 'public' : 'unlisted'
  return { item, tracker, entry, visibility, trackerOff: tracker.value?.visibility !== 'public' }
}

/**
 * `thread`: how the replies open. 'link' (a phone's feed: the entry's own
 * page), 'toggle' (desktop: inline under the card, `expanded` and
 * `onToggleThread`), or 'open' (the activity page: always open under the
 * card; Replies moves focus to the reply field). `onDeleted` runs after you
 * delete the lead entry from the menu (the activity page leaves).
 * `countsReady` is false while the other entries' counts are still being
 * read (hooks/useFriendsCounts). `metaInHeading`: where every card is the
 * same person's (a profile's Check-ins), the heading and the card's name
 * also carry the line under the name in hidden text ("Mira Okafor · Evening
 * check-in · 8:12 PM"), so skimming by heading tells the cards apart.
 */
export default function FriendCard({ card, viewerDid, now, layout = 'phone', headingLevel = 2, thread, expanded = false, onToggleThread, threadCount, onThreadCount, mod, onDeleted, countsReady = true, metaInHeading = false }) {
  const { likes, trackers, entriesByTracker } = useTrackers()
  const { session } = useAuth()
  const av = useFriendsAppView()
  const signedOut = useSignedOut()
  // A moderator's controls (D-66): for anyone else, nothing.
  const staff = useModerator()
  const [threadState, setThreadState] = useState(null)
  // The entry with photos waiting on "Delete it?" (kept after close for the
  // sheet's exit), and the answer deleteEntry is waiting for.
  const [ask, setAsk] = useState({ open: false, item: null })
  const answer = useRef(null)
  const settle = (yes) => {
    const resolve = answer.current
    answer.current = null
    setAsk((a) => ({ ...a, open: false }))
    resolve?.(yes)
  }
  // What was logged with one of its trackers, as a sheet (kept after close for
  // its exit): `n` is a new sheet each time it opens, so it reads afresh.
  const [sheet, setSheet] = useState({ open: false, chip: null, n: 0 })
  const [sheetState, setSheetState] = useState(null)
  const openSheet = (chip) => {
    setSheetState(null)
    setSheet((x) => ({ open: true, chip, n: x.n + 1 }))
  }
  // Which of several logs to share (kept after close for its exit).
  const [pick, setPick] = useState({ open: false, logs: [] })
  const words = cardWords(card, now)
  const lead = card.lead
  const mine = !!viewerDid && card.actorDid === viewerDid
  const name = personName(card)
  const desk = layout === 'desktop'
  const hint = { handle: card.actorHandle || undefined, displayName: card.actorName || undefined, avatar: card.actorAvatar || undefined }
  // The supporter badge beside the name: the AppView rows say (the card's
  // `actorSupporter`), and a yes teaches the cache for the thread's replies;
  // a card with no such row (a cold read, your own entries) asks once per
  // person. A no is never primed and never asked again per card: the feed's
  // supporter read turns its own failure into a no, so the card still wears
  // the badge when the cache already knows better (the leaderboard read it).
  useEffect(() => {
    if (card.actorDid && card.actorSupporter === true) primeSupporters([[card.actorDid, true]])
  }, [card.actorDid, card.actorSupporter])
  const cached = useIsSupporter(card.actorSupporter === true ? null : card.actorDid, { ask: card.actorSupporter == null })
  const supporter = card.actorSupporter === true || cached
  const nameHref = mine ? YOU_PATH : card.actorDid ? profilePath(card.actorDid) : undefined
  const onName = (e) => {
    if (mine || !card.actorDid || modified(e)) return
    e.preventDefault()
    openProfile(card.actorDid, { hint })
  }

  const mode = thread || (desk ? 'toggle' : 'link')
  const threadOpen = mode === 'open' || (mode === 'toggle' && expanded)
  // The open thread's own reading, once it has what its gate needs: the one
  // under the card, else the one in its sheet.
  const reading = threadOpen ? threadState : sheet.open ? sheetState : null
  const live = reading?.ready ? reading : null

  const { allowed, reason } = live ? { allowed: live.allowed, reason: live.reason } : card.gate || {}
  // The figures (utils/friendsFeed.js cardFigures). The thread's read is
  // trusted once it has landed, if it was made online and didn't fail (a
  // read that failed comes back as 0); one made online stands offline after.
  const own = useOwnRecords()
  const unliked = useUnliked()
  const fig = cardFigures(card, likes, {
    known: av.live,
    // Until the store has read your likes, the AppView's word on yours stands.
    likesKnown: own === 'known',
    unliked,
    thread: reading?.loaded && !reading.failed && reading.readOnline ? reading : null,
    needThread: mode === 'open' && !hasCounts(lead),
    countsReady,
    threadCount,
  })
  const liked = fig.liked
  const toggleLike = () => {
    if (!allowed) {
      pushToast(reason || 'Responses are limited here.', 'info')
      return
    }
    if (liked) fig.likedUris.forEach((u) => unlike(u))
    else likeSubject({ subjectUri: lead.uri, subjectDid: card.actorDid, subjectCollection: FEED_SUBJECT_COLLECTION })
  }
  // Nothing to count reads as no figure (D11, DD5), never a 0.
  const replyCount = fig.replies || null
  const likeCount = fig.likes || null
  const threadId = `thread-${String(card.id).replace(/[^a-zA-Z0-9_-]/g, '')}`
  const focusReply = () => document.getElementById(threadId)?.querySelector('input, textarea')?.focus()
  const replies =
    mode === 'open'
      ? signedOut
        ? { count: replyCount, readOnly: true }
        : { count: replyCount, expanded: true, controls: threadId, onClick: focusReply }
      : mode === 'toggle'
        ? { count: replyCount, expanded, controls: threadId, onClick: () => onToggleThread?.(card.id) }
        : {
            count: replyCount,
            // A link to the entry's page (a new tab works); a plain click carries what the card knows.
            href: activityPath(lead.uri),
            onClick: (e) => {
              if (modified(e)) return
              e.preventDefault()
              go(activityPath(lead.uri), { state: { hint: { item: lead, items: card.items } } })
            },
          }

  // Your own entries on the card, the lead first: who can see each, and
  // Delete. A card of several names each one; a card of one says "it".
  const owns = mine
    ? [lead, ...card.items.filter((i) => i !== lead)].map((i) => ownEntryOf(i, trackers, entriesByTracker)).filter(Boolean)
    : []
  const names = entryNames(owns.map((o) => o.item))
  const single = owns.length === 1
  // The one privacy sentence (spec §7): what of the card is off your profile.
  const privacy = offProfileWords(
    owns.filter((o) => o.visibility !== 'public').map((o) => names[owns.indexOf(o)].short),
    card.items.length,
  )
  const person = { did: card.actorDid, handle: card.actorHandle, name: card.actorName || undefined }
  // Someone else's entries on the card, named the same way.
  const theirs = mine ? [] : [lead, ...card.items.filter((i) => i !== lead)].filter((i) => i?.uri && i.type !== 'milestone' && !i.live)
  const named = entryNames(theirs)
  // The logs on it with a link to share: the public ones.
  const links = signedOut
    ? []
    : mine
      ? owns.map((o, i) => ({ item: o.item, name: names[i].long, on: o.visibility === 'public' })).filter((l) => l.on)
      : theirs.map((item, i) => ({ item, name: named[i].long })).filter((l) => itemHasCard(l.item))
  const shareLog = (l) => shareEntry({ uri: l.item.uri, name: l.name, who: mine ? '' : name }, session)
  const shareOf = (logs) => (logs.length === 1 ? shareLog(logs[0]) : setPick({ open: true, logs }))
  const shareRow = links.length
    ? [
        {
          label: links.length === 1 ? shareWords(canShare(), owns.length > 1 || theirs.length > 1 ? links[0].name : 'this check-in') : shareOneWords(canShare()),
          icon: shareIcon(),
          onSelect: () => shareOf(links),
        },
      ]
    : []
  let more
  // What a moderator did to it, for a moderator alone (D-66).
  if (owns.length) {
    const setVis = async (o, what, v) => {
      const r = await setEntryVisibility(o.tracker, o.entry, v)
      if (!r?.ok) return
      if (v === 'public') pushToast(`${what} is public: on your profile and in friends’ feeds.`, 'info', 4000)
      // Off your profile it leaves the feed it was in, its card with it where
      // it was the card's only entry: Undo is the way back from there.
      else {
        const off = { ...o.entry, value: { ...o.entry.value, visibility: 'unlisted' } }
        pushToast(`${what} is off your profile. It can still be looked up.`, 'info', 6000, { label: 'Undo', onAction: () => setEntryVisibility(o.tracker, off, 'public') })
      }
    }
    // One whose tracker is off your profile has nothing to choose here.
    const shown = owns.map((o, i) => {
      if (o.trackerOff) return null
      const what = names[i].long
      const who = single ? 'it' : names[i].short
      return o.visibility === 'public'
        ? { label: `Take ${who} off your profile`, icon: <Icons.eyeOff size={18} />, onSelect: () => setVis(o, what, 'unlisted') }
        : { label: `Make ${who} public`, icon: <Icons.globe size={18} />, onSelect: () => setVis(o, what, 'public') }
    }).filter(Boolean)
    const deletes = owns.map((o, i) => ({
      label: `Delete ${names[i].long}`,
      icon: <Icons.close size={18} />,
      separated: i === 0 && shown.length > 0,
      onSelect: async () => {
        // Photos can't come back after the delete reaches the PDS: ask first.
        const confirm = () => {
          answer.current?.(false)
          return new Promise((resolve) => {
            answer.current = resolve
            setAsk({ open: true, item: { title: o.entry.value?.title || '', photos: photosOf(o.entry) } })
          })
        }
        const done = await deleteEntry(o.tracker, o.entry, { actions: ACTIONS, toast: pushToast, confirm })
        if (done && o.item.uri === lead.uri) onDeleted?.()
      },
    }))
    more = <Menu label={`More: ${shown.length ? `${shareRow.length ? 'share, ' : ''}who can see or delete` : 'delete'} ${listWords(names.map((n) => n.long))}`} items={[...shareRow, ...shown, ...deletes]} />
  } else if (!mine && !signedOut && card.actorDid && mod) {
    // Report each entry on the card, the lead first ("Report Run 8.4 km"; a
    // card of one says "Report this check-in"), then block them.
    const reports = theirs
      .map((i, n) =>
        reportItem(
          { type: 'entry', uri: i.uri, did: card.actorDid, collection: FEED_SUBJECT_COLLECTION, handle: card.actorHandle, name: card.actorName || undefined, label: named[n].long },
          viewerDid,
          theirs.length === 1 ? 'Report this check-in' : `Report ${named[n].long}`,
          { separated: n === 0 && shareRow.length > 0 },
        ),
      )
      .filter(Boolean)
    // A moderator: hide each entry for everyone, then keep the account off feeds or stop showing it.
    const entryTargets = theirs.map((i, n) => ({ type: 'entry', uri: i.uri, did: card.actorDid, handle: card.actorHandle, name: card.actorName || undefined, label: named[n].long }))
    const hides = entryTargets.flatMap((t, n) => moderatorItems(staff, t, { account: false, label: theirs.length === 1 ? '' : t.label, separated: n === 0 }))
    const levels = moderatorItems(staff, { type: 'account', did: card.actorDid, handle: card.actorHandle, name: card.actorName || undefined }, { named: true, separated: !hides.length })
    const staffItems = [...hides, ...levels]
    // What stands on the card, for a moderator: the account's level, else a hidden entry.
    more = (
      <Menu
        label={`More: ${[reports.length && 'report', 'block', staffItems.length && 'moderate'].filter(Boolean).join(', ').replace(/, ([^,]*)$/, ' or $1')} ${name}${shareRow.length ? ', or share this check-in' : ''}`}
        items={[...shareRow, ...reports, { label: `Block ${personWords(person)}`, icon: <Icons.block size={18} />, onSelect: () => mod.block(person), separated: reports.length > 1 || (!reports.length && shareRow.length > 0) }, ...staffItems]}
      />
    )
  }

  // A project step or a running clock has no entry to answer; a gated card
  // says who can respond instead of offering buttons that refuse. Signed out
  // the figures stand alone and the thread opens to read.
  const answerable = !!lead?.uri && lead.type !== 'milestone' && !lead.live
  const gateNote = answerable && !allowed && reason ? <p className={s.gateNote}>{reason}</p> : null
  const reads = answerable && (allowed || signedOut)
  const threadOf = (id, onState) => (
    <FeedThread id={id} item={lead} replyTo={mine ? undefined : name.split(' ')[0]} onCount={onThreadCount} onState={onState} privacy={privacy} mod={mod} />
  )
  const threadEl = threadOf(threadId, setThreadState)
  // The sheet a chip opens: that tracker's logs, and the links among them.
  const log = sheet.chip ? cardLog(card, sheet.chip, now) : null
  const logLinks = log ? links.filter((l) => log.items.some((i) => i.uri === l.item.uri)) : []
  const like = answerable && signedOut ? { count: likeCount, readOnly: true } : answerable && allowed ? { count: likeCount, pressed: liked, onToggle: toggleLike } : undefined

  return (
    <>
      <FeedCard
        layout={layout}
        headingLevel={headingLevel}
        name={name}
        badge={
          supporter || (metaInHeading && words.meta) ? (
            <>
              {supporter && <SupporterBadge size="xs" name={name} own={mine} />}
              {/* " · " as the line it repeats: a hidden span is a block of its own, so a comma would read " , ". */}
              {metaInHeading && words.meta && <span className="sr">{` · ${words.meta}`}</span>}
            </>
          ) : undefined
        }
        avatarSrc={card.actorAvatar || undefined}
        nameHref={nameHref}
        linkAs={Link}
        onName={onName}
        meta={words.meta}
        items={words.chips.map((c) => ({ ...c, onClick: () => openSheet(c.id) }))}
        notes={words.notes.map((n) => ({ ...n, opens: chipIdOf(card, n.id) }))}
        media={words.route ? <RouteFigure polyline={words.route.polyline} color={words.route.color} label={words.route.label} size="md" tone="surface" /> : undefined}
        mediaOpens={words.route ? routeChipOf(card, now) : undefined}
        likes={like}
        replies={reads ? replies : undefined}
        more={more}
      >
        {mode === 'open' ? threadEl : gateNote || (mode === 'toggle' && expanded && reads ? threadEl : null)}
      </FeedCard>
      {sheet.chip && (
        <LoggedSheet
          key={sheet.n}
          open={sheet.open}
          onClose={() => setSheet((x) => ({ ...x, open: false }))}
          log={log}
          onShare={logLinks.length ? () => shareOf(logLinks) : undefined}
          person={{ did: card.actorDid, handle: card.actorHandle }}
          name={name}
          mine={mine}
          now={now}
          like={like && <FeedLike {...like} />}
          thread={mode !== 'open' && answerable ? threadOf(`${threadId}-sheet`, setSheetState) : null}
        />
      )}
      {pick.logs.length > 0 && <ShareSheet open={pick.open} logs={pick.logs} onPick={shareLog} onClose={() => setPick((x) => ({ ...x, open: false }))} />}
      {ask.item && <DeletePhotosSheet open={ask.open} item={ask.item} onClose={() => settle(false)} onConfirm={() => settle(true)} />}
    </>
  )
}

/** The permalink a card stands for (its lead entry's thread). */
export const cardPath = (card) => activityPath(card?.lead?.uri)
