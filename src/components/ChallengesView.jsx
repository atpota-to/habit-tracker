import { useState, useEffect } from 'react'
import { Trophy, Plus } from 'lucide-react'
import Row, { Group } from './grain/Row.jsx'
import Section from './grain/Section.jsx'
import PageHead from './grain/PageHead.jsx'
import Btn from './grain/Btn.jsx'
import Badge from './grain/Badge.jsx'
import Glyph from './grain/Glyph.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { useTrackers } from '../state/trackerStore.js'
import { openChallengeCreate, openChallengeDetail } from '../state/uiStore.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { isEmojiGlyph } from '../constants/emojis.js'
import { rankDescriptor, challengeLifecycle, LIFECYCLE_LABEL } from '../utils/challenge.js'

const fmtDate = (iso) => {
  if (!iso) return ''
  try {
    return new Date(iso).toLocaleDateString(undefined, { month: 'short', day: 'numeric' })
  } catch {
    return String(iso).slice(0, 10)
  }
}

// One challenge = one 2u row. Everything the old card stacked (lifecycle, how it
// ranks, the unit, the window, the invite count) reads as a single dim sub-line;
// the row itself is the control.
function ChallengeRow({ uri, value: initial, joined }) {
  const [value, setValue] = useState(initial || null)
  const [loading, setLoading] = useState(!initial)

  // A joined challenge belongs to someone else's repo — read it publicly.
  useEffect(() => {
    if (initial) {
      setValue(initial)
      return
    }
    let live = true
    const parts = uri.split('/')
    getRecordFromPds(parts[2], parts[3], parts[4])
      .then((r) => live && setValue(r.value))
      .catch(() => live && setValue(null))
      .finally(() => live && setLoading(false))
    return () => (live = false)
  }, [uri, initial])

  const v = value
  const lifecycle = v ? challengeLifecycle(v) : 'active'
  const window = v && (v.startDate || v.endDate) ? `${fmtDate(v.startDate)}–${fmtDate(v.endDate)}` : null
  const sub = v
    ? [LIFECYCLE_LABEL[lifecycle], rankDescriptor(v), v.template?.unit || null, window].filter(Boolean).join(' · ')
    : loading
      ? 'Loading…'
      : 'Tap to view'

  return (
    <Row
      onPress={() => openChallengeDetail(uri)}
      icon={isEmojiGlyph(v?.icon) ? <Glyph icon={v.icon} size={20} /> : <Trophy size={16} />}
      label={v?.name || (loading ? 'Loading…' : 'Challenge')}
      sub={sub}
      value={joined ? <Badge>Joined</Badge> : v?.allowlist?.length ? `${v.allowlist.length} invited` : null}
      tone={joined ? 'ink' : 'quiet'}
      chevron
    />
  )
}

export default function ChallengesView() {
  const { challenges, participations } = useTrackers()
  const createdUris = new Set(challenges.map((c) => c.uri))
  const joinedUris = new Set(participations.map((p) => p.value?.challenge).filter(Boolean))
  const joinedNotMine = [...joinedUris].filter((u) => !createdUris.has(u))

  const empty = challenges.length === 0 && joinedNotMine.length === 0
  const total = challenges.length + joinedNotMine.length
  // Derived from the local records only — a joined challenge's window is fetched
  // per-row, so counting it here would flicker.
  const active = challenges.filter((c) => challengeLifecycle(c.value) === 'active').length
  const note = empty
    ? 'Nothing running yet.'
    : `${active} of yours active. You're in ${joinedUris.size}.`

  return (
    <>
      <PageHead
        title="Challenges"
        note={note}
        count={total || null}
        actions={
          <Btn size="sm" icon={<Plus size={15} />} onClick={() => openChallengeCreate(null)}>
            New
          </Btn>
        }
      />

      {empty ? (
        <EmptyState
          label="No challenges yet"
          action={
            <Btn variant="primary" icon={<Plus size={16} />} onClick={() => openChallengeCreate(null)}>
              New challenge
            </Btn>
          }
        >
          Start a shared challenge and invite people to compete or track together.
        </EmptyState>
      ) : (
        <div className="g-fade">
          {challenges.length > 0 && (
            <Section label="Created by you">
              <Group>
                {challenges.map((c) => (
                  <ChallengeRow key={c.uri} uri={c.uri} value={c.value} joined={joinedUris.has(c.uri)} />
                ))}
              </Group>
            </Section>
          )}
          {joinedNotMine.length > 0 && (
            <Section label="Joined">
              <Group>
                {joinedNotMine.map((u) => (
                  <ChallengeRow key={u} uri={u} joined />
                ))}
              </Group>
            </Section>
          )}
        </div>
      )}
    </>
  )
}
