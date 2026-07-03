import VocabularyEditor from './VocabularyEditor.jsx'

// Step-2 config fragment for a List tracker. Note/composer need no config (just a
// help line); choice reveals the vocabulary editor. Writes into the draft `config`
// bag via `patch(partial)`.
const HELP = {
  note: 'A one-line inline write box — jot quick lines through the day. Reads newest-first as a timeline.',
  composer: 'A full journal entry: optional title, a long body, and up to 4 photos. Great for a garden log, a diary, or progress pics.',
}

export default function ListInputConfig({ inputMethod, config, patch }) {
  if (inputMethod === 'choice') {
    return (
      <div className="field">
        <label>Choices</label>
        <VocabularyEditor value={config.vocabulary || []} onChange={(v) => patch({ vocabulary: v })} />
        <p className="tiny muted" style={{ marginTop: 6 }}>
          Each entry records one of these labels. The native view is a distribution (“42% run, 30% rest”).
        </p>
      </div>
    )
  }
  return (
    <p className="tiny muted" style={{ margin: 0 }}>
      {HELP[inputMethod] || HELP.note}
    </p>
  )
}
