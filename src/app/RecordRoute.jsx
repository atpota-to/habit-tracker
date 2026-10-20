// RecordRoute: the kept record permalinks, /profile/:actor/:nsid/:rkey[/…]
// and /space/:authority/:type/:skey/:did/:nsid/:rkey[/…] (spec §6,
// data-map §5.6), sent to the screen for what the record is:
//   a tracker (the six tracker lexicons)  its page; /history its history;
//                                         /log the page with the log sheet
//                                         (P3.8); /edit[/:section] its settings
//   a challenge                           the challenge (old challenge links)
//   an entry                              the activity screen (its thread)
//   a folder                              no screen (D-13): Trackers, grouped by folder
//   anything else, or an unknown suffix   not found
// `uri` is the record's at-uri (null while a handle in the link resolves, or
// when it didn't); `uriStatus` and `retryUri` say which
// (hooks/useRecordUri#useRecordUriState), so a challenge or a check-in can
// say a handle didn't resolve instead of loading forever (a tracker and its
// settings read the same state themselves).
import { Navigate, useLocation } from 'react-router-dom'
import { useRecordUriState } from '../hooks/useRecordUri.js'
import { recordTarget } from './nav.js'
import { Lazy, S } from './screens.jsx'

export default function RecordRoute() {
  const { pathname } = useLocation()
  const { uri, status, retry } = useRecordUriState()
  const target = recordTarget(pathname)
  if (target.redirect) return <Navigate to={target.redirect} replace />
  return <Lazy key={target.screen} screen={S[target.screen]} uri={uri} uriStatus={status} retryUri={retry} {...(target.props || {})} />
}
