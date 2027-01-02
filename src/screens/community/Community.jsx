// Community challenges (/community; D-81, spec §6 "Community challenges", no
// artboard): the challenges the app itself hosts, for everyone on it. Each is
// a record in the app's own account (constants/community.js), so this page
// reads that one account, signed in or not (nav.js#publicPageOf), and how many
// are in each from the index.
//
//   - On now and Coming up, as cards (CommunityCard.jsx): Join, or where you
//     stand. Ended, as rows, the last to end first.
//   - Start a community challenge, for whoever can (hooks/useCommunity.js
//     #useCommunityHost: the app's account is signed in on this device). From
//     another account it switches to that one first. Nobody else sees that
//     there is such a thing.
//   - A read that failed says so with Try again, never as none (architecture
//     rule 9).
//
// Opened from Groups and challenges, and from Search and commands.
import { useId, useState } from 'react'
import { Link } from 'react-router-dom'
import { Button, Card, Empty, Icons, List, Loading, Section, Skeleton, SkeletonText, SubColumn } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { BLOCKED_PATH, COMMUNITY_PATH, GROUPS_PATH, NEW_CHALLENGE_PATH, useBack, usePublicBack } from '../../app/nav.js'
import { openAccounts } from '../../app/overlays.js'
import { APP_NAME } from '../../constants/app.js'
import { COMMUNITY_OWNER_DID } from '../../constants/community.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useCommunity, useCommunityHost } from '../../hooks/useCommunity.js'
import { useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useOwnRecords } from '../../hooks/useOwnRecords.js'
import { useRetryFocus } from '../../hooks/useRetryFocus.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { useOnline } from '../../state/syncStore.js'
import { trackerByUri, useTrackers } from '../../state/trackerStore.js'
import { COMMUNITY_COPY, ENDED_SHOWN, communitySections, emptyWords } from '../../utils/communityView.js'
import ReadFailed from '../friends/ReadFailed.jsx'
import { ChallengeRow } from '../groups/ChallengeRow.jsx'
import CommunityCard from './CommunityCard.jsx'
import s from './Community.module.css'

const MINUTE = 60 * 1000

/** The way to start one: New challenge in the app's account, or the switch to it. */
function Host({ host }) {
  const { switchAccount } = useAuth()
  const [busy, setBusy] = useState(false)
  const words = COMMUNITY_COPY.host
  if (host.self) {
    return (
      <div>
        <Button size="sm" href={NEW_CHALLENGE_PATH} linkAs={Link} icon={<Icons.plus size={18} />}>
          {words.start}
        </Button>
      </div>
    )
  }
  const go = async () => {
    setBusy(true)
    const res = await switchAccount(COMMUNITY_OWNER_DID, { to: NEW_CHALLENGE_PATH })
    if (res?.ok) return // the page is reloading as the other account
    setBusy(false)
    // It asks there what has to be settled first (a change not sent yet, a sign-in that ended).
    openAccounts()
  }
  return (
    <div className={s.host}>
      <Button size="sm" onClick={go} busy={busy} busyLabel="Switching" icon={<Icons.plus size={18} />}>
        {words.start}
      </Button>
      <p className={s.hostLine}>{words.elsewhere}</p>
    </div>
  )
}

const Waiting = () => (
  <Loading label="Loading the community challenges">
    <div className={s.stack}>
      {[0, 1].map((i) => (
        <div key={i} className={s.card} data-tone="waiting">
          <Skeleton width={110} height={14} />
          <Skeleton width="60%" height={26} />
          <SkeletonText lines={2} />
        </div>
      ))}
    </div>
  </Loading>
)

