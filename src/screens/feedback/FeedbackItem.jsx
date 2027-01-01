// One piece of feedback (/feedback/:did/:rkey; D-61, spec §6 "Feedback"):
// what was said, its votes, what the moderators decided, and its replies.
//
//   - The title is the page's h1. Under it: its kind, who sent it and when;
//     the status in words with who set it and their note; then the details.
//   - The vote, in words ("12 votes"), pressed once you have voted.
//   - Replies, oldest first, one from the board's owner or a moderator
//     marked Team. Anyone signed in can reply, until a moderator closes
//     replies: the field then gives way to a line saying so, and replies
//     written after that are not shown.
//   - More: your own can be edited (the form) and deleted (asked first: it
//     can't be undone); someone else's can be reported. The owner and the
//     moderators also set a status with a note, pin it to the top of the
//     board, hide it, and close or open replies; a mark another moderator
//     made is theirs to take back, and the menu says so.
//   - A reply of your own can be deleted, with Undo; a moderator can hide
//     one. Hidden things stay visible to their author and the moderators,
//     and say that they are hidden.
//   - Opened cold, a piece of feedback the board's pages haven't read is
//     read from its author's own host. None there, or one hidden from you,
//     says it isn't here; a read that failed says so with Try again.
//
// Everything here is a public record (the one sentence at the foot).
import { useId, useMemo, useState } from 'react'
import { useParams } from 'react-router-dom'
import { Avatar, Button, Empty, Icons, Loading, Menu, PrivacyNote, ResponsiveSheet, Section, Skeleton, SkeletonText, SubColumn, TextArea, initialsOf } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { FEEDBACK_PATH, feedbackItemPath, go, useBack } from '../../app/nav.js'
import { openFeedbackForm } from '../../app/overlays.js'
import { USERINPUT, FEEDBACK_LIMITS } from '../../constants/feedback.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useFeedbackItem } from '../../hooks/useFeedback.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useRetryFocus } from '../../hooks/useRetryFocus.js'
import { deleteFeedback, deleteReply, restoreReply, sendReply, setMark } from '../../state/feedbackStore.js'
import { useOnline } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { FEEDBACK_COPY, authorWords, markChoice, replyProblem, stateLabel } from '../../utils/feedback.js'
import { relativeTime } from '../../utils/format.js'
import ReadFailed from '../friends/ReadFailed.jsx'
import { reportItem } from '../moderation/items.jsx'
import { StatusSheet } from './ModeratorSheets.jsx'
import { VoteButton, sayFailure, useAllowGate, useVote } from './parts.jsx'
import s from './Feedback.module.css'

const MARKS = FEEDBACK_COPY.marks

