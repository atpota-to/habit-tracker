// "What else it does", the landing's section under its board: what a sample
// week of tiles can't show. Three cards, each a title, a sentence and a
// three-row sample drawn as the app draws a row (a tracker's emoji on its
// tint, a person's initials, never coloured): trackers that log themselves
// from another app (the wide one, each row with the source it counts, named
// as the connection form names it), challenges, and groups (in beta, and
// said so). Then four shorter items in words (WordRows): check-ins, books
// and films, workouts and routes, agent access.
//
// The words and the samples are utils/landingFeatures.js (pure). Nothing
// here is a control: the samples are lists, read as lists. The web's
// alone: the iOS app's landing doesn't draw it (docs/ios/port/00, I-139).
import { Avatar, Card, Chip, Emoji, Icons, labelAttr } from '../../ui'
import { FEATURE_CARDS, FEATURE_NOTES } from '../../utils/landingFeatures.js'
import WordRows from './WordRows.jsx'
import s from './Features.module.css'

const NOTES = FEATURE_NOTES.map((n) => {
  const Icon = Icons[n.icon]
  return { ...n, icon: <Icon size={20} /> }
})

function SampleRow({ row }) {
  return (
    <li className={s.row}>
      {row.avatar ? (
        <Avatar name={row.avatar} initials={row.initials} size={36} />
      ) : (
        <span className={s.mark} data-label={labelAttr(row.color, 'Features')} aria-hidden="true">
          <Emoji size={20}>{row.emoji}</Emoji>
        </span>
      )}
      <span className={s.words}>
        <span className={s.name}>{row.name}</span>
        <span className={s.reading}>{row.reading}</span>
      </span>
      {row.from && (
        <Chip tone="neutral" size="sm" icon={<Icons.plug size={14} />} className={s.from}>
          <span className="sr">from </span>
          {row.from}
        </Chip>
      )}
    </li>
  )
}

export default function Features({ titleId, className }) {
  return (
    <div className={[s.features, className].filter(Boolean).join(' ')}>
      <div className={s.cards}>
        {FEATURE_CARDS.map((card, i) => {
          const headId = `${titleId}-${card.id}`
          return (
            <Card key={card.id} className={s.card} data-wide={i === 0 ? '' : undefined}>
              <div className={s.head}>
                <h3 id={headId} className={s.title}>
                  {card.title}
                  {card.tag && <span className={s.tag}>{card.tag}</span>}
                </h3>
                <p className={s.text}>{card.text}</p>
              </div>
              <ul className={s.sample} aria-label={`Sample: ${card.sample}`}>
                {card.rows.map((row) => (
                  <SampleRow key={row.id} row={row} />
                ))}
              </ul>
            </Card>
          )
        })}
      </div>
      <WordRows words={NOTES} layout="columns" className={s.notes} />
    </div>
  )
}
