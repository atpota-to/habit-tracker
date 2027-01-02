// Everyone waiting to join an Atmosphere Group (not drawn; spec §6 "A group",
// §10.77), at /friends/groups/requests?group=<handle or DID>, opened by See
// all over the few the group's own page shows. A search by name or handle,
// then the rows as that page draws them, newest first, each message whole,
// with Let in and Turn down (requests.jsx, in PeoplePage.jsx's page).
//
// Only for whoever may let people in and is signed in as the group: for
// anyone else, and wherever the group can't be read, the group's page has the
// words, so this one gives way to it.
import { useEffect, useState } from 'react'
import { Navigate, useSearchParams } from 'react-router-dom'
import { Empty, Icons } from '../../ui'
import { GROUPS_PATH } from '../../app/nav.js'
import { loadSession, useGroupStore } from '../../state/groupStore.js'
import { useOnline } from '../../state/syncStore.js'
import { useAtGroup } from '../../hooks/useAtGroups.js'
import { groupName } from '../../utils/atgroups.js'
import { waitingLine } from '../../utils/groupMembers.js'
import { isSpaceUri } from '../../utils/spaceUri.js'
import PeoplePage, { ToTheGroup } from './PeoplePage.jsx'
import { ANSWER_NEEDS_NET, LOADING_REQUESTS, NOBODY_WAITING, RequestRows, useRequestRows, useRequests } from './requests.jsx'

const PAGE = { screen: 'group-requests', title: 'Waiting to join', search: 'Search the people waiting', placeholder: 'Name or handle', loadingWords: LOADING_REQUESTS }

export default function GroupRequests() {
  const [params] = useSearchParams()
  const group = params.get('group')
  if (!group) return <Navigate to={GROUPS_PATH} replace />
  // A private group is asked for nothing: its owner adds people.
  if (isSpaceUri(group)) return <Elsewhere group={group} />
  return <Waiting key={group} group={group} />
}

const Elsewhere = ({ group }) => (
  <ToTheGroup group={group}>
    <PeoplePage {...PAGE} group={group} />
  </ToTheGroup>
)

function Waiting({ group }) {
  const store = useGroupStore()
  const offline = useOnline() === false
  const { did, status, entry, member, abilities, retry } = useAtGroup(group, { held: true })
  const session = entry?.session
  const unasked = useUnaskedSession(did, !!abilities.admit && !session)
  const may = !!member && !!abilities.admit && !!session?.signedIn
  const requests = useRequests({ groupDid: did, entry, may })
  const { rows, named } = useRequestRows(may ? requests.list : null)
  const unread = entry?.rosterState === 'error' && !entry?.roster
  const outside =
    store.status === 'off' || status === 'notfound' || entry?.rosterState === 'closed' || (!!entry?.roster && !(member && abilities.admit)) || (!!session && !session.signedIn) || unasked || requests.refused
  if (outside) return <Elsewhere group={group} />
  return (
    <PeoplePage
      {...PAGE}
      group={group}
      name={entry?.profile || entry?.handle ? groupName(entry?.profile, entry?.handle) : ''}
      rows={rows}
      ready={may && !!requests.list && named}
      loading={rows.length || undefined}
      count={waitingLine}
      failed={unread || requests.failed}
      failedWords="Couldn’t load the requests."
      offlineWords="Requests need a connection."
      retry={unread ? retry : requests.retry}
      net={offline && rows.length ? ANSWER_NEEDS_NET : ''}
      none={<Empty icon={<Icons.people size={22} />} title={NOBODY_WAITING} />}
    >
      {(found, { describedBy, labelledBy }) => <RequestRows rows={found} groupDid={did} offline={offline} describedBy={describedBy} labelledBy={labelledBy} />}
    </PeoplePage>
  )
}

/** Whether you are signed in as the group was asked, and nobody could say. */
function useUnaskedSession(did, due) {
  const [unasked, setUnasked] = useState(false)
  useEffect(() => {
    if (!did || !due) return undefined
    let alive = true
    loadSession(did).then((session) => alive && !session && setUnasked(true))
    return () => {
      alive = false
    }
  }, [did, due])
  return unasked
}