/** The ones that are over, as rows: your place in the ones you were in. */
function Ended({ challenges, now, myDid }) {
  const phone = useIsMobile()
  const [all, setAll] = useState(false)
  const { participations } = useTrackers()
  const shown = all ? challenges : challenges.slice(0, ENDED_SHOWN)
  const rows = (
    <>
      <List label={COMMUNITY_COPY.ended}>
        {shown.map((c) => {
          const participation = (participations || []).find((p) => p.value?.challenge === c.uri) || null
          return <ChallengeRow key={c.uri} item={{ uri: c.uri, challenge: c, participation, tracker: participation ? trackerByUri(participation.value?.tracker) : null }} now={now} myDid={myDid} offered from={COMMUNITY_PATH} />
        })}
      </List>
      {shown.length < challenges.length && (
        <div className={s.more}>
          <Button variant="secondary" size="sm" onClick={() => setAll(true)}>
            {COMMUNITY_COPY.more}
          </Button>
        </div>
      )}
    </>
  )
  return phone ? (
    <Section title={COMMUNITY_COPY.ended}>{rows}</Section>
  ) : (
    <Card title={COMMUNITY_COPY.ended} pad="list">
      {rows}
    </Card>
  )
}

export default function Community() {
  const titleId = useId()
  const inApp = useBack(GROUPS_PATH, 'Groups and challenges')
  const outside = usePublicBack(null)
  const signedOut = useSignedOut()
  const online = useOnline()
  const now = useMinute()
  const { session, isAuthenticated } = useAuth()
  const myDid = (isAuthenticated && session?.did) || null
  const own = useOwnRecords()
  const host = useCommunityHost()
  const list = useCommunity({ maxAge: MINUTE })
  const wrap = useRetryFocus()
  const copy = COMMUNITY_COPY
  useDocumentTitle(`${copy.title} · ${APP_NAME}`)

  const sections = communitySections(list.challenges, now)
  const cards = (title, challenges) =>
    challenges.length > 0 && (
      <Section title={title}>
        <ul role="list" className={s.stack}>
          {challenges.map((c) => (
            <CommunityCard key={c.uri} challenge={c} now={now} own={own} from={COMMUNITY_PATH} />
          ))}
        </ul>
      </Section>
    )
  const none = emptyWords({ ended: sections.ended.length > 0, host: !!host, signedOut })

  let body
  if (list.shut) {
    body = (
      <Empty
        icon={<Icons.block size={22} />}
        title={copy.shut.title}
        action={
          <Button size="sm" variant="secondary" href={BLOCKED_PATH} linkAs={Link}>
            {copy.shut.action}
          </Button>
        }
      >
        {copy.shut.line}
      </Empty>
    )
  } else if (list.challenges.length || list.status === 'ready') {
    body = (
      <>
        {list.stale && (
          <ReadFailed onRetry={list.retry} busy={list.refreshing} offline={copy.stale.offline}>
            {copy.stale.line}
          </ReadFailed>
        )}
        {cards(copy.now, sections.now)}
        {cards(copy.soon, sections.soon)}
        {!sections.now.length && !sections.soon.length && (
          <Empty icon={<Icons.trophy size={22} />} title={none.title}>
            {none.line}
          </Empty>
        )}
        {sections.ended.length > 0 && <Ended challenges={sections.ended} now={now} myDid={myDid} />}
      </>
    )
  } else if (list.status === 'error' || list.status === 'offline') {
    const off = online === false
    body = (
      <Empty
        live
        icon={off ? <Icons.offline size={22} /> : <Icons.alert size={22} />}
        title={copy.failed.title}
        action={
          off ? undefined : (
            <Button size="sm" variant="secondary" onClick={wrap(list.retry)} busy={list.refreshing} busyLabel="Loading again">
              Try again
            </Button>
          )
        }
      >
        {off ? copy.failed.offline : copy.failed.line}
      </Empty>
    )
  } else {
    body = <Waiting />
  }

  return (
    <Screen name="community" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader title={copy.title} description={copy.about} back={signedOut ? outside : inApp} titleId={titleId} />
        <ScreenBody>
          <div className={s.page}>
            {host && <Host host={host} />}
            {body}
          </div>
        </ScreenBody>
      </SubColumn>
    </Screen>
  )
}
