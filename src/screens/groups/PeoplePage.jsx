// All of a group's people of one kind (not drawn; spec §6 "A group", §10.77),
// a page further in from the few its own page shows, where See all leads:
// everyone in it (GroupMembers.jsx) and everyone waiting to join it
// (GroupRequests.jsx). A search by name or handle
// (utils/groupMembers.js#findMembers), how many there are, then the rows as
// the group's page draws them. Only names already asked for are searched:
// nothing typed leaves the device.
//
//   <PeoplePage screen="group-members" title="Members" group={ref} name={name}
//     search="Search members" placeholder="Name or handle" rows={rows} ready={ready}
//     count={membersLine} failed={failed} retry={retry} …>
//     {(found, { describedBy, labelledBy }) => <MemberRows rows={found} … />}
//   </PeoplePage>
//
// Until `ready` it is the page's loading shape, `loading` rows long. `net` is
// said over the rows while the connection is down; `none` stands in for the
// rows where there is nobody.
import { useDeferredValue, useId, useMemo, useRef, useState } from 'react'
import { Navigate, useLocation } from 'react-router-dom'
import { Button, Card, Empty, Icons, SearchField, SubColumn } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { useNoTabBar } from '../../app/usePageFoot.js'
import { FIRST_OF_VISIT, groupPagePath, isPushed, useBack } from '../../app/nav.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { findMembers, nobodyWords } from '../../utils/groupMembers.js'
import { isSpaceUri } from '../../utils/spaceUri.js'
import ReadFailed from '../friends/ReadFailed.jsx'
import { PeopleLoading } from './members.jsx'
import s from './Groups.module.css'
import m from './PeoplePage.module.css'

/** The group's own page in this one's place. `children`, this page's loading shape, keep the screen until that one is here to draw. */
export function ToTheGroup({ group, children }) {
  const location = useLocation()
  return (
    <>
      <Navigate to={groupPagePath(group)} replace state={isPushed(location) ? undefined : FIRST_OF_VISIT} />
      {children}
    </>
  )
}

export default function PeoplePage({
  screen,
  title,
  group,
  name,
  search,
  placeholder,
  rows = [],
  ready = false,
  loading = 6,
  loadingWords,
  count,
  failed = false,
  failedWords,
  offlineWords,
  retry,
  net = '',
  none,
  foot,
  sheets,
  children,
}) {
  const titleId = useId()
  const netId = useId()
  const back = useBack(groupPagePath(group), name || (isSpaceUri(group) ? 'The circle' : 'The group'))
  const tabbar = useNoTabBar()
  const phone = useIsMobile()
  const [query, setQuery] = useState('')
  const field = useRef(null)
  // The field keeps up with the typing; a long list follows.
  const asked = useDeferredValue(query).trim()
  const found = useMemo(() => findMembers(rows, asked), [rows, asked])

  let body
  if (failed) {
    body = (
      <ReadFailed onRetry={retry} offline={offlineWords} className={s.line}>
        {failedWords}
      </ReadFailed>
    )
  } else if (!ready) {
    body = <PeopleLoading label={loadingWords} count={loading} />
  } else if (!rows.length && none) {
    body = none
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
    body = children?.(found, { describedBy: net ? netId : undefined, labelledBy: titleId })
  }
  const empty = ready && !rows.length && !!none

  return (
    <Screen name={screen} labelledBy={titleId} data-tabbar={tabbar}>
      <SubColumn>
        <ScreenHeader back={back} title={title} titleId={titleId} />
        <ScreenBody>
          {!failed && !empty && (
            <SearchField
              ref={field}
              label={search}
              placeholder={placeholder}
              size={phone ? 'md' : 'sm'}
              kbd="/"
              data-shortcut="search"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              onClear={() => setQuery('')}
            />
          )}
          <p className={m.count} role="status">
            {ready && !empty && (found.length > 0 || !asked) ? count(found.length, !!asked) : ''}
          </p>
          <p id={netId} className={m.net} role="status">
            {ready ? net : ''}
          </p>
          {phone || !ready || !found.length ? body : <Card pad="list">{body}</Card>}
          {ready && foot}
        </ScreenBody>
      </SubColumn>
      {sheets}
    </Screen>
  )
}
