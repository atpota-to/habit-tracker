// The account level, beside a name — MULTITRACK §B.2, §J.
//
// Two words and a figure. There is no accent left to spend on a derived value
// and there are no pills, so the level reads as quiet meta beside the name it
// belongs to. The equipped-badge emoji rides in front of it as flair.
export default function LevelBadge({ level, flair, title }) {
  return (
    <span className="mt-meta mt-dim mt-nowrap" title={title ? `${title} · Level ${level}` : `Level ${level}`}>
      {flair ? <span aria-hidden="true">{flair} </span> : null}
      Level {level}
    </span>
  )
}
