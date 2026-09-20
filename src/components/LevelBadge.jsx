// The account level, beside a name — MULTITRACK §B.2, §J, Profile.dc.html's
// counts line ("**Level 14** · Ambassador").
//
// Two words and a figure. There is no accent left to spend on a derived value
// and there are no pills, so the level reads as the figure it is — 600,
// tabular, in ink — and the rank word beside it stays dim. The equipped-badge
// emoji rides in front of it as flair (the one emoji §J allows beside a name:
// it is content, the reward the user chose to wear).
export default function LevelBadge({ level, flair, title }) {
  return (
    <span className="mt-nowrap" title={title ? `${title} · Level ${level}` : `Level ${level}`}>
      {flair ? <span aria-hidden="true">{flair} </span> : null}
      <span className="mt-num">Level {level}</span>
    </span>
  )
}
