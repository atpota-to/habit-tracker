// A record permalink whose handle didn't resolve to an account
// (hooks/useRecordUri#useRecordUriState, which app/RecordRoute.jsx hands a
// challenge or a check-in as `uriStatus`): no account has that handle, the
// lookup needs a connection, or it didn't answer (Try again asks again). The
// words are the tracker page's (screens/tracker/Tracker.jsx#Unresolved).
import MissingRecord from '../shared/MissingRecord.jsx'

/** Is `status` one this state says (not 'ready', not still 'resolving')? */
export const unresolved = (status) => status === 'missing' || status === 'offline' || status === 'failed'

/**
 * @param {{ status: 'missing'|'offline'|'failed', retry?: Function, what: string,
 *   action?: React.ReactNode }} props  `what` names the record ("challenge",
 *   "check-in"); `action` is a way on, offered when no account has the handle.
 */
export default function UnresolvedLink({ status, retry, what, action }) {
  const why = status === 'offline' ? 'offline' : status === 'failed' ? 'failed' : 'gone'
  const title = why === 'gone' ? 'No account has that handle' : why === 'offline' ? `This ${what} needs a connection` : `This ${what} didn’t load`
  return (
    <MissingRecord why={why} title={title} live onRetry={why === 'failed' ? retry : undefined} action={why === 'gone' ? action : undefined}>
      {why === 'gone' ? 'The link may be mistyped, or the handle may have changed.' : why === 'offline' ? 'It opens once you’re back online.' : undefined}
    </MissingRecord>
  )
}
