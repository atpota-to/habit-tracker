import { useState, useEffect } from 'react'
import { Trophy, Plus, Users, Calendar, Check } from 'lucide-react'
import { useTrackers } from '../state/trackerStore.js'
import { openChallengeCreate, openChallengeDetail } from '../state/uiStore.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { isEmojiGlyph } from '../constants/emojis.js'
import { substrateStyle } from '../constants/kinds.js'
import { rankDescriptor, challengeLifecycle, LIFECYCLE_LABEL } from '../utils/challenge.js'

const fmtDate = (iso) => {
  if (!iso) return ''
  try {
    return new Date(iso).toLocaleDateString(undefined, { month: 'short', day: 'numeric' })
  } catch {
    return String(iso).slice(0, 10)
  }
}

function ChallengeCard({ uri, value: initial, joined }) {
  const [value, setValue] = useState(initial || null)
  const [loading, setLoading] = useState(!initial)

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
  return (
    <div className="ch-card" onClick={() => openChallengeDetail(uri)} role="button" tabIndex={0} style={v ? substrateStyle(v.substrate) : undefined}>
      <div className="ch-card-icon">
        {isEmojiGlyph(v?.icon) ? <span className="glyph-emoji" style={{ fontSize: 20 }}>{v.icon}</span> : <Trophy size={19} />}
      </div>
      <div className="grow" style={{ minWidth: 0 }}>
        <div className="ch-card-name truncate">{v?.name || (loading ? 'Loading…' : 'Challenge')}</div>
        <div className="ch-card-sub">
          {v ? (
            <>
              {rankDescriptor(v)}
              {v.template?.unit ? ` · ${v.template.unit}` : ''}
              {v.startDate && (
                <>
                  {' '}
                  <span className="dim">
                    · <Calendar size={11} style={{ verticalAlign: '-1px' }} /> {fmtDate(v.startDate)}–{fmtDate(v.endDate)}
                  </span>
                </>
              )}
            </>
          ) : (
            'Tap to view'
          )}
        </div>
      </div>
      {v && <span className={`ch-life ch-life-${lifecycle}`}>{LIFECYCLE_LABEL[lifecycle]}</span>}
      {joined && (
        <span className="feed-val success">
          <Check size={12} strokeWidth={3} /> Joined
        </span>
      )}
      {!joined && v?.allowlist?.length > 0 && (
        <span className="chip">
          <Users size={12} /> {v.allowlist.length}
        </span>
      )}
    </div>
  )
}

export default function ChallengesView() {
  const { challenges, participations } = useTrackers()
  const createdUris = new Set(challenges.map((c) => c.uri))
  const joinedUris = new Set(participations.map((p) => p.value?.challenge).filter(Boolean))
  const joinedNotMine = [...joinedUris].filter((u) => !createdUris.has(u))

  const empty = challenges.length === 0 && joinedNotMine.length === 0

  return (
    <div>
      <div className="page-title">
        <h1>Challenges</h1>
        <button className="btn btn-primary" onClick={() => openChallengeCreate(null)}>
          <Plus size={16} /> New
        </button>
      </div>

      {empty ? (
        <div className="empty fade-in">
          <div className="empty-icon">
            <Trophy size={24} />
          </div>
          <h3>No challenges yet</h3>
          <p className="muted" style={{ marginTop: 6, marginBottom: 16 }}>
            Start a shared challenge and invite people to compete or track together.
          </p>
          <button className="btn btn-primary" onClick={() => openChallengeCreate(null)}>
            <Plus size={16} /> New challenge
          </button>
        </div>
      ) : (
        <div className="stack gap-16 fade-in">
          {challenges.length > 0 && (
            <div>
              <div className="small strong secondary" style={{ marginBottom: 10 }}>
                Created by you
              </div>
              <div className="ch-list">
                {challenges.map((c) => (
                  <ChallengeCard key={c.uri} uri={c.uri} value={c.value} joined={joinedUris.has(c.uri)} />
                ))}
              </div>
            </div>
          )}
          {joinedNotMine.length > 0 && (
            <div>
              <div className="small strong secondary" style={{ marginBottom: 10 }}>
                Joined
              </div>
              <div className="ch-list">
                {joinedNotMine.map((u) => (
                  <ChallengeCard key={u} uri={u} joined />
                ))}
              </div>
            </div>
          )}
        </div>
      )}
    </div>
  )
}
