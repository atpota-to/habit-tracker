import { useState, useEffect, useMemo } from 'react'
import { Words, Btn, Empty, Row, Section, Group, SkeletonLines, goalLine, Inspector, InspectorSection } from './mt/index.js'
import LeagueStanding from './LeagueStanding.jsx'
import { useChrome } from '../hooks/useChrome.js'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, participationForChallenge, challengeSelfProgress } from '../state/trackerStore.js'
import { openChallengeCreate, openChallengeDetail, openDetail } from '../state/uiStore.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { spaceOfUri } from '../utils/spaceUri.js'
import { rankDescriptor, challengeLifecycle, LIFECYCLE_LABEL } from '../utils/challenge.js'
import {
  challengeWindow,
  leagueCount,
  paceLine,
  readingText,
  valueFormatter,
  windowText,
} from '../utils/leaguesView.js'

// ─────────────────────────────────────────────────────────────────────────────
// LEAGUES — docs/multitrack.md §G "Leagues", in the line grammar of
// Feed-Log.dc.html and the row grammar of Settings.dc.html.
//
// One league is a caps head (its name, its window) over the standings — rank,
// who, the total, the pace under it, your own line 600 — and then the rows
// that lead out of it: your bound track, and the league itself. There are no
// floating buttons on the board; what you can do is a row. The cross-user
// board is the AppView's (sql/020) and there is no client reader for it yet,
// so every league shows the one standing it can derive on this device — yours
// — and says plainly that the rest is not switched on.
//
// Presentation only: joining, leaving and logging are the same store calls,
// reached through the league sheet exactly as before.
// ─────────────────────────────────────────────────────────────────────────────

const SCOPES = [
  { id: 'all', label: 'All' },
  { id: 'mine', label: 'Mine' },
  { id: 'joined', label: 'Joined' },
]

/** One league: the caps head, the standings it can derive, and its words. */
function LeagueBlock({ uri, value: initial, myName }) {
  const [value, setValue] = useState(initial || null)
  const [loading, setLoading] = useState(!initial)
  const { trackers } = useTrackers()

  // A joined league lives in someone else's repo — read it publicly.
  useEffect(() => {
    if (initial) {
      setValue(initial)
      setLoading(false)
      return undefined
    }
    let live = true
    const parts = uri.split('/')
    getRecordFromPds(parts[2], parts[3], parts[4])
      .then((r) => live && setValue(r.value))
      .catch(() => live && setValue(null))
      .finally(() => live && setLoading(false))
    return () => {
      live = false
    }
  }, [uri, initial])

  const v = value
  const mine = participationForChallenge(uri)
  const joined = !!mine
  const bound = mine ? trackers.find((t) => t.uri === mine.value?.tracker) : null
  const lifecycle = v ? challengeLifecycle(v) : 'active'
  const ended = lifecycle === 'ended'
  const win = challengeWindow(v)
  const substrate = v?.substrate || 'number'
  const status = joined && v ? challengeSelfProgress({ uri, value: v }) : null
  const fmt = valueFormatter(substrate, status)
  const total = status ? readingText(status, fmt) : ''
  const pace = status ? paceLine(status, lifecycle, win, fmt) : null
  // A league held in a group space has a real board TODAY — it is read from
  // each member's own repo, not the AppView, which can never index a
  // permissioned record (docs/SPACES.md). So the dark-until-the-consumer
  // sentence is simply false about it, and the board lives in the sheet.
  const inSpace = !!spaceOfUri(uri)

  // A league read from someone else's repo: bones at the real row heights
  // while it arrives, so the board does not jump when it does.
  if (!v) {
    return (
      <Section label="League" note={loading ? 'reading the record…' : 'no record'}>
        {loading ? (
          <SkeletonLines n={2} />
        ) : (
          <p className="mt-league-goal mt-meta mt-dim">
            This league’s record could not be read from its repository — it may have been deleted, or its server may
            be unreachable.
          </p>
        )}
      </Section>
    )
  }

  const scale = Number(v.template?.scale) || 0
  // One fact, one place (§I): a standing reads "26.7 of 100 km", so the goal
  // is only spelled out on a league you have no standing in yet.
  const goalText = [rankDescriptor(v), v.goal?.type && !(joined && status) ? goalLine(v.goal, scale, v.substrate) : null]
    .filter(Boolean)
    .join(' · ')
  const when =
    lifecycle === 'upcoming' && win.startsInDays != null
      ? `starts in ${win.startsInDays}d`
      : lifecycle === 'active' && win.daysLeft != null
        ? `${win.daysLeft}d left`
        : null

  return (
    <Section
      label={
        <button type="button" className="mt-league-name" onClick={() => openChallengeDetail(uri)}>
          {v.name || 'League'}
        </button>
      }
      note={windowText(v)}
    >
      <p className="mt-league-goal mt-meta mt-dim">
        {[LIFECYCLE_LABEL[lifecycle], goalText, when].filter(Boolean).join(' · ')}
      </p>

      {joined && status ? (
        <Group>
          <LeagueStanding you name={myName} total={total} pace={pace} onPress={() => openChallengeDetail(uri)} />
        </Group>
      ) : null}

      {inSpace ? (
        <p className="mt-league-dark mt-meta mt-dim">Members only. The field is read from each member’s own repo.</p>
      ) : null}

      {/* What there is to do with a league is a row, not a run of buttons:
          the key names the destination and the trailing word the verb. */}
      <Group>
        {joined && bound ? (
          <Row
            onClick={() => openDetail(bound.uri)}
            k="Your track"
            v={bound.value?.name || 'Untitled'}
            swatch={bound.value?.color}
            t="Log a run"
          />
        ) : null}
        <Row
          onClick={() => openChallengeDetail(uri)}
          k="League"
          v={
            joined
              ? 'Standings, spec and notes'
              : ended
                ? 'The final standings'
                : 'Join it, and read the spec'
          }
          t="›"
        />
      </Group>
    </Section>
  )
}

