// Moderation (/settings/moderation; D-64, docs/MODERATION.md §4): the
// moderators' page. Three views of one read (/moderation/review):
//
//   Reports   the open reports, grouped by what they are about, each opening
//             a sheet with who sent what and the actions
//   Hidden    what stands now (accounts kept off feeds or not shown, records
//             hidden), each with the button that undoes it
//   Log       the last hundred actions, by every moderator
//
// Only a moderator gets here: the row in Settings is drawn for nobody else,
// and for anyone who types the address the page says so and reads nothing.
// The server checks every call itself. Nobody is told they were reported,
// hidden or kept off feeds, and the page says so once.
//
// Nothing here is kept on the device (state/moderationStore.js). A read that
// failed says so, with Try again: an empty queue is only ever a whole answer.
import { useId, useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import { Avatar, Button, Empty, Icons, List, ListRow, Loading, ResponsiveSheet, Section, Segmented, SkeletonRow, SubColumn } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { FEEDBACK_PATH, activityPath, challengePath, feedbackItemPath, profilePath, trackerPath } from '../../app/nav.js'
import { openModerate } from '../../app/overlays.js'
import { useModerator } from '../../hooks/useModerator.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useYouBack } from '../../hooks/useYouBack.js'
import { refreshModeration } from '../../state/moderationStore.js'
import { useOnline } from '../../state/syncStore.js'
import { dateInWords } from '../../utils/format.js'
import {
  FEEDBACK_ELSEWHERE,
  MOD_EMPTY,
  MOD_NOTE,
  MOD_ROW,
  MOD_VIEWS,
  MOD_WORDS,
  excerptLine,
  groupRow,
  liftWords,
  logRow,
  canHide,
  feedbackSubject,
  moderatorChoices,
  reportGroups,
  reportLine,
  reportsCount,
  standingLists,
  standingWords,
  subjectTitle,
} from '../../utils/moderator.js'
import { runChoice, runDismiss, runLift } from '../moderation/moderate.js'
import s from './Settings.module.css'

const DAY = { weekday: undefined, year: undefined, month: 'short', day: 'numeric' }
const dayOf = (iso) => {
  const d = iso ? new Date(iso) : null
  return d && !Number.isNaN(d.getTime()) ? dateInWords(d, DAY) : ''
}

/** Where a subject opens: a record's page, else its account's profile. */
function subjectHref(subject) {
  if (!subject?.uri || subject.type === 'account') return profilePath(subject?.did)
  if (subject.type === 'entry') return activityPath(subject.uri)
  if (subject.type === 'tracker') return trackerPath(subject.uri)
  if (subject.type === 'challenge') return challengePath(subject.uri)
  return profilePath(subject.did)
}

const personOf = (byDid, did) => {
  const p = byDid.get(did)
  return { did, handle: p?.handle || undefined, name: p?.displayName || undefined }
}
const face = (byDid, did) => {
  const p = byDid.get(did)
  return <Avatar name={p?.displayName || p?.handle || ''} src={p?.avatar || undefined} size={40} />
}

/* ---- a group of reports: who sent what, and what to do ---------------------- */

function GroupSheet({ open, group, mod, byDid, excerpts, onClose }) {
  const [busy, setBusy] = useState('')
  if (!group) return null
  const subject = group.subject
  const person = personOf(byDid, subject.did)
  const target = { ...subject, handle: person.handle, name: person.name }
  const record = subject.type !== 'account'
  // A report may be about a record that can't be hidden (one in a space):
  // its reports are dismissed, and its account can still be acted on.
  const hideable = canHide(subject)
  const onBoard = feedbackSubject(subject)
  const line = excerptLine(excerpts[subject.uri], 280)
  // A record's own choice, then the account's two levels, named.
  const choices = [
    ...(hideable ? moderatorChoices(target, mod.index, { account: false }) : []),
    ...moderatorChoices({ type: 'account', did: subject.did, handle: person.handle, name: person.name }, mod.index, { named: true }),
  ]
  const run = async (choice) => {
    if (busy) return
    if (choice.confirm) {
      onClose()
      openModerate({ type: 'account', did: subject.did, handle: person.handle, name: person.name }, choice)
      return
    }
    setBusy(choice.key)
    const done = await runChoice(mod, choice, choice.action === 'hide' || choice.key === 'show' ? target : { ...target, type: 'account', uri: null })
    setBusy('')
    if (done) onClose()
  }
  const dismiss = async () => {
    if (busy) return
    setBusy('dismiss')
    const done = await runDismiss(mod, target)
    setBusy('')
    if (done) onClose()
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={subjectTitle(subject, person)}
      description={line || undefined}
      footer={
        <Button variant="secondary" full busy={busy === 'dismiss'} onClick={dismiss}>
          {MOD_WORDS.dismiss} {reportsCount(group.count)}
        </Button>
      }
    >
      <div className={s.sheetBody}>
        <List label={reportsCount(group.count)}>
          {group.reports.map((r) => {
            const w = reportLine(r, personOf(byDid, r.reporter), dayOf(r.at))
            return <ListRow key={r.id} title={w.title} subtitle={w.subtitle} chevron={false} />
          })}
        </List>
        <div className={s.sheetExtra}>
          {choices.map((c) => (
            <Button key={c.key} variant="secondary" full busy={busy === c.key} onClick={() => run(c)}>
              {c.label}
            </Button>
          ))}
          {/* Feedback (D-61) is another app's record: the index can't hide it, its board can. */}
          {onBoard && <p className={s.sheetNote}>{FEEDBACK_ELSEWHERE}</p>}
          {onBoard ? (
            <Button variant="text" full href={onBoard.reply ? FEEDBACK_PATH : feedbackItemPath(onBoard.did, onBoard.rkey)} linkAs={Link} onClick={onClose}>
              {onBoard.reply ? 'Open the feedback board' : 'Open it'}
            </Button>
          ) : (
            <Button variant="text" full href={hideable ? subjectHref(subject) : profilePath(subject.did)} linkAs={Link} onClick={onClose}>
              {hideable ? 'Open it' : 'Open their profile'}
            </Button>
          )}
        </div>
      </div>
    </ResponsiveSheet>
  )
}

/* ---- the three views ------------------------------------------------------- */

function Reports({ groups, mod, byDid, excerpts }) {
  const listId = useId()
  // The last group opened stays mounted while its sheet plays out.
  const [sheet, setSheet] = useState({ key: null, open: false })
  const group = groups.find((g) => g.key === sheet.key) || null
  if (!groups.length) {
    return (
      <Empty title={MOD_EMPTY.reports.title} icon={<Icons.flag size={22} />}>
        {MOD_EMPTY.reports.line}
      </Empty>
    )
  }
  return (
    <>
      <h2 id={listId} className="sr">
        Open reports
      </h2>
      <div className={s.panel}>
        <List labelledBy={listId}>
          {groups.map((g) => {
            const w = groupRow(g, { person: personOf(byDid, g.subject.did), excerpt: excerpts[g.subject.uri] })
            return <ListRow key={g.key} title={w.title} subtitle={w.subtitle} value={w.value} leading={face(byDid, g.subject.did)} onClick={() => setSheet({ key: g.key, open: true })} />
          })}
        </List>
      </div>
      <GroupSheet open={sheet.open && !!group} group={group} mod={mod} byDid={byDid} excerpts={excerpts} onClose={() => setSheet((x) => ({ ...x, open: false }))} />
    </>
  )
}

function Standing({ standing, mod, byDid, excerpts }) {
  const { accounts, records } = useMemo(() => standingLists(standing), [standing])
  const [busy, setBusy] = useState(null)
  const lift = async (action) => {
    if (busy != null) return
    setBusy(action.id)
    await runLift(mod, action, personOf(byDid, action.did))
    setBusy(null)
  }
  if (!accounts.length && !records.length) {
    return (
      <Empty title={MOD_EMPTY.hidden.title} icon={<Icons.eyeOff size={22} />}>
        {MOD_EMPTY.hidden.line}
      </Empty>
    )
  }
  const row = (a) => {
    const person = personOf(byDid, a.did)
    const title = subjectTitle({ type: a.type, uri: a.uri }, person)
    const line = a.uri ? excerptLine(excerpts[a.uri]) : standingWords(a)
    const words = liftWords(a)
    return (
      <ListRow
        key={a.id}
        title={title}
        subtitle={[line, dayOf(a.at)].filter(Boolean).join(' · ')}
        leading={face(byDid, a.did)}
        href={subjectHref({ type: a.type, did: a.did, uri: a.uri })}
        linkAs={Link}
        trailing={
          <Button variant="secondary" size="sm" busy={busy === a.id} aria-label={`${words}: ${title}`} onClick={() => lift(a)}>
            {words}
          </Button>
        }
      />
    )
  }
  return (
    <div className={s.sections}>
      {accounts.length > 0 && (
        <Section title="Accounts">
          <div className={s.panel}>
            <List label="Accounts">{accounts.map(row)}</List>
          </div>
        </Section>
      )}
      {records.length > 0 && (
        <Section title="Hidden for everyone">
          <div className={s.panel}>
            <List label="Hidden for everyone">{records.map(row)}</List>
          </div>
        </Section>
      )}
    </div>
  )
}

function Log({ log, byDid }) {
  const listId = useId()
  if (!log.length) {
    return (
      <Empty title={MOD_EMPTY.log.title} icon={<Icons.noteDoc size={22} />}>
        {MOD_EMPTY.log.line}
      </Empty>
    )
  }
  return (
    <>
      <h2 id={listId} className="sr">
        What moderators did
      </h2>
      <div className={s.panel}>
        <List labelledBy={listId}>
          {log.map((a) => {
            const w = logRow(a, { person: personOf(byDid, a.did), by: personOf(byDid, a.by), day: dayOf(a.at), liftedDay: dayOf(a.liftedAt) })
            return <ListRow key={a.id} title={w.title} subtitle={w.subtitle} chevron={false} />
          })}
        </List>
      </div>
    </>
  )
}

/* ---- the page -------------------------------------------------------------- */

export default function Moderation() {
  const back = useYouBack('settings')
  const titleId = useId()
  const online = useOnline()
  const mod = useModerator()
  const [view, setView] = useState('reports')
  const [again, setAgain] = useState(false)
  const state = mod.state
  const reports = state?.reports || []
  const standing = state?.standing || []
  const log = state?.log || []
  const excerpts = state?.excerpts || {}
  const groups = useMemo(() => reportGroups(reports), [reports])
  // Everyone a row names: who it is about, who reported, which moderator.
  const dids = useMemo(() => {
    const all = new Set()
    for (const g of groups) {
      all.add(g.subject.did)
      for (const r of g.reports) if (r.reporter) all.add(r.reporter)
    }
    for (const a of [...standing, ...log]) {
      if (a.did) all.add(a.did)
      if (a.by && a.by !== 'deleted') all.add(a.by)
    }
    return [...all].slice(0, 200)
  }, [groups, standing, log])
  const profiles = useProfiles(dids)
  const byDid = useMemo(() => new Map((profiles || []).map((p) => [p.did, p])), [profiles])

  const retry = async () => {
    if (again) return
    setAgain(true)
    await refreshModeration(mod.client, mod.did)
    setAgain(false)
  }

  let body
  if (!mod.moderator) {
    body = (
      <Empty title="This page is for moderators" icon={<Icons.lock size={22} />}>
        This account isn’t one.
      </Empty>
    )
  } else if (!state || state.status === 'idle' || state.status === 'loading') {
    body = (
      <Loading label="Loading the reports">
        <div className={s.panel}>
          <SkeletonRow />
          <SkeletonRow />
        </div>
      </Loading>
    )
  } else if (state.status === 'error') {
    const unset = state.error?.code === 'not_configured'
    body = (
      <Empty
        title={unset ? 'Moderation isn’t set up yet' : 'The reports didn’t load'}
        icon={<Icons.alert size={22} />}
        live
        action={
          online === false || unset ? undefined : (
            <Button variant="secondary" busy={again} busyLabel="Loading" onClick={retry}>
              Try again
            </Button>
          )
        }
      >
        {unset ? 'The server has nowhere to keep it yet.' : online === false ? 'They load when you’re back online.' : 'Check the connection and try again.'}
      </Empty>
    )
  } else {
    // How many wait, the figure Settings' row says, not how many rows they make.
    const views = MOD_VIEWS.map((v) => (v.value === 'reports' && reports.length ? { ...v, label: `${v.label} ${reports.length}` } : v))
    body = (
      <div className={s.stack}>
        <Segmented kind="filter" label="Show" value={view} onChange={setView} items={views} />
        {/* A later read that failed keeps what was held, and says it is not fresh. */}
        {state.error && (
          <p className={s.sheetNote} role="status">
            This couldn’t be read again just now. What’s here is from the last time it loaded.
          </p>
        )}
        {view === 'reports' && <Reports groups={groups} mod={mod} byDid={byDid} excerpts={excerpts} />}
        {view === 'hidden' && <Standing standing={standing} mod={mod} byDid={byDid} excerpts={excerpts} />}
        {view === 'log' && <Log log={log} byDid={byDid} />}
        <p className={s.sheetNote}>{MOD_NOTE}</p>
      </div>
    )
  }

  return (
    <Screen name="moderation" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader title={MOD_ROW} back={back} titleId={titleId} />
        <ScreenBody>{body}</ScreenBody>
      </SubColumn>
    </Screen>
  )
}
