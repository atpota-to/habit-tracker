// Writing an update (/updates/new) and editing one (/updates/:rkey/edit;
// D-68, spec §6 "Updates", no artboard), for whoever has the app's account
// signed in on this device (hooks/useNews.js#useNewsWriter); anyone else who
// comes to the address is told so.
//
//   From       who signs it: the app, or a person signed in here. Every
//              update is published by the app's account; a person who signs it
//              is named in the record. Starts as the account in use. Left
//              out where only the app's account is here.
//   Title, Summary, Text (Markdown, with a Preview), Picture
//   Publish    says what is missing until nothing is. Then the update's own
//              page, with Share to Bluesky offered.
//
// What is written of a new one is kept on this device as it is typed
// (state/newsWriter.js#keepDraft): leaving loses nothing, and the trip to
// the account's server or the switch to the app's account comes back to it.
// A picked picture is not kept. An edit asks before it is left.
import { useCallback, useEffect, useId, useMemo, useRef, useState } from 'react'
import { Link, useBlocker, useNavigate, useParams } from 'react-router-dom'
import { Button, ChipRadioGroup, Empty, Field, FieldLabel, Icons, PrivacyNote, ResponsiveSheet, ScrollFoot, Segmented, SubColumn, TextArea } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { usePageFoot } from '../../app/usePageFoot.js'
import { NEWS_PATH, NEW_NEWS_PATH, editNewsPath, useBack, useGoBack } from '../../app/nav.js'
import { NEWS_LIMITS, NEWS_OWNER_DID } from '../../constants/news.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useNewsItem, useNewsWriter } from '../../hooks/useNews.js'
import { useImageDraft } from '../../hooks/useProfileDraft.js'
import { useRevealField } from '../../hooks/useRevealField.js'
import { getNews } from '../../state/newsStore.js'
import { draftFor, dropDraft, keepDraft, publishUpdate, saveUpdate } from '../../state/newsWriter.js'
import { useOnline } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { newsItemPath, newsUri } from '../../utils/news.js'
import { NEWS_COPY, blankDraft, draftOfUpdate, draftProblem, publishWords, sameDraft } from '../../utils/newsEdit.js'
import { NoUpdate } from './NewsItem.jsx'
import Markdown from './Markdown.jsx'
import { Cover, sayFailure, shareToBluesky, useNewsGate } from './parts.jsx'
import s from './News.module.css'

const copy = NEWS_COPY.form
const VIEWS = [
  { value: 'write', label: copy.write },
  { value: 'preview', label: copy.preview },
]
const KEEP_AFTER_MS = 400

/** What the form opens with: what was kept of it, else the update, else nothing. */
function startOf(key, update, writer) {
  const held = draftFor(key)
  const own = update ? draftOfUpdate(update) : blankDraft(writer.me)
  if (!held || (update && held.cid !== update.cid)) return own
  const signer = writer.signers.some((p) => p.did === held.draft.by) || held.draft.by === own.by
  return signer ? held.draft : { ...held.draft, by: own.by }
}

function Picture({ draft, saved, held, disabled }) {
  const input = useRef(null)
  const choose = useRef(null)
  const id = useId()
  const pick = (e) => {
    const file = e.target.files?.[0]
    e.target.value = ''
    if (!file) return
    if (!/^image\//.test(file.type || '')) {
      pushToast('That file isn’t a picture. Choose a JPEG, PNG or similar.', 'error')
      return
    }
    draft.pick(file)
  }
  const picked = draft.draft instanceof File
  const shows = picked || (held && draft.draft !== 'remove')
  return (
    <div className={s.picture} role="group" aria-labelledby={id}>
      <FieldLabel id={id} note={copy.coverNote}>
        {copy.cover}
      </FieldLabel>
      {picked && draft.url ? (
        <div className={s.cover}>
          <img src={draft.url} alt="" />
        </div>
      ) : shows && held ? (
        <Cover blob={held} />
      ) : null}
      <div className={s.pictureActions}>
        <Button ref={choose} variant="secondary" size="sm" onClick={() => input.current?.click()} disabled={disabled}>
          {shows ? copy.another : copy.choose}
        </Button>
        {shows && (
          <Button
            variant="secondary"
            size="sm"
            onClick={() => {
              if (saved) draft.remove()
              else draft.reset()
              // The button goes with the picture.
              requestAnimationFrame(() => choose.current?.focus())
            }}
          >
            {copy.removeCover}
          </Button>
        )}
      </div>
      {shows && <p className={s.note}>{copy.coverHint}</p>}
      <input ref={input} type="file" accept="image/*" hidden tabIndex={-1} onChange={pick} />
    </div>
  )
}