export default function ChallengesView() {
  const { challenges, participations } = useTrackers()
  const { session } = useAuth()
  const isMobile = useIsMobile()
  const [scope, setScope] = useState('all')

  const createdUris = useMemo(() => new Set(challenges.map((c) => c.uri)), [challenges])
  const joinedUris = useMemo(
    () => [...new Set(participations.map((p) => p.value?.challenge).filter(Boolean))],
    [participations],
  )
  const joinedNotMine = joinedUris.filter((u) => !createdUris.has(u))

  const total = challenges.length + joinedNotMine.length
  // Derived from the local records only — a joined league's window is fetched
  // per-block, so counting it here would flicker.
  const active = challenges.filter((c) => challengeLifecycle(c.value) === 'active').length
  const empty = total === 0

  // §C.1 / §C.2: "+ League" is the dock's action row on a phone — under the
  // thumb, where every screen's create word lives (Tracks' "+ Track" is the
  // last word of its word row) — and the desk foot's button on desktop; the
  // bar's right keeps the screen's status line where there is room for it.
  const countLine = total > 0 ? leagueCount(total, active, joinedUris.length) : ''
  const chrome = useMemo(() => {
    const add = (
      <Btn variant="line" size={isMobile ? 'l' : 's'} className={isMobile ? 'mt-right' : undefined} onClick={() => openChallengeCreate(null)}>
        + League
      </Btn>
    )
    return {
      left: (
        <span className={`mt-topbar-title mt-ink ${isMobile ? 'mt-caps--l' : 'mt-caps--xl'}`}>Leagues</span>
      ),
      right: countLine ? <span className="mt-caps--l">{countLine}</span> : null,
      act: add,
      // §C.2: the board keeps its column and what it adds up to is read
      // beside it, rather than half the paper standing empty.
      page: isMobile ? undefined : 'insp',
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [isMobile, countLine])
  useChrome(chrome)

  const myName = session?.displayName || session?.handle || 'You'

  const blocks =
    scope === 'joined'
      ? joinedUris.map((u) => ({ uri: u, value: challenges.find((c) => c.uri === u)?.value || null }))
      : scope === 'mine'
        ? challenges.map((c) => ({ uri: c.uri, value: c.value }))
        : [
            ...challenges.map((c) => ({ uri: c.uri, value: c.value })),
            ...joinedNotMine.map((u) => ({ uri: u, value: null })),
          ]

  // A league in a group space is scored from the member repos, so the board's
  // "everyone else lights up when the AppView does" is false as soon as one is
  // on it (docs/SPACES.md: permissioned data never reaches an index).
  const anyInSpace = blocks.some((b) => !!spaceOfUri(b.uri))

  const board = [
    { k: 'Leagues', v: String(total) },
    { k: 'Running', v: String(active) },
    { k: 'Joined', v: String(joinedUris.length) },
    { k: 'Yours', v: String(challenges.length) },
  ]

  return (
    <>
    <div className="mt-leagues">
      {empty ? null : (
        <div className="mt-league-scope">
          <Words value={scope} onChange={setScope} options={SCOPES} ariaLabel="Which leagues" />
        </div>
      )}
      {/* The one honest line about the dark AppView, once for the page
          rather than under every league (§I); a league in a group space is
          scored from the member repos and says so on its own. */}
      {!empty && blocks.some((b) => !spaceOfUri(b.uri)) ? (
        <p className="mt-league-dark mt-meta mt-dim">Other people’s standings light up when the AppView does.</p>
      ) : null}

      {empty ? (
        <Empty
          title="No leagues yet"
          copy="A league is a shared goal — invite people and everyone tracks the same thing side by side."
          action={<Btn onClick={() => openChallengeCreate(null)}>Start a league</Btn>}
        />
      ) : blocks.length === 0 ? (
        <Empty
          title={scope === 'mine' ? 'You haven’t made one yet' : 'You haven’t joined one yet'}
          copy={
            scope === 'mine'
              ? 'A league you start carries the goal everyone competes on.'
              : 'Open a league and join it — you get a track carrying its goal.'
          }
        />
      ) : (
        blocks.map((b) => <LeagueBlock key={b.uri} uri={b.uri} value={b.value} myName={myName} />)
      )}
    </div>

    {isMobile ? (
      <span />
    ) : (
      <Inspector>
        <InspectorSection label="Standings">
          <div className="mt-h mt-mt-1">{myName}</div>
          <p className="mt-meta mt-dim mt-mt-1">
            {total === 0
              ? 'Start a league and the standings appear here.'
              : anyInSpace
                ? 'A public league shows the one standing this device can derive — yours; everyone else’s lights up when the AppView does. A league held in a group is read from its members’ own repos, so its full field is there now.'
                : 'Each league on this board shows the one standing this device can derive — yours. Everyone else’s lights up when the AppView does.'}
          </p>
        </InspectorSection>
        <InspectorSection label="This board">
          {board.map((f) => (
            <div key={f.k} className="mt-between mt-meta">
              <span className="mt-dim">{f.k}</span>
              <span className="mt-ink">{f.v}</span>
            </div>
          ))}
        </InspectorSection>
        <InspectorSection label="A league">
          <p className="mt-meta mt-dim">
            A league is a shared goal: everyone competes on an identical metric, and joining clones the template
            into a track of your own — a public one, or one inside the group when the league is held in a space.
          </p>
        </InspectorSection>
      </Inspector>
    )}
    </>
  )
}
