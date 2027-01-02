// Admin (/settings/admin; plan P45, D-71; no artboard: spec §6 "Admin"): the
// app's own side, one page for whoever looks after it, reached from the one
// Admin row in Settings. Its sections, each drawn only for who may open it:
//
//   Moderation                the reports waiting (a moderator; Moderation.jsx)
//   Groups we host            how many people are in each (either, where the
//                             host is ours; HostedGroups.jsx)
//   People with full access   who doesn't pay (an admin; Access.jsx)
//   Usage                     how much the app is used (an admin): a tile a
//                             measure, drawn as the board draws a tracker,
//                             each opening its own page (Usage.jsx), then who
//                             logged the most and everything there is so far
//
// Moderators and admins are two lists on purpose (D-55, D-66), so an account
// may see one part and not the other. What is drawn here is only what to
// offer: the server asks who it is at every call. Anyone else who types the
// address is told so, and nothing is read for them.
//
// `?by=` (day, week, month) is the period every tile, its bars and the list
// under them are about. A failed read says so, never a page of zeros (rule 9).
import { useEffect, useId, useMemo, useState } from 'react'
import { Link, useLocation, useSearchParams } from 'react-router-dom'
import { Avatar, Board, Button, DotLine, Empty, Icons, List, ListRow, Loading, MiniBars, Section, Segmented, Skeleton, SkeletonRow, SubColumn, Tile } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { ACCESS_PATH, HOSTED_GROUPS_PATH, MODERATION_PATH, profilePath, usagePath } from '../../app/nav.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useModerator } from '../../hooks/useModerator.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useSupportPlaces } from '../../hooks/useSupportPitch.js'
import { useUsage } from '../../hooks/useUsage.js'
import { FromAdminLink, useYouBack } from '../../hooks/useYouBack.js'
import { useOnline } from '../../state/syncStore.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { ACCESS_ROW } from '../../utils/fullAccess.js'
import { HOSTED_ROW, hostedRowShown } from '../../utils/hostedGroups.js'
import { MOD_ROW, reportsWord } from '../../utils/moderator.js'
import {
  TOP_SHOWN,
  USAGE_FAILED,
  USAGE_MEASURES,
  USAGE_OFF,
  USAGE_PERIODS,
  topEmpty,
  topPeople,
  topTitle,
  totalsLine,
  usageFoot,
  usagePeriod,
  usageTiles,
} from '../../utils/usage.js'
import { ADMIN_ONLY, ADMIN_ROW, blockedAccountWords } from '../../utils/youSettings.js'
import s from './Settings.module.css'
import a from './Admin.module.css'

/** The period on the address, and the way to change it that keeps where the page was opened from. */
export function usePeriod() {
  const location = useLocation()
  const [params, setParams] = useSearchParams()
  const by = usagePeriod(params.get('by'))
  const setBy = (next) => setParams({ by: next }, { replace: true, state: location.state })
  return [by, setBy]
}

/** What stands in for figures that aren't there: the server's no, no migration, or a read that failed. */
export function UsageState({ status, reload }) {
  const online = useOnline()
  const [again, setAgain] = useState(0)
  const [busy, setBusy] = useState(false)
  // A read that failed for want of a connection is asked again once there is one.
  useEffect(() => {
    if (online && status === 'failed') reload()
  }, [online]) // eslint-disable-line react-hooks/exhaustive-deps
  if (status === 'denied' || status === 'off') {
    const w = status === 'denied' ? ADMIN_ONLY : USAGE_OFF
    return (
      <Empty title={w.title} icon={status === 'denied' ? <Icons.lock size={22} /> : <Icons.alert size={22} />} live>
        {w.body}
      </Empty>
    )
  }
  const retry = async () => {
    setBusy(true)
    await reload()
    setBusy(false)
    setAgain((n) => n + 1)
  }
  return (
    <Empty
      key={again}
      title={USAGE_FAILED.title}
      icon={<Icons.alert size={22} />}
      live
      action={
        online === false ? undefined : (
          <Button variant="secondary" busy={busy} busyLabel="Loading" onClick={retry}>
            Try again
          </Button>
        )
      }
    >
      {online === false ? USAGE_FAILED.offline : USAGE_FAILED.online}
    </Empty>
  )
}