export default function FeedbackItem() {
  const { did, rkey } = useParams()
  const titleId = useId()
  const back = useBack(FEEDBACK_PATH, FEEDBACK_COPY.title)
  const online = useOnline()
  const { session } = useAuth()
  const fb = useFeedbackItem(did, rkey)
  const { item, replies, thread } = fb
  const { guard, sheet } = useAllowGate(fb.role, feedbackItemPath(did, rkey))
  const vote = useVote(guard)
  const wrap = useRetryFocus()
  // The status sheet starts from the status as it stands each time it opens.
  const [statusOpen, setStatusOpen] = useState(false)
  const [statusRound, setStatusRound] = useState(0)
  const openStatus = () => {
    setStatusRound((n) => n + 1)
    setStatusOpen(true)
  }
  const [deleteOpen, setDeleteOpen] = useState(false)
  const [deleting, setDeleting] = useState(false)
  const [reply, setReply] = useState('')
  const [replying, setReplying] = useState(false)

  const people = useMemo(
    () => [...new Set([item && !item.mine ? item.did : null, item?.status?.by, ...replies.filter((r) => !r.mine).map((r) => r.did)].filter(Boolean))],
    [item, replies],
  )
  const profiles = useProfiles(people)
  const byDid = useMemo(() => new Map((profiles || []).map((p) => [p.did, p])), [profiles])
  const myInitials = initialsOf(session?.displayName || session?.handle || '')

  // A mark (pin, hide, close replies): written, or your own taken back.
  const mark = async (kind, subjectUri, on) => {
    const res = await guard(() => setMark(kind, subjectUri, on))
    if (res?.ok) pushToast(on ? MARKS[kind].added : MARKS[kind].removed, 'info')
    else sayFailure(res, MARKS.failed)
  }
  // A moderator's menu item for one mark on one thing, by who holds it.
  const markItem = (kind, subjectUri, rows, extra = {}) => {
    const choice = markChoice(rows, fb.me)
    if (choice === 'theirs') return { label: MARKS[kind].theirs, disabled: true, ...extra }
    return { label: MARKS[kind][choice], onSelect: () => mark(kind, subjectUri, choice === 'add'), ...extra }
  }

  const remove = async () => {
    if (deleting || !item) return
    setDeleting(true)
    const res = await deleteFeedback(item.uri)
    setDeleting(false)
    if (!res.ok) return sayFailure(res, FEEDBACK_COPY.remove.failed)
    setDeleteOpen(false)
    pushToast(FEEDBACK_COPY.remove.done, 'info')
    go(FEEDBACK_PATH, { replace: true })
  }

  const post = async () => {
    if (replying || replyProblem(reply) || !item) return
    setReplying(true)
    const res = await guard(() => sendReply(item.uri, reply))
    setReplying(false)
    if (res?.ok) setReply('')
    else sayFailure(res, FEEDBACK_COPY.thread.replyFailed)
  }

  const removeReply = async (r) => {
    const res = await deleteReply(r.uri)
    if (!res.ok) return sayFailure(res, FEEDBACK_COPY.remove.failed)
    pushToast(FEEDBACK_COPY.remove.replyDone, 'info', 6000, {
      label: 'Undo',
      onAction: () => restoreReply(res.record).then((back) => sayFailure(back, FEEDBACK_COPY.thread.replyFailed)),
    })
  }

  let title = FEEDBACK_COPY.title
  let menu = null
  let body
  if (fb.status === 'loading') {
    body = (
      <Loading label="Loading feedback">
        <SkeletonText lines={4} />
      </Loading>
    )
  } else if (fb.status === 'error' || fb.status === 'offline') {
    const off = fb.status === 'offline' || online === false
    body = (
      <Empty
        title={FEEDBACK_COPY.failed.title}
        icon={<Icons.alert size={22} />}
        live
        action={
          off ? undefined : (
            <Button variant="secondary" busy={fb.refreshing} busyLabel="Loading" onClick={wrap(fb.retry)}>
              Try again
            </Button>
          )
        }
      >
        {off ? FEEDBACK_COPY.failed.offline : FEEDBACK_COPY.failed.line}
      </Empty>
    )
  } else if (fb.status !== 'ready' || !item) {
    const words = fb.status === 'closed' ? FEEDBACK_COPY.closed : FEEDBACK_COPY.missing
    body = (
      <Empty title={words.title} icon={<Icons.bubble size={22} />}>
        {words.line}
      </Empty>
    )
  } else {
    title = item.title
    const author = authorWords(item, byDid.get(item.did))
    const meta = [item.kindLabel, author, relativeTime(item.createdAt)].filter(Boolean).join(' · ')
    const statusBy = item.status ? (item.status.by === fb.me ? 'You' : authorWords({ mine: false }, byDid.get(item.status.by))) : ''

    const items = []
    if (item.mine) {
      items.push({ label: 'Edit', icon: <Icons.pencil size={18} />, onSelect: () => openFeedbackForm({ uri: item.uri }) })
    }
    if (fb.isModerator) {
      items.push({ label: FEEDBACK_COPY.status.item, onSelect: openStatus, separated: item.mine })
      items.push(markItem('pin', item.uri, fb.moderation.pins.get(item.uri) || []))
      items.push(markItem('hide', item.uri, fb.moderation.hides.get(item.uri) || []))
      items.push(markItem('lock', item.uri, fb.moderation.locks.get(item.uri) || []))
    }
    if (item.mine) {
      items.push({ label: FEEDBACK_COPY.remove.item, onSelect: () => setDeleteOpen(true), separated: true })
    } else {
      const report = reportItem(
        { type: 'comment', noun: 'feedback', uri: item.uri, did: item.did, collection: USERINPUT.discussion, handle: byDid.get(item.did)?.handle, name: byDid.get(item.did)?.displayName, label: item.title },
        fb.me,
        'Report this feedback',
        { separated: fb.isModerator },
      )
      if (report) items.push(report)
    }
    menu = items.length ? <Menu label="More" items={items} /> : null

    const rows = replies.map((r) => {
      const p = byDid.get(r.did)
      const name = authorWords(r, p)
      const more = []
      if (r.mine) more.push({ label: FEEDBACK_COPY.remove.reply, onSelect: () => removeReply(r) })
      if (fb.isModerator) more.push(markItem('hide', r.uri, fb.moderation.hides.get(r.uri) || []))
      if (!r.mine) {
        const report = reportItem(
          { type: 'comment', uri: r.uri, did: r.did, collection: USERINPUT.reply, handle: p?.handle, name: p?.displayName, label: r.body },
          fb.me,
          'Report this reply',
        )
        if (report) more.push(report)
      }
      return { ...r, name, profile: p, more }
    })

    body = (
      <div className={s.stack}>
        <p className={s.meta}>{meta}</p>
        {item.hidden && (
          <p className={s.flag}>
            <Icons.eyeOff size={16} />
            <span>{item.mine ? FEEDBACK_COPY.hidden.mine : FEEDBACK_COPY.hidden.moderator}</span>
          </p>
        )}
        {item.status && (
          <div className={s.status}>
            <p className={s.statusLine}>
              <strong>{stateLabel(item.state)}</strong>
              {` · ${statusBy} · ${relativeTime(new Date(item.status.at).toISOString())}`}
            </p>
            {item.status.note && <p className={s.statusNote}>{item.status.note}</p>}
          </div>
        )}
        {item.body && (
          <div className={s.body}>
            <p>{item.body}</p>
          </div>
        )}
        <div className={s.actions}>
          <VoteButton item={item} wide onVote={() => vote(item)} />
        </div>
        <Section title={FEEDBACK_COPY.thread.heading}>
          <div className={s.stack}>
            {thread.status === 'loading' && !rows.length ? (
              <Loading label="Loading the replies" className={s.skeleton}>
                <Skeleton circle size={32} />
                <Skeleton width="60%" height={14} />
              </Loading>
            ) : null}
            {(thread.status === 'error' || thread.status === 'offline' || thread.partial) && (
              <ReadFailed onRetry={thread.retry} busy={thread.refreshing} offline="The replies load when you’re back online.">
                {FEEDBACK_COPY.thread.failed}
              </ReadFailed>
            )}
            {rows.length > 0 && (
              <ul role="list" className={s.replies}>
                {rows.map((r) => (
                  <li key={r.uri} className={s.reply}>
                    <Avatar name={r.mine ? session?.displayName || session?.handle || '' : r.profile?.displayName || r.profile?.handle || ''} initials={r.mine && myInitials ? myInitials : undefined} src={r.mine ? undefined : r.profile?.avatar || undefined} size={32} />
                    <div className={s.replyMain}>
                      <p className={s.replyHead}>
                        <strong>{r.name}</strong>
                        {r.team && <span className={s.team}>{FEEDBACK_COPY.thread.team}</span>}
                        {` · ${relativeTime(r.createdAt)}`}
                        {r.hidden ? ` · ${FEEDBACK_COPY.hidden.reply}` : ''}
                      </p>
                      <p className={s.replyBody}>{r.body}</p>
                    </div>
                    {r.more.length > 0 && (
                      <div className={s.replyMore}>
                        <Menu label={`More: ${r.mine ? 'your' : `${r.name}’s`} reply`} items={r.more} />
                      </div>
                    )}
                  </li>
                ))}
              </ul>
            )}
            {item.locked ? (
              <p className={s.flag}>
                <Icons.lock size={16} />
                <span>{FEEDBACK_COPY.thread.closed}</span>
              </p>
            ) : (
              <form
                className={s.compose}
                onSubmit={(e) => {
                  e.preventDefault()
                  post()
                }}
              >
                <TextArea label={FEEDBACK_COPY.thread.field} hideLabel placeholder={FEEDBACK_COPY.thread.field} rows={3} maxLength={FEEDBACK_LIMITS.body} value={reply} onChange={(e) => setReply(e.target.value)} />
                <div className={s.composeFoot}>
                  <Button type="submit" variant="secondary" size="sm" busy={replying} busyLabel="Sending" aria-disabled={replyProblem(reply) ? true : undefined}>
                    {FEEDBACK_COPY.thread.send}
                  </Button>
                </div>
              </form>
            )}
          </div>
        </Section>
        <PrivacyNote kind="public">{FEEDBACK_COPY.public}</PrivacyNote>
      </div>
    )
  }

  return (
    <Screen name="feedback-item" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader title={title} back={back} backActions={menu} titleId={titleId} />
        <ScreenBody>{body}</ScreenBody>
      </SubColumn>
      {sheet}
      {item && fb.isModerator && <StatusSheet key={statusRound} open={statusOpen} onClose={() => setStatusOpen(false)} item={item} guard={guard} />}
      <ResponsiveSheet
        open={deleteOpen}
        onClose={() => setDeleteOpen(false)}
        title={FEEDBACK_COPY.remove.title}
        description={FEEDBACK_COPY.remove.line}
        footer={
          <div className={s.footer}>
            <Button variant="secondary" onClick={() => setDeleteOpen(false)}>
              Cancel
            </Button>
            <Button full data-final="" busy={deleting} busyLabel="Deleting" onClick={remove}>
              {FEEDBACK_COPY.remove.item}
            </Button>
          </div>
        }
      />
    </Screen>
  )
}
