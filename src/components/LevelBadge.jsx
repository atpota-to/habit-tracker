// Compact level chip ("Lv 12"), optionally with the user's equipped emoji flair.
// Used beside the profile name. Colors come from --color-* tokens only.
export default function LevelBadge({ level, flair, title }) {
  return (
    <span className="level-badge" title={title ? `${title} · Level ${level}` : `Level ${level}`}>
      {flair && <span className="level-badge-flair">{flair}</span>}
      <span className="level-badge-lv">Lv {level}</span>
    </span>
  )
}