function TopPeople({ usage, by }) {
  const [all, setAll] = useState(false)
  const people = useMemo(() => topPeople(usage, by), [usage, by])
  const shown = all ? people : people.slice(0, TOP_SHOWN)
  const profiles = useProfiles(people.map((p) => p.did))
  const byDid = useMemo(() => new Map(profiles.map((p) => [p.did, p])), [profiles])
  return (
    <Section title={topTitle(by)} className={s.panel}>
      {people.length ? (
        <>
          <List label={topTitle(by)}>
            {shown.map(({ did, value, sub }) => {
              const p = byDid.get(did)
              const w = blockedAccountWords(did, p)
              return (
                <ListRow
                  key={did}
                  title={w.name}
                  subtitle={sub}
                  value={value}
                  leading={<Avatar name={p?.displayName || p?.handle || ''} initials={w.initials} src={p?.avatar || undefined} size={40} />}
                  href={profilePath(did)}
                  linkAs={Link}
                />
              )
            })}
          </List>
          {people.length > shown.length && (
            <div className={a.more}>
              <Button variant="text" size="sm" onClick={() => setAll(true)}>
                {`Show ${people.length - shown.length} more`}
              </Button>
            </div>
          )}
        </>
      ) : (
        <p className={s.sheetNote}>{topEmpty(by)}</p>
      )}
    </Section>
  )
}

function UsageSection({ status, usage, reload }) {
  const phone = useIsMobile()
  const [by, setBy] = usePeriod()
  const tiles = useMemo(() => (usage ? usageTiles(usage, by) : null), [usage, by])
  const titleId = useId()
  const periods = status === 'ready' || status === 'wait' ? <Segmented kind="filter" label="Show usage by" value={by} onChange={setBy} items={USAGE_PERIODS} stretch={phone} /> : null
  return (
    <>
      <Section title="Usage" id={titleId} action={(!phone && periods) || undefined}>
        {phone && periods && <div className={a.periods}>{periods}</div>}
        {status === 'ready' ? (
          <Board labelledBy={titleId} min={150} className={a.tiles}>
            {tiles.map((t) => (
              <Tile key={t.id} as="li" color={t.color} mark={<TrackerGlyph emoji={t.emoji} size={14} />} title={t.title} value={t.value} note={t.note || undefined} href={usagePath(t.id, by)} linkAs={FromAdminLink} linkLabel={t.label}>
                <MiniBars {...t.chart} labels={phone ? t.chart.labels : undefined} height={40} />
              </Tile>
            ))}
          </Board>
        ) : status === 'wait' ? (
          <Loading label="Loading the usage">
            <Board as="div" min={150} className={a.tiles}>
              {USAGE_MEASURES.map((m) => (
                <Skeleton key={m.id} height={164} radius="var(--r-card)" />
              ))}
            </Board>
          </Loading>
        ) : (
          <UsageState status={status} reload={reload} />
        )}
      </Section>
      {status === 'ready' && (
        <>
          <TopPeople key={by} usage={usage} by={by} />
          <div className={a.foot}>
            <p className={s.sheetNote}>
              <DotLine text={totalsLine(usage)} />
            </p>
            <p className={s.sheetNote}>{usageFoot(usage)}</p>
          </div>
        </>
      )}
    </>
  )
}

export default function Admin() {
  const back = useYouBack('settings')
  const titleId = useId()
  const { hostsGroups } = useAuth()
  const staff = useModerator()
  const read = useUsage()
  // The support status says who is an admin; the server's own answer to this page says it too.
  const admin = (useSupportPlaces().admin && read.status !== 'denied') || read.status === 'ready' || read.status === 'off'
  const rows = [
    staff.moderator && { id: 'moderation', title: MOD_ROW, value: reportsWord(staff.state), href: MODERATION_PATH },
    // No figure: it would ask the host each time this opens (D-70).
    hostedRowShown({ moderator: staff.moderator, admin, hosts: hostsGroups }) && { id: 'hostedGroups', title: HOSTED_ROW, href: HOSTED_GROUPS_PATH },
    admin && { id: 'access', title: ACCESS_ROW, href: ACCESS_PATH },
  ].filter(Boolean)
  return (
    <Screen name="admin" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader title={ADMIN_ROW} back={back} titleId={titleId} />
        <ScreenBody>
          {rows.length ? (
            <div className={s.sections}>
              <div className={s.panel}>
                <List label="Sections">
                  {rows.map((r) => (
                    <ListRow key={r.id} title={r.title} value={r.value || undefined} href={r.href} linkAs={FromAdminLink} size="sm" data-row={r.id} />
                  ))}
                </List>
              </div>
              {admin && <UsageSection {...read} />}
            </div>
          ) : read.status === 'wait' ? (
            <Loading label="Loading">
              <div className={s.panel}>
                <SkeletonRow />
                <SkeletonRow />
              </div>
            </Loading>
          ) : (
            <UsageState status={read.status} reload={read.reload} />
          )}
        </ScreenBody>
      </SubColumn>
    </Screen>
  )
}
