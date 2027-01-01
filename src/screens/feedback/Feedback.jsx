// Feedback (/feedback; D-61, spec §6 "Feedback"): the app's feedback board.
// Bugs, suggestions and questions that people sent, each with its votes, its
// replies and what became of it. Opened from the Feedback row on You and in
// Settings, and from Search and commands; its way back names which
// (hooks/useYouBack).
//
//   - Send feedback opens the form (an app overlay, screens/feedback/
//     FeedbackSheet.jsx), here and from Search and commands.
//   - Top | New | Yours. Top and New take two filters, Kind and Show (Active:
//     everything not done, declined or closed); pinned ones come first.
//     Yours is everything you sent, whatever became of it.
//   - A row: the vote, the title, then its kind, its status, who sent it,
//     when, and how many replies. The row opens the feedback's own page.
//   - The board's owner and its moderators have a status select on every
//     row: one change writes the status, with Undo. Pin, hide, close replies
//     and a status with a note are on the feedback's page.
//   - The board isn't open until its owner has made it: anyone else is told
//     so, with the way to write to us; the owner is offered Set up feedback.
//   - A read that failed says so with Try again, never as an empty board
//     (architecture rule 9); one that came back short says so over what it
//     has.
//
// The records are public and in people's own accounts (the one sentence at
// the foot). Nothing is written until the account's server has been asked
// once (parts.jsx#useAllowGate).
import { Fragment, useEffect, useId, useMemo, useState } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { Button, Empty, Icons, Loading, Menu, PrivacyNote, Segmented, Select, SkeletonRow, SubColumn } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { FEEDBACK_PATH, feedbackItemPath } from '../../app/nav.js'
import { openFeedbackForm } from '../../app/overlays.js'
import { CONTACT_PATH } from '../../constants/legal.js'
import { useFeedback } from '../../hooks/useFeedback.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useRetryFocus } from '../../hooks/useRetryFocus.js'
import { useYouBack } from '../../hooks/useYouBack.js'
import { setStatus, setUpBoard, takeBackStatus } from '../../state/feedbackStore.js'
import { useOnline } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { BOARD_TABS, FEEDBACK_COPY, FEEDBACK_STATES, authorWords, boardView, heldChoice, kindOptions, replyWords, showOptions, stateLabel, stateOf } from '../../utils/feedback.js'
import { relativeTime } from '../../utils/format.js'
import ReadFailed from '../friends/ReadFailed.jsx'
import { ModeratorsSheet } from './ModeratorSheets.jsx'
import { VoteButton, sayFailure, useAllowGate, useVote } from './parts.jsx'
import s from './Feedback.module.css'

const STATE_OPTIONS = FEEDBACK_STATES.map((st) => ({ value: st.value, label: st.label }))

