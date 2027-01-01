// RecordRoute: the kept record permalinks, /profile/:actor/:nsid/:rkey[/…]
// and /space/:authority/:type/:skey/:did/:nsid/:rkey[/…] (spec §6,
// data-map §5.6), sent to the screen for what the record is:
//   a tracker (the six tracker lexicons)  its page; /history its history;
//                                         /log the page with the log sheet
//                                         (P3.8); /edit[/:section] its settings
//   a challenge                           the challenge (old challenge links)
//   an entry                              the activity screen (its thread)
//   a folder                              its area page when it is yours (D-27,
//                                         screens/area/); someone else's opens
//                                         their profile (no page for others'
//                                         areas yet); the /space/… form, or a
//                                         suffix, is not found
//   anything else, or an unknown suffix   not found
// `uri` is the record's at-uri (null while a handle in the link resolves, or
// when it didn't); `uriStatus` and `retryUri` say which
// (hooks/useRecordUri#useRecordUriState), so a challenge or a check-in can
// say a handle didn't resolve instead of loading forever (a tracker, its
// settings and an area read the same state themselves).
//
// ShortRecordRoute is the same for the two short addresses,
// /challenge/:did/:rkey and /activity/:did/:rkey. The app writes a DID
// there, but a link typed or shared by hand may carry a handle, and the
// screen must be given the record's real address: what a moderator hid is
// asked of the index by DID (hooks/useModerated.js, D-64), so a page that
// went by the handle would ask about nothing and show what was hidden. A DID
// resolves at once, with no request, so the app's own links are unchanged.
import { useLocation, useParams } from 'react-router-dom'
import { useRecordUriState } from '../hooks/useRecordUri.js'
import { useResolvedActor } from '../hooks/useResolvedDid.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { recordUri } from '../utils/permalinks.js'
import { recordTarget } from './nav.js'
import { Lazy, S } from './screens.jsx'

const SHORT = { challenge: { screen: 'Challenge', nsid: TRACKER_COLLECTIONS.challenge }, activity: { screen: 'Activity', nsid: TRACKER_COLLECTIONS.entry } }

/** `kind`: 'challenge' | 'activity'. */
export function ShortRecordRoute({ kind }) {
  const { did: actor, rkey } = useParams()
  const who = useResolvedActor(actor)
  const { screen, nsid } = SHORT[kind]
  const uri = who.did && rkey ? recordUri(who.did, nsid, rkey) : null
  const status = uri ? 'ready' : who.status === 'ready' ? 'missing' : who.status
  return <Lazy screen={S[screen]} uri={uri} uriStatus={status} retryUri={who.retry} />
}

export default function RecordRoute() {
  const { pathname } = useLocation()
  const { uri, status, retry } = useRecordUriState()
  const target = recordTarget(pathname)
  return <Lazy key={target.screen} screen={S[target.screen]} uri={uri} uriStatus={status} retryUri={retry} {...(target.props || {})} />
}
