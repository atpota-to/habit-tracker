import { Trophy, Check } from 'lucide-react'
import { useLeveling } from '../hooks/useLeveling.js'
import { equipBadge } from '../state/trackerStore.js'
import { BADGES } from '../utils/leveling.js'

// Settings card: the user's progression home. Shows level + XP, an achievement
// gallery (earned badges are equippable as profile flair; locked ones show what
// to do), and a breakdown of where the XP came from.
export default function AchievementsSection() {
  const { level, title, xp, progress, earnedIds, equippedBadge, sources } = useLeveling()
  const earned = new Set(earnedIds)
  const pct = Math.round(progress.pct * 100)

  const toggleEquip = (id) => equipBadge(equippedBadge === id ? '' : id)

  return (
    <div className="card stack">
      <div className="row" style={{ gap: 8 }}>
        <Trophy size={16} className="muted" />
        <div className="small strong secondary">Level &amp; achievements</div>
      </div>

      <div className="level-summary">
        <div className="level-ring" style={{ '--pct': progress.pct }}>
          <span className="level-ring-num tnum">{level}</span>
        </div>
        <div className="grow">
          <div className="strong">{title}</div>
          <div className="level-bar" style={{ marginTop: 6 }}>
            <div className="level-bar-fill" style={{ width: `${pct}%` }} />
          </div>
          <div className="tiny muted" style={{ marginTop: 4 }}>
            <span className="tnum">{xp.toLocaleString()}</span> XP ·{' '}
            <span className="tnum">{progress.toNext.toLocaleString()}</span> to Level {level + 1}
          </div>
        </div>
      </div>

      <div className="field">
        <label>Badges</label>
        <p className="tiny muted" style={{ marginTop: 0 }}>
          Tap an earned badge to wear it as flair beside your name.
        </p>
        <div className="badge-grid">
          {BADGES.map((b) => {
            const has = earned.has(b.id)
            const equipped = equippedBadge === b.id
            return (
              <button
                key={b.id}
                type="button"
                className={`badge-tile${has ? ' earned' : ' locked'}${equipped ? ' equipped' : ''}`}
                onClick={() => has && toggleEquip(b.id)}
                disabled={!has}
                title={has ? (equipped ? 'Equipped — tap to remove' : 'Tap to equip as flair') : b.desc}
              >
                <span className="badge-tile-icon">{b.icon}</span>
                <span className="badge-tile-name">{b.name}</span>
                <span className="badge-tile-desc tiny muted">{b.desc}</span>
                {equipped && (
                  <span className="badge-tile-check" aria-label="Equipped">
                    <Check size={12} />
                  </span>
                )}
              </button>
            )
          })}
        </div>
      </div>

      {sources.length > 0 && (
        <details className="level-breakdown">
          <summary className="small">How you earned it</summary>
          <ul className="level-breakdown-list">
            {sources
              .slice()
              .sort((a, b) => b.xp - a.xp)
              .map((r) => (
                <li key={r.key} className="row spread small">
                  <span className="muted">
                    {r.label} <span className="tiny">×{r.count.toLocaleString()}</span>
                  </span>
                  <span className="tnum">+{r.xp.toLocaleString()}</span>
                </li>
              ))}
          </ul>
        </details>
      )}
    </div>
  )
}
