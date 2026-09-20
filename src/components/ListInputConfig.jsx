import VocabularyEditor from './VocabularyEditor.jsx'
import Words from './mt/Words.jsx'
import { Field } from './mt/Field.jsx'

/**
 * The list fragment of step 2. A list is either written or picked:
 *
 *  - note      one line, jotted from the foot of the track
 *  - composer  a title, a page and up to four photos
 *  - choice    one of your own words, from a vocabulary
 *
 * `note` and `composer` are the same shape of mark, so step 1 offers them as
 * one option ("Notes — a line or a page") and the difference is asked here as
 * a word row. The row only appears when the caller can change the input
 * method; the league wizard, which fixes it, simply does not pass
 * `onInputMethod`.
 *
 * Writes into the draft `config` bag through `patch(partial)`.
 */
const WRITE_AS = [
  { id: 'note', label: 'One line' },
  { id: 'composer', label: 'A page' },
]

export default function ListInputConfig({ inputMethod, config, patch, onInputMethod }) {
  if (inputMethod === 'choice') {
    return (
      <div className="mt-ed-block">
        <div className="mt-caps--s mt-mb-1">Choices</div>
        <VocabularyEditor value={config.vocabulary || []} onChange={(v) => patch({ vocabulary: v })} />
        <p className="mt-note">
          Every entry records one of these words. The track reads as a distribution — 42% run, 30% rest.
        </p>
      </div>
    )
  }

  if (onInputMethod) {
    return (
      <Field
        k="Write as"
        as="div"
        note={
          inputMethod === 'composer'
            ? 'A title, a long body and up to four photos, written in a composer.'
            : 'One line at a time, jotted straight from the foot of the track.'
        }
      >
        <Words ariaLabel="Write as" value={inputMethod === 'composer' ? 'composer' : 'note'} onChange={onInputMethod} options={WRITE_AS} />
      </Field>
    )
  }

  return (
    <p className="mt-copy mt-dim">
      {inputMethod === 'composer'
        ? 'A title, a long body and up to four photos per entry.'
        : 'One line at a time, timestamped. The lane draws a flag per entry.'}
    </p>
  )
}
