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
  // `rankDescriptor` already names the unit ("Most ml"); appending
  // `template.unit` as its own clause printed it twice — "Active · Most ml · ml
  // · Jul 1–Aug 1".
  const sub = v
    ? [LIFECYCLE_LABEL[lifecycle], rankDescriptor(v), window].filter(Boolean).join(' · ')
    : loading
      ? 'Loading…'
      : 'Tap to view'

  return (
    <Row
      onPress={() => openChallengeDetail(uri)}
      // Both leading marks go through the same 20px Glyph box, so the two rows
      // of a run share one left edge instead of one framed emoji beside a loose
      // lucide trophy.
      icon={<Glyph icon={isEmojiGlyph(v?.icon) ? v.icon : <Trophy size={13} />} size={20} />}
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

  // ONE MESSAGE, ONE ACTION. The empty screen used to carry the page note
  // ("Nothing running yet."), the empty label ("NO CHALLENGES YET") and its body
  // — one fact three times — plus a "+ New" in the head AND a "+ New challenge"
  // primary below it. Empty: no note, no label, one ink-filled action, and no
  // head button competing with it. Populated: the note and the head action are
  // the useful ones.
  return (
    <>
      <PageHead
        title="Challenges"
        // The note is the single numeric voice — a bare `.g-count` beside it
        // was a third, unlabeled figure padding the tool cluster.
        note={empty ? undefined : `${total} challenge${total === 1 ? '' : 's'} — ${active} active, ${joinedUris.size} joined.`}
        actions={
          empty ? null : (
            <Btn size="sm" icon={<Plus size={15} />} onClick={() => openChallengeCreate(null)}>
              New
            </Btn>
          )
        }
      />

      {empty ? (
        <EmptyState
          bare
          action={
            <Btn variant="primary" icon={<Plus size={16} />} onClick={() => openChallengeCreate(null)}>
              New challenge
            </Btn>
          }
        >
          A challenge is a shared goal — invite people and everyone tracks the same thing side by side.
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
