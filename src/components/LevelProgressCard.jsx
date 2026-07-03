import { Link } from 'react-router-dom'
import { Award, ChevronRight, Trophy } from 'lucide-react'
import { useLeveling } from '../hooks/useLeveling.js'
import { nextSchemeUnlock } from '../utils/leveling.js'
import { openAchievements } from '../state/uiStore.js'
import { pluralize } from '../utils/format.js'

// Profile "Level" card: rank + level, an XP progress bar to the next level, the
// next reward on the horizon, and the earned-badge row. Everything is derived
// from activity, so it fills in the moment records load — no separate ledger.
export default function LevelProgressCard() {
  const { level, title, progress, xp, earnedBadges } = useLeveling()
  const pct = Math.round(progress.pct * 100)
  const nextScheme = nextSchemeUnlock(level)

  return (
    <div className="level-card card">
      <div className="row spread level-card-head">
        <div className="row" style={{ gap: 12 }}>
          <div className="level-ring" style={{ '--pct': progress.pct }}>
            <span className="level-ring-num tnum">{level}</span>
          </div>
          <div>
            <div className="level-title">{title}</div>
            <div className="small muted">
              <span className="tnum">{xp.toLocaleString()}</span> XP total
            </div>
          </div>
        </div>
        <div className="row" style={{ gap: 2 }}>
          <Link to="/leaderboard" className="btn btn-icon btn-ghost" title="Leaderboard" aria-label="Leaderboard">
            <Trophy size={16} />
          </Link>
          <button type="button" onClick={openAchievements} className="btn btn-icon btn-ghost" title="Achievements & rewards" aria-label="Achievements">
            <Award size={16} />
          </button>
        </div>
      </div>

      <div className="level-bar" role="progressbar" aria-valuenow={pct} aria-valuemin={0} aria-valuemax={100}>
        <div className="level-bar-fill" style={{ width: `${pct}%` }} />
      </div>
      <div className="row spread tiny muted">
        <span>Level {level}</span>
        <span className="tnum">{progress.toNext.toLocaleString()} XP to Level {level + 1}</span>
      </div>

      {nextScheme && (
        <div className="level-next">
          <span className="scheme-dot" style={{ background: nextScheme.swatch }} />
          <span className="small">
            Unlock the <strong>{nextScheme.label}</strong> theme at{' '}
            <span className="tnum">Level {nextScheme.unlockLevel}</span>
          </span>
        </div>
      )}

      {earnedBadges.length > 0 && (
        <button type="button" onClick={openAchievements} className="level-badges-row" title="View achievements">
          <div className="badge-chips">
            {earnedBadges.slice(0, 6).map((b) => (
              <span key={b.id} className="badge-chip" title={`${b.name} — ${b.desc}`}>
                {b.icon}
              </span>
            ))}
          </div>
          <span className="tiny muted row" style={{ gap: 2 }}>
            {pluralize(earnedBadges.length, 'badge', 'badges')} <ChevronRight size={13} />
          </span>
        </button>
      )}
    </div>
  )
}
