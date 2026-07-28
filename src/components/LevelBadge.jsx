// The account level, as a plain text marker — not a coloured pill.
//
// GRAIN: a level is a DERIVED value (utils/leveling.js computes it from records
// nobody stores), which is exactly what `--ac` is for, so it reads in the accent
// and nothing else: no border, no fill, no radius. The optional equipped-badge
// emoji rides in front of it as flair.
export default function LevelBadge({ level, flair, title }) {
  return (
    <span className="g-num g-ac g-nowrap" title={title ? `${title} · Level ${level}` : `Level ${level}`}>
      {flair && (
        <span aria-hidden="true">{flair} </span>
      )}
      Lv {level}
    </span>
  )
}