export default function Feedback() {
  const back = useYouBack('settings')
  const titleId = useId()
  const listId = useId()
  const online = useOnline()
  const fb = useFeedback()
  const { guard, sheet } = useAllowGate(fb.role, FEEDBACK_PATH)
  const vote = useVote(guard)
  const wrap = useRetryFocus()
  const [params, setParams] = useSearchParams()
  const [moderatorsOpen, setModeratorsOpen] = useState(false)

  // Back from the account's server with the form asked for (FeedbackSheet's
  // trip): open it once, and take the word off the address.
  const sendAsked = params.get('send') === '1'
  useEffect(() => {
    if (!sendAsked) return
    const next = new URLSearchParams(params)
    next.delete('send')
    setParams(next, { replace: true })
    openFeedbackForm()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [sendAsked])

  const tab = heldChoice(params.get('tab'), BOARD_TABS, 'top')
  const kinds = useMemo(() => kindOptions(fb.kinds), [fb.kinds])
  const shows = useMemo(() => showOptions(fb.items, { isModerator: fb.isModerator }), [fb.items, fb.isModerator])
  const kind = heldChoice(params.get('kind'), kinds, 'all')
  const show = heldChoice(params.get('show'), shows, 'active')
  const choose = (key, value, fallback) => {
    const next = new URLSearchParams(params)
    if (value === fallback) next.delete(key)
    else next.set(key, value)
    setParams(next, { replace: true })
  }

  const view = useMemo(
    () => boardView(fb.items, { tab, kind, show, isModerator: fb.isModerator }),
    [fb.items, tab, kind, show, fb.isModerator],
  )
  const dids = useMemo(() => [...new Set(view.filter((i) => !i.mine).map((i) => i.did))], [view])
  const profiles = useProfiles(dids)
  const byDid = useMemo(() => new Map((profiles || []).map((p) => [p.did, p])), [profiles])

  // One change of a row's select is the whole act: the status is written,
  // and Undo takes that record back.
  const quickStatus = async (item, value) => {
    if (value === item.state) return
    const res = await guard(() => setStatus(item.uri, value))
    if (!res?.ok) return sayFailure(res, FEEDBACK_COPY.status.failed)
    pushToast(stateOf(value)?.said || 'Saved.', 'info', 6000, {
      label: 'Undo',
      onAction: () => takeBackStatus(res.uri).then((r) => sayFailure(r, FEEDBACK_COPY.status.failed)),
    })
  }

  const setUp = async () => {
    const res = await guard(() => setUpBoard())
    if (res?.ok) pushToast(FEEDBACK_COPY.setup.done, 'info')
    else sayFailure(res, FEEDBACK_COPY.setup.failed)
  }

  const sendButton = (
    <Button variant="primary" size="sm" icon={<Icons.plus size={18} />} onClick={() => openFeedbackForm()} aria-haspopup="dialog">
      {FEEDBACK_COPY.send}
    </Button>
  )

  let body
  if (fb.status === 'loading') {
    body = (
      <Loading label="Loading feedback">
        <div className={s.panel}>
          <SkeletonRow />
          <SkeletonRow />
          <SkeletonRow />
        </div>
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
  } else if (!fb.space) {
    body = fb.isOwner ? (
      <Empty
        title={FEEDBACK_COPY.setup.title}
        icon={<Icons.bubble size={22} />}
        action={
          <Button variant="primary" onClick={setUp}>
            {FEEDBACK_COPY.setup.action}
          </Button>
        }
      >
        {FEEDBACK_COPY.setup.line}
      </Empty>
    ) : (
      <Empty
        title={FEEDBACK_COPY.closed.title}
        icon={<Icons.bubble size={22} />}
        action={
          <Button variant="secondary" href={CONTACT_PATH} linkAs={Link}>
            {FEEDBACK_COPY.closed.action}
          </Button>
        }
      >
        {FEEDBACK_COPY.closed.line}
      </Empty>
    )
  } else {
    const none = !fb.items.length
    const empty = none ? FEEDBACK_COPY.empty : tab === 'yours' ? FEEDBACK_COPY.emptyYours : FEEDBACK_COPY.emptyFilter
    body = (
      <div className={s.stack}>
        <div className={s.tools}>
          <div>{sendButton}</div>
          {!none && (
            <Segmented
              kind="radio"
              label="Which feedback"
              items={BOARD_TABS.map((t) => ({ value: t.value, label: t.label }))}
              value={tab}
              onChange={(v) => choose('tab', v, 'top')}
            />
          )}
          {!none && tab !== 'yours' && (
            <div className={s.filters}>
              <Select look="bare" label="Kind" value={kind} options={kinds} onChange={(v) => choose('kind', v, 'all')} />
              <Select look="bare" label="Show" value={show} options={shows} onChange={(v) => choose('show', v, 'active')} />
            </div>
          )}
        </div>
        {fb.partial && (
          <ReadFailed onRetry={fb.retry} busy={fb.refreshing} offline="The rest loads when you’re back online.">
            {FEEDBACK_COPY.partial}
          </ReadFailed>
        )}
        {view.length ? (
          <>
            <h2 id={listId} className="sr">
              {view.length === 1 ? 'One piece of feedback' : `${view.length} pieces of feedback`}
            </h2>
            <div className={s.panel}>
              <ul role="list" className={s.list} aria-labelledby={listId}>
                {view.map((item) => (
                  <Row
                    key={item.uri}
                    item={item}
                    profile={byDid.get(item.did)}
                    moderator={fb.isModerator}
                    onVote={() => vote(item)}
                    onStatus={(v) => quickStatus(item, v)}
                  />
                ))}
              </ul>
            </div>
          </>
        ) : (
          <Empty title={empty.title} icon={<Icons.bubble size={22} />}>
            {empty.line}
          </Empty>
        )}
        {fb.hasMore && tab !== 'yours' && (
          <div>
            <Button variant="secondary" size="sm" busy={fb.loadingMore} busyLabel="Loading more" onClick={() => fb.more()}>
              {FEEDBACK_COPY.more}
            </Button>
          </div>
        )}
        <PrivacyNote kind="public">{FEEDBACK_COPY.public}</PrivacyNote>
      </div>
    )
  }

  return (
    <Screen name="feedback" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader
          title={FEEDBACK_COPY.title}
          back={back}
          titleId={titleId}
          backActions={
            // Who moderates is the owner's to say, once the board is made.
            fb.isOwner && fb.space ? <Menu label="More" items={[{ label: FEEDBACK_COPY.moderators.item, onSelect: () => setModeratorsOpen(true) }]} /> : null
          }
        />
        <ScreenBody>{body}</ScreenBody>
      </SubColumn>
      {sheet}
      {fb.isOwner && fb.space && <ModeratorsSheet open={moderatorsOpen} onClose={() => setModeratorsOpen(false)} members={fb.members} me={fb.me} guard={guard} />}
    </Screen>
  )
}

// One piece of feedback on the board. The words are the link; the vote and a
// moderator's status sit outside it, each its own control.
function Row({ item, profile, moderator, onVote, onStatus }) {
  const meta = [
    item.pinned ? FEEDBACK_COPY.pinned : null,
    item.hidden ? FEEDBACK_COPY.hidden.reply : null,
    item.kindLabel || null,
    // A moderator's select beside the row already says the status.
    !moderator && item.status ? <strong key="st">{stateLabel(item.state)}</strong> : null,
    authorWords(item, profile),
    relativeTime(item.createdAt),
    replyWords(item.replies) || null,
  ].filter(Boolean)
  return (
    <li className={s.row}>
      <div className={s.rowVote}>
        <VoteButton item={item} onVote={onVote} />
      </div>
      <Link to={feedbackItemPath(item.did, item.rkey)} className={s.rowWords}>
        <span className={s.rowTitle}>{item.title}</span>
        <span className={s.rowMeta}>
          {meta.map((part, i) => (
            <Fragment key={i}>
              <span className={s.rowPart}>
                {part}
                {i < meta.length - 1 ? ' ·' : ''}
              </span>{' '}
            </Fragment>
          ))}
        </span>
      </Link>
      {moderator && (
        <div className={s.rowTools}>
          <Select look="bare" size="sm" label={`${FEEDBACK_COPY.status.rowLabel}: ${item.title}`} value={item.state} options={STATE_OPTIONS} onChange={onStatus} />
        </div>
      )}
    </li>
  )
}
