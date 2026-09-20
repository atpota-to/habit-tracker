import { useState, useEffect, useMemo } from 'react'
import { Words, Btn, Empty, Section, Group, goalLine } from './mt/index.js'
import LeagueStanding from './LeagueStanding.jsx'
import { useChrome } from '../hooks/useChrome.js'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, participationForChallenge, challengeSelfProgress } from '../state/trackerStore.js'
import { openChallengeCreate, openChallengeDetail, openDetail } from '../state/uiStore.js'
import { getRecordFromPds } from '../utils/didResolver.js'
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
// One league is a caps head (its name, its window) over the standings: rank,
// who, the total, the pace under it. Your own line is 600. The cross-user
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

  if (!v) {
    return (
      <Section label={loading ? 'Loading' : 'League'} note={loading ? '' : 'Could not be read'}>
        <p className="mt-league-goal mt-meta mt-dim">
          {loading ? 'Reading the record…' : 'This league’s record could not be read from its repository.'}
        </p>
      </Section>
    )
  }

  const scale = Number(v.template?.scale) || 0
  const goalText = [rankDescriptor(v), v.goal?.type ? goalLine(v.goal, scale, v.substrate) : null].filter(Boolean).join(' · ')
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

      <p className="mt-league-dark mt-meta mt-dim">
        {joined
          ? 'Everyone else’s standing isn’t switched on yet.'
          : v.allowlist?.length
            ? `${v.allowlist.length} invited. Standings light up when the AppView does.`
            : 'Open to anyone. Standings light up when the AppView does.'}
      </p>

      <div className="mt-league-acts">
        {joined && bound ? (
          <Btn variant="line" size="s" onClick={() => openDetail(bound.uri)}>
            Log a run
          </Btn>
        ) : null}
        {!joined && !ended ? (
          <Btn variant="line" size="s" onClick={() => openChallengeDetail(uri)}>
            Join
          </Btn>
        ) : null}
        <Btn variant="text" onClick={() => openChallengeDetail(uri)}>
          Open the league
        </Btn>
      </div>
    </Section>
  )
}

export default function ChallengesView() {
  const { challenges, participations } = useTrackers()
  const { session } = useAuth()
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

  const chrome = useMemo(
    () => ({
      title: 'Leagues',
      right: (
        <Btn variant="line" size="s" onClick={() => openChallengeCreate(null)}>
          + League
        </Btn>
      ),
    }),
    [],
  )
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

  return (
    <div className="mt-leagues">
      {empty ? null : (
        <div className="mt-league-scope">
          <Words value={scope} onChange={setScope} options={SCOPES} ariaLabel="Which leagues" />
          <span className="mt-caps--s">{leagueCount(total, active, joinedUris.length)}</span>
        </div>
      )}

      {empty ? (
        <Empty
          title="No leagues yet"
          copy="A league is a shared goal — invite people and everyone tracks the same thing side by side."
          action={<Btn onClick={() => openChallengeCreate(null)}>+ League</Btn>}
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
  )
}
