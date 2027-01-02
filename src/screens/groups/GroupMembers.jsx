// Everyone in a group (not drawn; spec §6 "A group", §10.77), at
// /friends/groups/members?group=<…>, opened by See all over the few a group's
// own page shows. Both kinds of group: an Atmosphere Group by its handle or
// DID, a private group by its space URI.
//
// A search by name, handle or role (utils/groupMembers.js#findMembers), then
// the rows as the group's page draws them, whoever runs it first, with the
// same three dots for whoever may change who is in it (members.jsx). Only
// names already asked for are searched: nothing typed leaves the device.
//
// Whatever leaves nobody to list (it isn't a group of yours, it couldn't be
// found, only its owner may see who is in it) is the group's page to say, so
// this one gives way to it.
import { useDeferredValue, useId, useMemo, useRef, useState } from 'react'
import { Navigate, useLocation, useSearchParams } from 'react-router-dom'
import { Button, Card, Empty, Icons, SearchField, SubColumn } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { useNoTabBar } from '../../app/usePageFoot.js'
import { FIRST_OF_VISIT, GROUPS_PATH, groupPagePath, isPushed, useBack } from '../../app/nav.js'
import { useGroupStore } from '../../state/groupStore.js'
import { useOnline } from '../../state/syncStore.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useAtGroup } from '../../hooks/useAtGroups.js'
import { useGroup } from '../../hooks/useGroups.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { groupName, membersRead } from '../../utils/atgroups.js'
import { findMembers, membersLine, nobodyWords } from '../../utils/groupMembers.js'
import { isSpaceUri, parseSpaceUri } from '../../utils/spaceUri.js'
import ReadFailed from '../friends/ReadFailed.jsx'
import { MemberRows, MembersLoading, WHO_NEEDS_NET, useAtMembers, useMemberRows, usePrivateMembers } from './members.jsx'
import s from './Groups.module.css'
import m from './GroupMembers.module.css'

export default function GroupMembers() {
  const [params] = useSearchParams()
  const group = params.get('group')
  if (!group) return <Navigate to={GROUPS_PATH} replace />
  return isSpaceUri(group) ? <OfPrivateGroup key={group} uri={group} /> : <OfAtGroup key={group} groupRef={group} />
}

function OfAtGroup({ groupRef }) {
  const { session } = useAuth()
  const store = useGroupStore()
  const offline = useOnline() === false
  const { did, status, entry, member, abilities, retry } = useAtGroup(groupRef, { held: true })
  const name = groupName(entry?.profile, entry?.handle)
  const members = useAtMembers({ groupDid: did, name, roster: entry?.roster, abilities, signedIn: !!entry?.session?.signedIn, offline })
  const outside = store.status === 'off' || status === 'notfound' || entry?.rosterState === 'closed' || (!!entry?.roster && !member)
  if (outside) return <ToTheGroup group={groupRef} members={members} />
  return (
    <Page
      group={groupRef}
      name={entry?.profile || entry?.handle ? name : ''}
      members={members}
      myDid={session?.did || null}
      offline={offline}
      ready={membersRead(entry)}
      failed={!membersRead(entry) && (entry?.rosterState === 'error' || ['error', 'closed'].includes(entry?.membersState))}
      retry={retry}
      roles
      partial={!!entry?.partial}
    />
  )
}

function OfPrivateGroup({ uri }) {
  const { session } = useAuth()
  const myDid = session?.did || null
  const offline = useOnline() === false
  const { group, called, status, membersLoaded, retry } = useGroup(uri, undefined, { challenges: false })
  const authority = parseSpaceUri(uri)?.authority || null
  const owner = !!myDid && authority === myDid
  const members = usePrivateMembers({ uri, name: called || 'A private group', memberList: group?.memberList, authority, owner, offline })
  const unread = membersLoaded && !group?.memberList
  if (group ? unread && !owner : status !== 'idle' && status !== 'checking') return <ToTheGroup group={uri} members={members} />
  return <Page group={uri} name={called} members={members} myDid={myDid} offline={offline} ready={!!group?.memberList} failed={!!group && unread} retry={retry} />
}

/** The group's own page in this one's place, which keeps its loading shape until that one is here to draw. */
function ToTheGroup({ group, members }) {
  const location = useLocation()
  return (
    <>
      <Navigate to={groupPagePath(group)} replace state={isPushed(location) ? undefined : FIRST_OF_VISIT} />
      <Page group={group} members={members} ready={false} />
    </>
  )
}

function Page({ group, name, members, myDid, offline, ready, failed = false, retry, roles = false, partial = false }) {
  const titleId = useId()
  const netId = useId()
  const back = useBack(groupPagePath(group), name || 'The group')
  const tabbar = useNoTabBar()
  const phone = useIsMobile()
  const [query, setQuery] = useState('')
  const field = useRef(null)
  // The field keeps up with the typing; a long list follows.
  const asked = useDeferredValue(query).trim()
  const { rows, named } = useMemberRows(members.list, myDid)
  const found = useMemo(() => findMembers(rows, asked), [rows, asked])
  const here = ready && named
  const changes = here && rows.some((r) => members.menuFor(r).length > 0)

  let body
  if (failed) {
    body = (
      <ReadFailed onRetry={retry} offline="The members need a connection." className={s.line}>
        Couldn’t load the members.
      </ReadFailed>
    )
  } else if (!here) {
    body = <MembersLoading count={ready ? rows.length : 6} />
  } else if (!found.length && asked) {
    body = (
      <Empty
        icon={<Icons.search size={22} />}
        title={nobodyWords(asked)}
        live
        action={
          <Button
            variant="secondary"
            onClick={() => {
              setQuery('')
              field.current?.focus()
            }}
          >
            Clear search
          </Button>
        }
      />
    )
  } else {
    body = <MemberRows rows={found} menuFor={members.menuFor} describedBy={offline ? netId : undefined} labelledBy={titleId} />
  }

  return (
    <Screen name="group-members" labelledBy={titleId} data-tabbar={tabbar}>
      <SubColumn>
        <ScreenHeader back={back} title="Members" titleId={titleId} />
        <ScreenBody>
          {!failed && (
            <SearchField
              ref={field}
              label="Search members"
              placeholder={roles ? 'Name, handle or role' : 'Name or handle'}
              size={phone ? 'md' : 'sm'}
              kbd="/"
              data-shortcut="search"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              onClear={() => setQuery('')}
            />
          )}
          <p className={m.count} role="status">
            {here && (found.length > 0 || !asked) ? membersLine(found.length, !!asked) : ''}
          </p>
          <p id={netId} className={m.net} role="status">
            {offline && changes ? WHO_NEEDS_NET : ''}
          </p>
          {phone || !here || !found.length ? body : <Card pad="list">{body}</Card>}
          {here && partial && <p className={s.line}>Some members’ servers didn’t answer, so someone may be missing.</p>}
        </ScreenBody>
      </SubColumn>
      {members.sheets}
    </Screen>
  )
}
