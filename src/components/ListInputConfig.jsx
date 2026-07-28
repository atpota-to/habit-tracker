import VocabularyEditor from './VocabularyEditor.jsx'
import Field from './grain/Field.jsx'

// Config fragment for a List tracker. Note/composer need no config (just a help
// line); choice reveals the vocabulary editor. Writes into the draft `config`
// bag via `patch(partial)`.
const HELP = {
  note: 'A one-line inline write box: jot quick lines through the day. Reads newest-first as a timeline.',
  composer: 'A full journal entry: optional title, a long body, and up to 4 photos. Great for a garden log, a diary, or progress pics.',
}

export default function ListInputConfig({ inputMethod, config, patch }) {
  if (inputMethod === 'choice') {
    return (
      <Field label="Choices" hint="Each entry records one of these labels. The native view is a distribution (“42% run, 30% rest”).">
        <VocabularyEditor value={config.vocabulary || []} onChange={(v) => patch({ vocabulary: v })} />
      </Field>
    )
  }
  return <p className="g-lede">{HELP[inputMethod] || HELP.note}</p>
}
