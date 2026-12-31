// A short list of words as rows: a word with its icon, a sentence or two
// beside it, and an optional quieter line after that. The landing's lists
// of words are drawn with it: the three visibility words (DataLevels.jsx),
// what the iPhone and iPad app adds (IosSoon.jsx) and the shorter items
// under "What else it does" (Features.jsx).
//
//   <WordRows words={WORDS} />                    rows, a hairline between
//   <WordRows words={WORDS} layout="columns" />   from 1000px side by side, from 1160px on the board's four columns
//
// `words`: [{ id, icon, word, text, more? }]. A list of terms (dl), so each
// word is read with its sentence; nothing in it is a control.
import s from './WordRows.module.css'

export default function WordRows({ words, layout = 'rows', className }) {
  return (
    <dl className={[s.list, className].filter(Boolean).join(' ')} data-layout={layout}>
      {words.map((d) => (
        <div key={d.id} className={s.row}>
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