function Form({ writer, update }) {
  const key = update?.rkey || 'new'
  const editing = !!update
  const path = editing ? editNewsPath(key) : NEW_NEWS_PATH
  const navigate = useNavigate()
  const leave = useGoBack(editing ? newsItemPath(key) : NEWS_PATH)
  const phone = useIsMobile()
  const footRef = usePageFoot(phone)
  const online = useOnline() !== false
  const { oauthClient, session } = useAuth()
  const bodyId = useId()
  const reveal = useRevealField()

  const own = useMemo(() => (editing ? draftOfUpdate(update) : blankDraft(writer.me)), [editing, update, writer.me])
  const [draft, setDraft] = useState(() => startOf(key, update, writer))
  const change = (patch) => setDraft((d) => ({ ...d, ...patch }))
  const cover = useImageDraft(null)
  const [view, setView] = useState('write')
  const [busy, setBusy] = useState(false)

  // ---- kept as it is typed ----
  const now = useRef(draft)
  now.current = draft
  const done = useRef(false)
  const keep = useCallback(() => {
    if (!done.current) keepDraft(key, now.current, update?.cid || null)
  }, [key, update?.cid])
  useEffect(() => {
    if (editing) return undefined
    const t = setTimeout(keep, KEEP_AFTER_MS)
    return () => clearTimeout(t)
  }, [editing, draft, keep])
  useEffect(() => (editing ? undefined : () => keep()), [editing, keep])

  // ---- leaving an edit asks first ----
  const changed = !sameDraft(draft, own) || cover.changed
  const asks = editing && changed
  const bypass = useRef(false)
  const blocker = useBlocker(useCallback(({ currentLocation, nextLocation }) => asks && !bypass.current && currentLocation.pathname !== nextLocation.pathname, [asks]))
  useEffect(() => {
    if (!asks) return undefined
    const onUnload = (e) => {
      if (bypass.current) return
      e.preventDefault()
      e.returnValue = ''
    }
    window.addEventListener('beforeunload', onUnload)
    return () => window.removeEventListener('beforeunload', onUnload)
  }, [asks])

  const onLeave = useCallback(() => {
    keep()
    bypass.current = true
  }, [keep])
  const gate = useNewsGate(writer, path, { onLeave })

  const problem = draftProblem(draft)
  const ready = !problem && online && (!editing || changed)
  const submit = async () => {
    if (!ready || busy) return
    setBusy(true)
    const picture = cover.draft === 'remove' ? null : cover.draft || undefined
    const res = await gate.guard(() => (editing ? saveUpdate(oauthClient, update, draft, { cover: picture }) : publishUpdate(oauthClient, draft, { cover: picture || undefined })))
    setBusy(false)
    if (!res.ok) return sayFailure(res, editing ? copy.saveFailed : copy.failed)
    done.current = true
    bypass.current = true
    dropDraft(key)
    if (editing) {
      pushToast(copy.saved, 'success')
      leave()
      return
    }
    const out = getNews().updates.find((u) => u.uri === newsUri(res.rkey))
    pushToast(copy.published, 'success', 8000, out ? { label: copy.share, onAction: () => shareToBluesky(out, session) } : null)
    navigate(newsItemPath(res.rkey), { replace: true })
  }

  const discard = () => {
    const was = draft
    setDraft(blankDraft(writer.me))
    cover.reset()
    pushToast(NEWS_COPY.discard.done, 'info', 6000, { label: 'Undo', onAction: () => setDraft(was) })
  }

  // Someone who isn't signed in here signed it: their name stays, and there is nothing to pick.
  const signers = writer.signers.some((p) => p.did === own.by) ? writer.signers : []
  const text = draft.body.trim()
  return (
    <form
      className={s.form}
      noValidate
      onFocus={reveal}
      onSubmit={(e) => {
        e.preventDefault()
        submit()
      }}
    >
      {signers.length > 1 && (
        <div className={s.from}>
          <ChipRadioGroup
            legend={copy.by}
            value={draft.by}
            onChange={(by) => change({ by })}
            options={signers.map((p) => ({ value: p.did, label: p.handle ? `@${p.handle}` : p.name }))}
          />
          <p className={s.note}>{draft.by === NEWS_OWNER_DID ? copy.byApp : copy.byPerson}</p>
        </div>
      )}
      <Field label={copy.title} value={draft.title} maxLength={NEWS_LIMITS.title} autoComplete="off" onChange={(e) => change({ title: e.target.value })} />
      <TextArea
        label={copy.summary}
        note={copy.summaryNote}
        hint={copy.summaryHint}
        rows={2}
        value={draft.summary}
        maxLength={NEWS_LIMITS.summary}
        onChange={(e) => change({ summary: e.target.value })}
      />
      <div className={s.body}>
        <div className={s.bodyHead}>
          <FieldLabel htmlFor={bodyId}>{copy.body}</FieldLabel>
          <Segmented kind="filter" label="Show the text as" stretch={false} value={view} onChange={setView} items={VIEWS} />
        </div>
        {view === 'write' ? (
          <TextArea
            id={bodyId}
            hint={copy.bodyHint}
            rows={12}
            value={draft.body}
            maxLength={NEWS_LIMITS.body}
            onChange={(e) => change({ body: e.target.value })}
          />
        ) : (
          <div className={s.preview}>{text ? <Markdown text={text} /> : <p className={s.note}>{copy.nothing}</p>}</div>
        )}
      </div>
      <Picture draft={cover} saved={!!update?.cover} held={update?.cover || null} disabled={!online} />
      <PrivacyNote kind="public">{editing ? copy.publicEdit : copy.public}</PrivacyNote>
      {!editing && !sameDraft(draft, own) && (
        <div>
          <Button variant="text" size="sm" onClick={discard}>
            {NEWS_COPY.discard.action}
          </Button>
        </div>
      )}

      <ScrollFoot ref={footRef} className={s.foot}>
        {!online && (
          <p className={s.footNote} role="status">
            {copy.offline}
          </p>
        )}
        <div className={s.footRow}>
          <Button variant="secondary" onClick={leave} disabled={busy}>
            Cancel
          </Button>
          <Button type="submit" full busy={busy} busyLabel={editing ? 'Saving' : 'Publishing'} disabled={!ready}>
            {publishWords(problem, { editing })}
          </Button>
        </div>
      </ScrollFoot>

      <ResponsiveSheet
        open={blocker.state === 'blocked'}
        onClose={() => blocker.state === 'blocked' && blocker.reset()}
        closeLabel={NEWS_COPY.leave.stay}
        title={NEWS_COPY.leave.title}
        description={NEWS_COPY.leave.line}
        footer={
          <>
            <Button
              variant="secondary"
              data-final=""
              onClick={() => {
                bypass.current = true
                if (blocker.state === 'blocked') blocker.proceed()
              }}
            >
              {NEWS_COPY.leave.go}
            </Button>
            <Button full onClick={() => blocker.state === 'blocked' && blocker.reset()}>
              {NEWS_COPY.leave.stay}
            </Button>
          </>
        }
      />
      {gate.sheet}
    </form>
  )
}

