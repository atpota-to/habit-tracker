// Updates (/updates; D-68, spec §6 "Updates", no artboard): the news about
// the app, newest first. Each is a record of standard.site's in the app's own
// account (constants/news.js), so this page reads that one account and
// nothing else, signed in or not (nav.js#publicPageOf).
//
//   - A row: the day, the title, what it says in a line. The row opens the
//     update's own page.
//   - Write an update, for whoever can (hooks/useNews.js#useNewsWriter: the
//     app's account is signed in on this device). Nobody else sees that
//     there is such a thing.
//   - Before the first one, the app's own account sets the publication up
//     here, once; another account of the same person's is sent to it.
//   - A read that failed says so with Try again, never as no updates
//     (architecture rule 9).
//
// Opened from Settings, Search and commands and the landing's foot; its way
// back names which (hooks/useYouBack).
import { useEffect, useId, useState } from 'react'
import { Link } from 'react-router-dom'
import { Button, Empty, Icons, Loading, Skeleton, SkeletonText, SubColumn } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { NEWS_PATH, NEW_NEWS_PATH, usePublicBack } from '../../app/nav.js'
import { APP_NAME } from '../../constants/app.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import { useNewsList, useNewsWriter } from '../../hooks/useNews.js'
import { useRetryFocus } from '../../hooks/useRetryFocus.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { useYouBack } from '../../hooks/useYouBack.js'
import { useNews } from '../../state/newsStore.js'
import { loadPublication, setUpNews } from '../../state/newsWriter.js'
import { useOnline } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { newsItemPath } from '../../utils/news.js'
import { NEWS_COPY, excerpt } from '../../utils/newsEdit.js'
import ReadFailed from '../friends/ReadFailed.jsx'
import { When, sayFailure, useNewsGate } from './parts.jsx'
import s from './News.module.css'

/** The publication isn't there yet: made here by the app's account, or the way to it. */
function SetUp({ writer }) {
  const { oauthClient } = useAuth()
  const [busy, setBusy] = useState(false)
  const gate = useNewsGate(writer, NEWS_PATH)
  const words = NEWS_COPY.setup
  const make = async () => {
    setBusy(true)
    const res = await gate.guard(() => setUpNews(oauthClient))
    setBusy(false)
    if (res.ok) pushToast(words.done, 'success')
    else sayFailure(res, words.failed)
  }
  return (
    <>
      <Empty
        title={words.title}
        action={
          writer.self ? (
            <Button size="sm" onClick={make} busy={busy} busyLabel="Setting up">
              {words.action}
            </Button>
          ) : (
            <Button size="sm" onClick={gate.toOwner} busy={gate.switching} busyLabel="Switching">
              {NEWS_COPY.allow.switchAction}
            </Button>
          )
        }
      >
        {writer.self ? words.line : words.elsewhere}
      </Empty>
      {gate.sheet}
    </>
  )
}

function Row({ update }) {
  return (
    <li className={s.row}>
      <p className={s.when}>
        <When update={update} />
      </p>
      <h2 className={s.rowTitle}>
        <Link to={newsItemPath(update.rkey)}>{update.title}</Link>
      </h2>
      <p className={s.rowLine}>{excerpt(update)}</p>
    </li>
  )
}

const Waiting = () => (
  <Loading label="Loading the updates">
    <div className={s.panel}>
      {[0, 1, 2].map((i) => (
        <div key={i} className={s.row}>
          <Skeleton width={120} height={14} />
          <Skeleton width="70%" height={22} />
          <SkeletonText lines={2} />
        </div>
      ))}
    </div>
  </Loading>
)

export default function News() {
  const titleId = useId()
  const inApp = useYouBack('settings')
  const outside = usePublicBack(null)
  const signedOut = useSignedOut()
  const online = useOnline()
  const writer = useNewsWriter()
  const list = useNewsList()
  const { publication } = useNews()
  const wrap = useRetryFocus()
  const copy = NEWS_COPY
  useDocumentTitle(`${copy.title} · ${APP_NAME}`)

  // Only whoever can write is told that there is nowhere to write to yet.
  const writes = !!writer
  useEffect(() => {
    if (writes && publication === undefined && online !== false) loadPublication()
  }, [writes, publication, online])
  const unset = writes && publication === null

  const { status, updates } = list
  const older = list.hasMore ? (
    <div>
      <Button
        variant="secondary"
        size="sm"
        onClick={async () => {
          if (!(await list.more())) pushToast(copy.moreFailed, 'error')
        }}
        busy={list.loadingMore}
        busyLabel="Loading older updates"
        disabled={online === false}
      >
        {copy.more}
      </Button>
    </div>
  ) : null
  let body
  if (updates.length) {
    body = (
      <>
        {list.stale && (
          <ReadFailed onRetry={list.retry} busy={list.refreshing} offline={copy.stale.offline}>
            {copy.stale.line}
          </ReadFailed>
        )}
        <ul className={s.panel}>
          {updates.map((u) => (
            <Row key={u.uri} update={u} />
          ))}
        </ul>
        {older}
      </>
    )
  } else if (unset) {
    body = null
  } else if (list.hasMore && status === 'ready') {
    // Nothing in the newest records is an update, and there are more: that is not "none yet".
    body = older
  } else if (status === 'ready') {
    body = (
      <Empty icon={<Icons.news size={22} />} title={copy.empty.title}>
        {writes ? copy.empty.mine : copy.empty.line}
      </Empty>
    )
  } else if (status === 'error' || status === 'offline') {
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
    <Screen name="updates" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader title={copy.title} description={copy.about} back={signedOut ? outside : inApp} titleId={titleId} />
        <ScreenBody>
          <div className={s.stack}>
            {writes && publication && (
              <div>
                <Button size="sm" href={NEW_NEWS_PATH} linkAs={Link} icon={<Icons.pencil size={18} />}>
                  {copy.write}
                </Button>
              </div>
            )}
            {unset && <SetUp writer={writer} />}
            {body}
          </div>
        </ScreenBody>
      </SubColumn>
    </Screen>
  )
}
