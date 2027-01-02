// A check-in's summary (plan P3.7; artboard D3): every answer as a row in
// the check-in's order, each one reopening its card to change it; what was
// said no to and what waits for later; the streak with its rule printed; a
// challenge an answer counted in; the one privacy sentence, from the
// visibilities of what was answered; Done goes home.
//
// Under the streak, what these answers earned and how far the next level is
// (D-46: utils/leveling.js#checkinXp).
// Nothing is said when they earned nothing. On some days of a streak a row
// under it asks whether a friend would come along (D-78).
//
// It is the end of the flow, so no top bar: the date, the title, the rows,
// and Done at the foot under the thumb (Esc does the same). The answer that
// ended the flow keeps its undo strip here (spec §2.2): its Undo goes back to
// that card with the plan (hooks/useCheckinFlow.js reverts it there).
// Auto-share previews held during the check-in (app/overlays.js) open here,
// since this route isn't the cards. D3's "Share to Bluesky" beside Done opens
// the composer (plan P6.14) with only the answers from public trackers
// (utils/shareText.js#checkinSummaryPayload): never one off your profile or
// in a space, and the streak only when you show it on your profile (D-10).
// A dataset answer posts what its rows are ("Squat, Bench press"), not the
// row's comparison with last time, and only from a public naming column, read
// from each row's public value: a naming column off your profile or in a
// private space posts the count ("3 rows", utils/shareText.js
// #datasetShareLine, P8.3). A workout's says how far ("Ran 10.2 km in
// 52:10", P8.5) from its public columns only, else the count ("2 runs").
// The rows on screen are yours and read whole.
// A workout's answer with a route (P8.6, D-28) draws it small beside its
// reading: the owner's own (fieldPrivacy.js#routeOf), so a private route
// shows here too. The post's card carries a route only when exactly one
// shared answer has a PUBLIC one (fieldPrivacy.js#broadcastRoute, its
// public entry's: never a part's), coarse, in the tracker's colour.
// When nothing public was answered it is
// still offered, as the check-in alone, and the composer says your answers
// are left out. It isn't offered when nothing was answered, nor while
// questions are still to ask (Carry on takes its place).
//
// "That's today." doesn't say which check-in, so the h1 starts with its name
// as hidden text and the tab reads "Evening check-in summary · Ethogram".
// Back from a card a row reopened (Esc, or its answer), focus returns to that
// row (spec §8): the card and the summary swap with replace navigations,
// which app/useRouteFocus.js doesn't treat as Back. The column is the page's
// main column (data-column), so a toast on desktop keeps beside it.
import { forwardRef, useCallback, useEffect, useId, useMemo, useRef, useState } from 'react'
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom'
import { Screen } from '../../app/Screen.jsx'
import SyncStatus from '../../app/SyncStatus.jsx'
import { CHECKINS_PATH, HOME_PATH, challengePath, checkinPath } from '../../app/nav.js'
import { useShortcuts } from '../../app/keyboard.js'
import { openInvite } from '../../app/overlays.js'
import { useOnline } from '../../state/syncStore.js'
import { useTrackers, challengeSelfProgress, spaceOf, useCheckinsKnown, usePartsState } from '../../state/trackerStore.js'
import { openBskyCompose } from '../../state/uiStore.js'
import { useAuth } from '../../hooks/useAuth.js'
import { checkinSummaryPayload, datasetShareLine } from '../../utils/shareText.js'
import { useCheckinDevice, deviceSettingsFor, laterFor } from '../../state/checkinDevice.js'
import { useInvites } from '../../hooks/useInvites.js'
import { useJoinedChallenge } from '../../hooks/useJoinedChallenge.js'
import { useLeveling } from '../../hooks/useLeveling.js'
import { useLoadRetry } from '../../hooks/useLoadRetry.js'
import { useChallengeBoard } from '../../hooks/useChallengeBoard.js'
import { useMinute } from '../../hooks/useMinute.js'
import { substrateOf } from '../../constants/kinds.js'
import { forOthers } from '../../utils/format.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { checkinXp } from '../../utils/leveling.js'
import { earnedWords } from '../../utils/youSettings.js'
import { broadcastRoute, routeOf } from '../../utils/fieldPrivacy.js'
import { isPrivateCheckin } from '../../utils/privateCheckins.js'
import { isWorkout, routeLabel } from '../../utils/workout.js'
import { dayKey, readOccurrence, streak } from '../../utils/checkin.js'
import { isInviteStreak } from '../../utils/inviteTargets.js'
import { nextWords } from '../../utils/invites.js'
import { challengeStoppedWords } from '../../utils/challenge.js'
import { hasShared, phaseOf } from '../../utils/groups.js'
import { readingFormat, readingText } from '../../utils/challengeView.js'
import {
  answerReading,
  cardKindFor,
  challengePeriodWords,
  clockOnCard,
  dayWord,
  laterWords,
  lastSessionBefore,
  longDate,
  occurrenceEntries,
  privacySentence,
  raceRank,
  raceTitle,
  sequenceFor,
  streakWords,
  summaryLine,
  summaryOccurrence,
  weekdayName,
} from '../../utils/checkinFlow.js'
import { Button, Empty, Icons, List, ListRow, Loading, PrivacyNote, RowIcon, ScrollFoot, Skeleton, SkeletonRow, UndoStrip } from '../../ui'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { titleFor, useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import RouteFigure from '../shared/RouteFigure.jsx'
import ChallengeIcon from '../groups/ChallengeIcon.jsx'
import { useCheckinName } from './useCheckinName.js'
import s from './CheckinDone.module.css'

const nameOf = (t) => String(t?.value?.name || '').trim() || 'This tracker'
const NO_URIS = []

export default function CheckinDone() {
  const { id } = useParams()
  const location = useLocation()
  const navigate = useNavigate()
  const [given] = useState(() => location.state?.rkey || null)
  const [lastAnswer] = useState(() => location.state?.last || null)
  const [reopened] = useState(() => location.state?.card || null)
  const { checkin, name } = useCheckinName(id)
  useDocumentTitle(titleFor(`${name} summary`))
  const isMobile = useIsMobile()
  const st = useTrackers()
  const checkinsKnown = useCheckinsKnown()
  const device = useCheckinDevice()
  const now = useMinute()
  const online = useOnline()
  const today = dayKey(now)
  const titleId = useId()

  const done = useCallback(() => navigate(HOME_PATH), [navigate])
  useShortcuts({ Escape: done })

  const occ = useMemo(() => {
    if (given) {
      const r = st.checkinRecords.find((x) => x.rkey === given)
      if (r) return r
    }
    return summaryOccurrence(id, st.checkinRecords, today)
  }, [given, st.checkinRecords, id, today])
  const o = readOccurrence(occ)
  const date = o?.date || null
  const later = useMemo(() => (date ? laterFor(id, date) : NO_URIS), [device, id, date])

  const items = useMemo(
    () => (checkin && occ ? sequenceFor(checkin, occ, st.trackers, st.entriesByTracker, later, date, { order: 'checkin' }) : []),
    [checkin, occ, st.trackers, st.entriesByTracker, later, date],
  )

  // The first load failed with nothing cached (the gate lets the app run):
  // nothing to sum up yet, and no skeleton that never resolves. Or the
  // check-ins record couldn't be read, so whether this one is there isn't
  // known: while a load is still out (a warm start from a snapshot without
  // it) that is the loading shapes, once it came back (or offline, where
  // none will) the card. The card says so (the app's toast stands aside
  // while it is up), and its Try again stays, busy, while the account loads
  // again; once it lands focus waits on <main> (hooks/useLoadRetry).
  // Offline, Try again could only fail: it loads when the device is back
  // online.
  const failed = st.status === 'error'
  const unknown = st.status === 'ready' && !checkin && !checkinsKnown
  const unread = unknown && (!!st.settledAt || online === false)
  const again = useLoadRetry('summary', failed || unread)
  if (failed || unread) {
    const offline = online === false
    let text = offline ? 'They load when you’re back online.' : 'Check the connection and try again.'
    if (unread) text = offline ? 'You’re offline, so this device can’t read them yet.' : 'This device couldn’t read them just now.'
    return (
      <Screen name="checkin-done" labelledBy={titleId} className={s.screen}>
        <h1 id={titleId} className="sr">
          {name}
        </h1>
        <div className={s.column} data-column="main">
          <Empty
            key={again.attempt}
            tone="plain"
            className={s.empty}
            icon={<Icons.alert size={22} />}
            title={failed ? 'Your trackers didn’t load' : 'Your check-ins haven’t loaded yet'}
            live
            action={
              <>
                {!offline && (
                  <Button ref={again.ref} busy={again.busy} busyLabel="Loading" onClick={again.retry}>
                    Try again
                  </Button>
                )}
                <Button variant={offline ? 'primary' : 'secondary'} href={HOME_PATH} linkAs={Link}>
                  Home
                </Button>
              </>
            }
          >
            {text}
          </Empty>
        </div>
      </Screen>
    )
  }

  if (st.status !== 'ready' || unknown) {
    return (
      <Screen name="checkin-done" labelledBy={titleId} className={s.screen}>
        <h1 id={titleId} className="sr">
          {name}
        </h1>
        <div className={s.column} data-column="main">
          <Loading label="Opening the summary" className={s.loading}>
            <Skeleton width={150} height={14} />
            <Skeleton width={240} height={38} />
            <SkeletonRow subtitle={false} />
            <SkeletonRow subtitle={false} />
            <SkeletonRow subtitle={false} />
          </Loading>
        </div>
      </Screen>
    )
  }

  if (!checkin || !occ) {
    return (
      <Screen name="checkin-done" labelledBy={titleId} className={s.screen}>
        <h1 id={titleId} className="sr">
          {name}
        </h1>
        <div className={s.column} data-column="main">
          <Empty
            tone="plain"
            className={s.empty}
            icon={checkin ? <Icons.check size={22} /> : <Icons.alert size={22} />}
            title={checkin ? 'Nothing checked in yet today' : 'This check-in isn’t here'}
            action={
              checkin ? (
                <Button href={checkinPath(id)} linkAs={Link}>
                  {`Start ${name.toLowerCase()}`}
                </Button>
              ) : (
                <Button href={CHECKINS_PATH} linkAs={Link}>
                  See your check-ins
                </Button>
              )
            }
          >
            {checkin ? 'When you answer it, every answer shows here.' : 'It may have been deleted.'}
          </Empty>
        </div>
      </Screen>
    )
  }

  return (
    <Summary
      id={id}
      checkin={checkin}
      name={name}
      occ={occ}
      o={o}
      items={items}
      st={st}
      now={now}
      today={today}
      layout={isMobile ? 'phone' : 'desktop'}
      lastAnswer={lastAnswer?.uri && occ.rkey === given && items.some((x) => x.uri === lastAnswer.uri) ? lastAnswer : null}
      reopened={occ.rkey === given ? reopened : null}
      onDone={done}
      onChange={(uri) => navigate(checkinPath(id), { replace: true, state: { rkey: occ.rkey, card: uri, from: 'summary' } })}
      onCarryOn={() => navigate(checkinPath(id), { replace: true, state: { rkey: occ.rkey } })}
      onUndo={(l) => navigate(checkinPath(id), { replace: true, state: { rkey: occ.rkey, card: l.uri, undo: l } })}
    />
  )
}

function Summary({ id, checkin, name, occ, o, items, st, now, today, layout, lastAnswer, reopened, onDone, onChange, onCarryOn, onUndo }) {
  const titleId = useId()
  const date = o.date

  // Back from the card a row reopened: that row takes focus once it has
  // drawn (it is drawn with the summary). A row that is gone leaves focus
  // with <main>, where the route put it.
  const reopenedRef = useRef(null)
  const refocused = useRef(false)
  useEffect(() => {
    if (refocused.current || !reopened) return
    refocused.current = true
    reopenedRef.current?.focus()
  }, [reopened])

  const answered = items.filter((x) => x.status === 'answered' || x.status === 'logged')
  const skipped = items.filter((x) => x.status === 'skipped')
  const later = items.filter((x) => x.status === 'ask' && x.later)
  const open = items.filter((x) => x.status === 'ask' && !x.later)

  const result = streak(checkin, st.checkinRecords, now, {
    device: deviceSettingsFor(id),
    pausedUntil: st.checkins?.value?.pausedUntil,
    pauses: st.checkins?.value?.pauses,
  })
  const streakText = streakWords(checkin, result)
  // A streak worth asking someone along at (D-78): today's, at a few lengths.
  const { invites, kept } = useInvites()
  const along = date === today && isInviteStreak(result) ? nextWords(invites, { kept }) || 'Send them a link, or post it on Bluesky.' : ''
  const leveling = useLeveling()
  const answeredRows = answered.flatMap((x) => occurrenceEntries(occ, x.tracker, st.entriesByTracker[x.uri]))
  const earned = earnedWords(checkinXp(st, { uris: answered.map((x) => x.uri), rkeys: answeredRows.map((e) => e.rkey), since: o.startedAt, until: o.finishedAt }), leveling)
  const privacy = privacySentence(answered.map((x) => x.tracker))
  const { session } = useAuth()
  const share = summarySharePayload({ checkin, occ, answered, st, date, today, streakText, session })

  // A challenge one of these answers counts in: of the challenges the
  // answered trackers are bound to, the active one ending soonest (as Home's
  // rail picks, hooks/useJoinedChallenge), with your own figure, and where
  // you stand ("Now 2nd in …") when its board has someone else on it: the
  // public standings the AppView serves, or a group's from its members'
  // repos. Unknown (the AppView dark, a board with only you) says nothing.
  const answeredUris = useMemo(() => new Set(answered.map((x) => x.uri)), [answered.map((x) => x.uri).join(' ')]) // eslint-disable-line react-hooks/exhaustive-deps
  const partsState = usePartsState()
  const picked = useJoinedChallenge(now, { trackers: answeredUris })
  const part = picked?.participation || null
  const challenge = picked?.challenge || null
  const active = !!challenge && phaseOf(challenge.value, now) === 'active'
  const board = useChallengeBoard(active ? challenge : null, { myDid: session?.did || null, joined: true, active, now })
  const race = active ? challengeLine(challenge, part, st, hasShared(challenge.value) ? null : raceRank(board.ranked)) : null

  return (
    <Screen name="checkin-done" labelledBy={titleId} className={s.screen}>
      <div className={s.sync}>
        <SyncStatus layout="phone" />
      </div>
      <div className={s.column} data-column="main">
        <header className={s.head}>
          <p className={s.date}>{longDate(date)}</p>
          <h1 id={titleId} className={s.title}>
            <span className="sr">{`${name}: `}</span>
            {date === today ? 'That’s today.' : `That’s ${weekdayName(date)}.`}
          </h1>
          <p className={s.line}>{summaryLine({ answered: answered.length, skipped: skipped.length, later: later.length, open: open.length }, { layout })}</p>
        </header>

        {items.length > 0 && (
          <List label="Your answers" className={s.list}>
            {items.map((x) => (
              <AnswerRow
                key={x.uri}
                ref={x.uri === reopened ? reopenedRef : undefined}
                item={x}
                checkin={checkin}
                occ={occ}
                st={st}
                date={date}
                today={today}
                now={now}
                partsState={partsState}
                onChange={onChange}
              />
            ))}
          </List>
        )}

        {streakText && (
          <section className={s.streak} aria-label={`Check-in streak, ${streakText.value}`}>
            <span className={s.streakLabel}>Check-in streak</span>
            <span className={s.streakValue}>{streakText.value}</span>
            <span className={s.streakRule}>{streakText.rule}</span>
          </section>
        )}

        {earned && (
          <p className={s.earned}>
            <span className="sr">This check-in earned </span>
            <strong>{earned.value}</strong>
            {earned.rule && (
              <>
                <span className="sr">, </span>
                <span className={s.earnedRule}>{earned.rule}</span>
              </>
            )}
          </p>
        )}

        {along && (
          <ListRow
            as="div"
            variant="card"
            className={s.race}
            leading={<RowIcon icon={<Icons.invite size={20} />} />}
            title="Bring a friend along"
            subtitle={along}
            aria-haspopup="dialog"
            onClick={() => openInvite()}
          />
        )}

        {race && (
          <ListRow
            as="div"
            variant="card"
            className={s.race}
            leading={<RowIcon color={race.color} icon={<ChallengeIcon challenge={challenge} tracker={race.tracker} />} />}
            title={race.title}
            subtitle={race.subtitle}
            href={challengePath(challenge.uri)}
            linkAs={Link}
          />
        )}

        {privacy && (
          <PrivacyNote kind={privacy.kind} notEncrypted={privacy.notEncrypted} className={s.privacy}>
            {privacy.text}
          </PrivacyNote>
        )}
      </div>

      <ScrollFoot className={s.foot}>
        {lastAnswer?.text && (
          <div className={s.undoRow}>
            <UndoStrip
              layout={layout}
              text={lastAnswer.text}
              onUndo={() => onUndo(lastAnswer)}
              undoLabel={
                <>
                  Undo<span className="sr">{` ${lastAnswer.name || 'the last answer'}`}</span>
                </>
              }
            />
          </div>
        )}
        <div className={s.footInner}>
          {open.length > 0 ? (
            <Button variant="secondary" onClick={onCarryOn}>
              Carry on
            </Button>
          ) : (
            share && (
              <Button variant="secondary" onClick={() => openBskyCompose(share)}>
                Share to Bluesky
              </Button>
            )
          )}
          <Button full onClick={onDone}>
            Done
          </Button>
        </div>
      </ScrollFoot>
    </Screen>
  )
}

const AnswerRow = forwardRef(function AnswerRow({ item, checkin, occ, st, date, today, now, partsState, onChange }, ref) {
  const t = item.tracker
  const kind = cardKindFor(t)
  const entries = st.entriesByTracker[t.uri] || []
  const mine = occurrenceEntries(occ, t, entries)
  const offProfile = t.value?.visibility !== 'public'
  // A workout's route, the newest of this answer's rows that has one (yours,
  // a private one too); its name leaves the distance to the reading.
  const routed = item.status !== 'ask' && isWorkout(t) ? [...mine].reverse().find((e) => routeOf(e)) : null
  const route = routed ? routeOf(routed) : null
  let value
  if (item.status === 'ask') {
    value = item.later ? (
      <span className={s.dimValue}>
        <Icons.time size={15} />
        {laterWords(checkin)}
      </span>
    ) : (
      <span className={s.dimValue}>Not asked yet</span>
    )
  } else {
    const r = answerReading(t, kind, {
      status: item.status === 'logged' ? 'answered' : item.status,
      entries: mine,
      allEntries: entries,
      previous: substrateOf(t) === 'dataset' ? lastSessionBefore(entries, date, { exclude: mine.map((e) => e.rkey) }) : null,
      running: clockOnCard(st.runningTimer, t.uri, date),
      date,
      today,
      pace: true,
      now,
      partsState,
    })
    value = (
      <span className={s.value}>
        {offProfile && item.status !== 'skipped' && (
          <>
            {spaceOf(t) ? <Icons.lock size={15} className={s.eye} /> : <Icons.eyeOff size={15} className={s.eye} />}
            <span className="sr">{spaceOf(t) ? 'Private space, ' : 'Off your profile, '}</span>
          </>
        )}
        <span className={item.status === 'skipped' ? s.dimWords : s.strongWords}>{r.value}</span>
        {r.extra && <span className={s.extra}>{` · ${r.extra}`}</span>}
      </span>
    )
    if (route) {
      value = (
        <span className={s.withRoute}>
          {value}
          <RouteFigure polyline={route.polyline} tracker={t} label={routeLabel(t, { day: dayWord(date, today) })} size="sm" tone="surface" align="end" className={s.route} />
        </span>
      )
    }
  }
  return (
    <ListRow
      ref={ref}
      size="sm"
      className={route ? `${s.row} ${s.rowRoute}` : s.row}
      leading={<RowIcon size={32} color={colorIdOf(t)} icon={<TrackerGlyph tracker={t} kind={kind} size={18} />} />}
      title={nameOf(t)}
      value={value}
      onClick={() => onChange(item.uri)}
    />
  )
})

// Your own figure in the challenge (D3 "53.5 km in October"), titled with
// where you stand when the board knows ("Now 2nd in Autumn kilometres"),
// else with the challenge's name. A tracker that stopped counting (its
// column or total went private, P8.3) says why instead, with no figure
// (utils/challenge.js#challengeStoppedWords).
function challengeLine(challenge, part, st, rank = null) {
  const status = challengeSelfProgress(challenge)
  const tracker = st.trackers.find((t) => t.uri === part?.value?.tracker)
  // A measured challenge reads in the viewer's unit (D-25): "14.10 of 20 km".
  const f = status && !status.stopped ? readingFormat(challenge.value, status) : null
  const reading = f ? readingText(status, f.fmt, f) : ''
  let subtitle = reading ? `${reading} ${challengePeriodWords(challenge.value?.startDate, challenge.value?.endDate)}` : undefined
  // Its name mid-sentence; with none it reads "your tracker" (not nameOf's "This tracker").
  if (status?.stopped) subtitle = challengeStoppedWords(status, tracker?.value?.name) || undefined
  return {
    title: <span className={s.raceTitle}>{raceTitle(challenge.value?.name, rank)}</span>,
    subtitle,
    color: colorIdOf(tracker),
    tracker,
  }
}

// The summary's Bluesky post (D3 "Share to Bluesky"): each answer's reading as
// its row shows it, and the streak when you show it on your profile (D-10).
// A dataset's row reads "Same as Thursday", which means nothing to someone on
// Bluesky, so its line is what the rows are ("Squat, Bench press"), from a
// public naming column only, else the count ("3 rows": datasetShareLine);
// a workout's is how far ("Ran 10.2 km in 52:10"), from public columns only.
// checkinSummaryPayload keeps only the public answers (the check-in alone
// when none is); null when nothing was answered, and for a private check-in,
// whose name and streak are nobody's but yours (D-50).
function summarySharePayload({ checkin, occ, answered, st, date, today, streakText, session }) {
  if (isPrivateCheckin(checkin) || occ?.space) return null
  const answerOf = (x) => {
    const t = x.tracker
    const kind = cardKindFor(t)
    const entries = st.entriesByTracker[t.uri] || []
    const mine = occurrenceEntries(occ, t, entries)
    if (substrateOf(t) === 'dataset') return { tracker: t, text: datasetShareLine(t, mine), entries: mine, ...publicRouteOf(t, mine) }
    const r = answerReading(t, kind, {
      status: 'answered',
      entries: mine,
      allEntries: entries,
      previous: null,
      running: clockOnCard(st.runningTimer, t.uri, date),
      date,
      today,
    })
    return { tracker: t, text: typeof r.value === 'string' ? r.value : '', entries: mine }
  }
  return checkinSummaryPayload({
    name: `${checkin?.name || 'Your'} check-in`,
    dateLabel: date === today ? '' : longDate(date),
    answers: forOthers(() => answered.map(answerOf)),
    streak: st.preferences?.value?.showStreak === true && streakText ? streakText.value : '',
    session,
  })
}

// A dataset answer's PUBLIC route for the post's card: `{ route }` when
// exactly one of its rows carries one a broadcast surface may draw
// (fieldPrivacy.js#broadcastRoute: the stored public entry's, routes Public
// in effect, trimmed; never a part's), else nothing.
function publicRouteOf(t, rows) {
  const routes = rows.map((e) => broadcastRoute(t, e)?.polyline).filter(Boolean)
  return routes.length === 1 ? { route: routes[0] } : {}
}
