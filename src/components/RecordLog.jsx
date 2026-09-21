import { useParams } from 'react-router-dom'
import PageFrame from './PageFrame.jsx'
import Empty from './mt/Empty.jsx'
import Btn from './mt/Btn.jsx'
import LogComposerSheet from './LogComposerSheet.jsx'
import FormComposerSheet from './FormComposerSheet.jsx'
import TimeEntrySheet from './TimeEntrySheet.jsx'
import GameScorecardSheet from './GameScorecardSheet.jsx'
import { useClosePage } from '../hooks/useClosePage.js'
import { composerForCollection } from '../utils/sheetRoutes.js'

// `/profile/:actor/:nsid/:rkey/log` — the composer that writes to a record,
// chosen by its collection (docs/multitrack.md §H): a list takes a note, a
// dataset a row, a time track a session, a game a match. A number track has
// no composer here — its past days are written from its history page.
export default function RecordLog() {
  const { nsid } = useParams()
  const close = useClosePage('/')
  const kind = composerForCollection(nsid)
  if (kind === 'formComposer') return <FormComposerSheet />
  if (kind === 'timeEntry') return <TimeEntrySheet />
  if (kind === 'scorecard') return <GameScorecardSheet />
  if (kind === 'logComposer') return <LogComposerSheet />
  return (
    <PageFrame title="Nothing to write" back="Back" onClose={close}>
      <Empty
        title="Nothing to write here"
        copy="This record does not take entries from a composer. A number track's past days are written from its history."
        action={<Btn onClick={close}>Back</Btn>}
      />
    </PageFrame>
  )
}
