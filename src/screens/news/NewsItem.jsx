// One update (/updates/:rkey; D-68, spec §6 "Updates", no artboard): its
// title as the page's h1, who it is from and when, its picture, its text.
// Public, like the list: a notification, a shared link and the list open it.
//
//   - Share: the system's share sheet, else its link copied.
//   - More, for whoever can write one: Edit, Share to Bluesky, Delete (asked
//     first: it can't be undone).
//   - One the host says isn't there says so; a read that failed says that,
//     with Try again (architecture rule 9).
import { useId, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { Button, Empty, IconButton, Icons, Loading, Menu, ResponsiveSheet, Skeleton, SkeletonText, SubColumn } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { NEWS_PATH, editNewsPath, useBack, useGoBack, usePublicBack } from '../../app/nav.js'
import { APP_NAME } from '../../constants/app.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import { useNewsItem, useNewsWriter } from '../../hooks/useNews.js'
import { useRetryFocus } from '../../hooks/useRetryFocus.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { deleteUpdate } from '../../state/newsWriter.js'
import { useOnline } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { newsItemPath } from '../../utils/news.js'
import { NEWS_COPY } from '../../utils/newsEdit.js'
import { canShare } from '../friends/share.js'
import Markdown from './Markdown.jsx'
import { Byline, Cover, sayFailure, shareToBluesky, shareUpdate, useNewsGate } from './parts.jsx'
import s from './News.module.css'

const PARENT = { href: NEWS_PATH, label: NEWS_COPY.title }

/** What the page is while there is no update to draw. */
export function NoUpdate({ status, asking, retry }) {
  const online = useOnline()
  const wrap = useRetryFocus()
  if (status === 'missing') {
    return (
      <Empty
        live
        icon={<Icons.news size={22} />}
        title={NEWS_COPY.missing.title}
        action={
          <Button size="sm" variant="secondary" href={NEWS_PATH} linkAs={Link}>
            {NEWS_COPY.missing.action}
          </Button>
        }
      >
        {NEWS_COPY.missing.line}
      </Empty>
    )
  }
  if (status === 'error' || status === 'offline') {
    const off = online === false
    return (
      <Empty
        live
        icon={off ? <Icons.offline size={22} /> : <Icons.alert size={22} />}
        title={NEWS_COPY.failed.one}
        action={
          off ? undefined : (
            <Button size="sm" variant="secondary" onClick={wrap(retry)} busy={asking} busyLabel="Loading again">
              Try again
            </Button>
          )
        }
      >
        {off ? NEWS_COPY.failed.oneOffline : NEWS_COPY.failed.line}
      </Empty>
    )
  }
  return (
    <Loading label="Loading the update">
      <div className={s.stack}>
        <Skeleton width={160} height={40} />
        <SkeletonText lines={6} />
      </div>
    </Loading>
  )
}

export default function NewsItem() {
  const { rkey } = useParams()
  const titleId = useId()
  const navigate = useNavigate()
  const signedOut = useSignedOut()
  const inApp = useBack(NEWS_PATH, NEWS_COPY.title)
  const leave = useGoBack(NEWS_PATH)
  const outside = usePublicBack(PARENT)
  const { oauthClient, session } = useAuth()
  const writer = useNewsWriter()
  const { status, update, asking, retry } = useNewsItem(rkey)
  const gate = useNewsGate(writer, newsItemPath(rkey))
  const [removing, setRemoving] = useState(false)
  const [busy, setBusy] = useState(false)
  const words = NEWS_COPY.remove
  const title = update?.title || NEWS_COPY.title
  useDocumentTitle(`${title} · ${APP_NAME}`)

  const remove = async () => {
    setBusy(true)
    const res = await gate.guard(() => deleteUpdate(oauthClient, rkey))
    setBusy(false)
    setRemoving(false)
    if (!res.ok) return sayFailure(res, words.failed)
    pushToast(words.done, 'success')
    leave()
  }

  const actions = update ? (
    <>
      <IconButton label={canShare() ? 'Share this update' : 'Copy link'} onClick={() => shareUpdate(update, session)}>
        <Icons.share />
      </IconButton>
      {writer && (
        <Menu
          label="More: edit, share or delete"
          items={[
            { label: NEWS_COPY.form.editTitle, icon: <Icons.pencil size={20} />, onSelect: () => navigate(editNewsPath(rkey)) },
            { label: NEWS_COPY.form.share, icon: <Icons.bubble size={20} />, onSelect: () => shareToBluesky(update, session) },
            { label: words.item, icon: <Icons.close size={20} />, onSelect: () => setRemoving(true), separated: true },
          ]}
        />
      )}
    </>
  ) : null

  return (
    <Screen name="update" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader title={title} back={signedOut ? outside : inApp} backActions={actions} titleId={titleId} />
        <ScreenBody>
          {update ? (
            <article className={s.article}>
              <Byline update={update} signedOut={signedOut} />
              {update.cover && <Cover blob={update.cover} />}
              <Markdown text={update.markdown} plain={update.plain} />
            </article>
          ) : (
            <NoUpdate status={status} asking={asking} retry={retry} />
          )}
        </ScreenBody>
      </SubColumn>

      <ResponsiveSheet
        open={removing}
        onClose={() => !busy && setRemoving(false)}
        title={words.title}
        description={words.line}
        footer={
          <>
            <Button variant="secondary" onClick={() => setRemoving(false)} disabled={busy}>
              {words.keep}
            </Button>
            <Button full onClick={remove} busy={busy} busyLabel="Deleting">
              {words.action}
            </Button>
          </>
        }
      />
      {gate.sheet}
    </Screen>
  )
}