/** The form for the update as it stood when the page opened: one read again behind never moves it. */
function Edit({ writer, rkey }) {
  const item = useNewsItem(rkey)
  const [first, setFirst] = useState(null)
  const settled = item.update && !item.asking ? item.update : null
  useEffect(() => {
    if (settled) setFirst((u) => u || settled)
  }, [settled])
  if (first) return <Form writer={writer} update={first} />
  return <NoUpdate status={item.update ? 'loading' : item.status} asking={item.asking} retry={item.retry} />
}

export default function NewsEditor() {
  const { rkey } = useParams()
  const titleId = useId()
  const phone = useIsMobile()
  const writer = useNewsWriter()
  const back = useBack(rkey ? newsItemPath(rkey) : NEWS_PATH, rkey ? 'Update' : NEWS_COPY.title)
  return (
    <Screen name={rkey ? 'update-edit' : 'update-new'} labelledBy={titleId} data-tabbar={phone ? 'off' : undefined}>
      <SubColumn>
        <ScreenHeader title={rkey ? copy.editTitle : copy.newTitle} back={back} titleId={titleId} />
        <ScreenBody>
          {!writer ? (
            <Empty
              icon={<Icons.lock size={22} />}
              title={NEWS_COPY.denied.title}
              action={
                <Button size="sm" variant="secondary" href={NEWS_PATH} linkAs={Link}>
                  {NEWS_COPY.missing.action}
                </Button>
              }
            >
              {NEWS_COPY.denied.line}
            </Empty>
          ) : rkey ? (
            <Edit key={rkey} writer={writer} rkey={rkey} />
          ) : (
            <Form key="new" writer={writer} />
          )}
        </ScreenBody>
      </SubColumn>
    </Screen>
  )
}
