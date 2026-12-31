// A short list of words as cards: a word with its icon, a sentence or two
// under it, and an optional quieter line after that. The landing's two
// lists are drawn with it: the three visibility words (DataLevels.jsx) and
// what the iPhone and iPad app adds (IosSoon.jsx).
//
//   <WordCards words={WORDS} />                    a stack of sunken cards (a phone)
//   <WordCards words={WORDS} layout="landing" />   on desktop, three surface cards in a row
//
// `words`: [{ id, icon, word, text, more? }].
import s from './WordCards.module.css'

export default function WordCards({ words, layout = 'stack', className }) {
  return (
    <dl className={[s.cards, className].filter(Boolean).join(' ')} data-layout={layout}>
      {words.map((d) => (
        <div key={d.id} className={s.card}>
          <dt>
            <span className={s.icon} aria-hidden="true">
              {d.icon}
            </span>
            {d.word}
          </dt>
          <dd>
            {d.text}
            {d.more && <span className={s.more}>{d.more}</span>}
          </dd>
        </div>
      ))}
    </dl>
  )
}
