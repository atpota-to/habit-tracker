import { Navigate } from 'react-router-dom'
import { GoalEditor } from './GoalSettings.jsx'
import { FieldsEditor } from './StructuredSchemaSettings.jsx'
import { CategoriesEditor } from './TimeConfigSettings.jsx'
import { recordPathForUri } from '../utils/sheetRoutes.js'
import { substrateOf } from '../constants/kinds.js'

/**
 * One of a track's editors as a page — `/…/edit/:section` (goal · fields ·
 * categories), its Save in the dock (docs/multitrack.md §C.3, §G "Track
 * settings").
 *
 * `RecordEdit` hosts it: the settings page's rows LINK here
 * (`recordPathForUri(uri, 'edit/goal')` and so on), and ‹ Settings in the
 * bar is the way back. Each editor keeps its draft in page state, so leaving
 * without saving discards it, the way Cancel on the sheet did.
 *
 *   goal        the #goal object — any track but a project, whose steps are
 *               its goal (GoalSettings.jsx#GoalEditor)
 *   fields      a dataset's columns and rollups (StructuredSchemaSettings.jsx#FieldsEditor)
 *   categories  a time track's categories (TimeConfigSettings.jsx#CategoriesEditor)
 *
 * A section the track does not have falls back to the settings page itself.
 * The editor is keyed on the track, so moving from one track's editor to
 * another's starts a fresh draft.
 */
const EDITORS = {
  goal: { Editor: GoalEditor, allows: (substrate) => substrate !== 'project' },
  fields: { Editor: FieldsEditor, allows: (substrate) => substrate === 'dataset' },
  categories: { Editor: CategoriesEditor, allows: (substrate) => substrate === 'time' },
}

export default function RecordEditSection({ section, tracker, entries, uri }) {
  const editor = EDITORS[section]
  if (!editor || !tracker || !editor.allows(substrateOf(tracker))) {
    return <Navigate to={recordPathForUri(uri, 'edit')} replace />
  }
  const { Editor } = editor
  return <Editor key={tracker.uri} tracker={tracker} entries={entries} uri={uri} />
}
