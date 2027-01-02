// Groups we host (/settings/groups; D-70): the groups on the group host we
// run, and how many people are in each, for whoever looks after it. Its row is
// drawn on Admin (D-71) for a moderator or an admin alone, and the server answers
// nobody else: an address typed by hand says so.
//
// It counts people and nothing more. Who is in a group, who runs it and what
// they share never leave the host, so the page can't say it, and the note at
// its foot says that. A group's name and picture show only where the group
// lets anyone read its profile (read as this person, straight from the group);
// any other is called by its address, which is public. A row opens the group's
// page, where this person sees what any stranger would.
//
// It changes nothing: taking a group down is done on the host
// (group-host/README.md, "Running it").
import { useEffect, useId, useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import { Avatar, Button, Empty, Icons, List, ListRow, Loading, Segmented, SkeletonRow, SubColumn } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { groupPagePath } from '../../app/nav.js'
import { useGroupAvatar } from '../../hooks/useAtGroups.js'
import { useHostedGroups } from '../../hooks/useHostedGroups.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useSteps } from '../../hooks/useSteps.js'
import { useYouBack } from '../../hooks/useYouBack.js'
import { loadProfiles, useGroupStore } from '../../state/groupStore.js'
import { useOnline } from '../../state/syncStore.js'
import { HOSTED_EMPTY, HOSTED_NOTE, HOSTED_ORDERS, HOSTED_ROW, countedWords, hostedFigures, hostedRow, sortHosted, uncountedWords } from '../../utils/hostedGroups.js'
import s from './Settings.module.css'
import h from './HostedGroups.module.css'

function Row({ group, about, now, rowRef }) {
  const avatar = useGroupAvatar(group.did, about?.avatar)
  const row = hostedRow(group, about?.displayName, now)
  return (
    <ListRow
      ref={rowRef}
      title={row.title}
      subtitle={row.subtitle || undefined}
      value={row.value || undefined}
      leading={<Avatar name={row.title.replace(/^@/, '')} src={avatar || undefined} size={40} />}
      href={row.opens ? groupPagePath(group.address || group.did) : undefined}
      linkAs={row.opens ? Link : undefined}
    />
  )
}

function Groups({ view, now }) {
  const headingId = useId()
  const store = useGroupStore()
  const [order, setOrder] = useState('newest')
  const ready = view.counts === 'ready'
  const sorted = useMemo(() => sortHosted(view.groups, ready ? order : 'newest'), [view.groups, ready, order])
  const [drawn, last] = useSteps(sorted.length)
  const shown = useMemo(() => sorted.slice(0, drawn), [sorted, drawn])
  // A name is asked for as its row is drawn, and only of a group that is on and says its profile is anyone's to read.
  useEffect(() => {
    // (Which groups this person is in may have failed to load: that's another question.)
    if (store.status === 'ready' || store.status === 'error') loadProfiles(shown.filter((g) => g.named && g.state === 'on').map((g) => g.did))
  }, [shown, store.status])
  return (
    <>
      {ready && sorted.length > 1 && <Segmented kind="filter" label="Order" value={order} onChange={setOrder} items={HOSTED_ORDERS} />}
      <div className={s.panel}>
        <h2 id={headingId} className="sr">
          The groups
        </h2>
        <List labelledBy={headingId}>
          {shown.map((g, i) => (
            <Row key={g.did} group={g} about={store.groups[g.did]?.profile?.about} now={now} rowRef={i === drawn - 1 ? last : undefined} />
          ))}
        </List>
      </div>
    </>
  )
}

export default function HostedGroups() {
  const back = useYouBack('admin')
  const titleId = useId()
  const online = useOnline()
  const now = useMinute()
  const { status, view, reload } = useHostedGroups()
  const [again, setAgain] = useState(0)
  const [retrying, setRetrying] = useState(false)

  // A read that failed for want of a connection is asked again once there is one.
  useEffect(() => {
    if (online && status === 'failed') reload()
  }, [online]) // eslint-disable-line react-hooks/exhaustive-deps

  const retry = async () => {
    if (retrying) return
    setRetrying(true)
    await reload()
    setRetrying(false)
    setAgain((n) => n + 1)
  }
  const tryAgain = (size) =>
    online === false ? undefined : (
      <Button variant="secondary" size={size} busy={retrying} busyLabel="Loading" onClick={retry}>
        Try again
      </Button>
    )

  let body
  if (status === 'wait') {
    body = (
      <Loading label="Loading the groups">
        <div className={s.panel}>
          <SkeletonRow />
          <SkeletonRow />
          <SkeletonRow />
        </div>
      </Loading>
    )
  } else if (status === 'failed') {
    body = (
      <Empty key={again} title={HOSTED_EMPTY.failed.title} icon={<Icons.alert size={22} />} live action={tryAgain()}>
        {online === false ? HOSTED_EMPTY.failed.offline : HOSTED_EMPTY.failed.body}
      </Empty>
    )
  } else if (status !== 'ready' || !view.groups.length) {
    const words = HOSTED_EMPTY[status === 'ready' ? 'none' : status]
    body = (
      <Empty title={words.title} icon={status === 'denied' ? <Icons.lock size={22} /> : <Icons.people size={22} />} live>
        {words.body}
      </Empty>
    )
  } else {
    const figures = hostedFigures(view, now)
    const uncounted = uncountedWords(view.counts)
    body = (
      <div className={s.stack}>
        <ul role="list" className={h.figures}>
          {figures.map((f) => (
            <li key={f.key} className={h.figure}>
              <span className={h.label}>{f.label}</span>
              <span className={h.value}>{f.value}</span>
              {f.note && <span className={h.note}>{f.note}</span>}
            </li>
          ))}
        </ul>
        {uncounted && (
          <div className={s.sheetExtra} role="status">
            <p className={s.sheetNote}>{uncounted}</p>
            {view.counts === 'failed' && <div>{tryAgain('sm')}</div>}
          </div>
        )}
        <Groups view={view} now={now} />
        <p className={s.sheetNote}>{[HOSTED_NOTE, countedWords(view, now)].filter(Boolean).join(' ')}</p>
      </div>
    )
  }

  return (
    <Screen name="hosted-groups" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader title={HOSTED_ROW} back={back} titleId={titleId} />
        <ScreenBody>{body}</ScreenBody>
      </SubColumn>
    </Screen>
  )
}
