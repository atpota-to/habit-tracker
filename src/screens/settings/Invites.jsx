// Invite friends (/settings/invites; plan P6.15, data-map §6.12, §3.6; not
// drawn: built from the settings pages' sections, D16's rows, Button,
// ProgressBar and PrivacyNote, as Private spaces is).
//
//   Your link        what the link does (it carries your handle, so whoever
//                    signs up through it can say you invited them), the
//                    primary: Share your link (the system share sheet) or
//                    Copy your link where there is none (screens/friends/
//                    share.js), and Post the invite on Bluesky (the composer
//                    with utils/shareText.js#referralInvitePayload). The link
//                    is the one the post carries: the app's address with
//                    ?ref=<your handle> (utils/appLink.js#buildAppLink), which
//                    lands on Home and unfurls as the app's own card.
//   Joined through your link   the count (hooks/useReferralStats over
//                    referralService.readReferralCount: AppView), as a figure
//                    and a plain noun ("4 people"; the heading says the
//                    rest). Dark, it says counting comes online soon;
//                    configured but not yet seen answering, a 0 is hedged; a
//                    read that failed says so (an error: ink with the alert
//                    icon, in a polite region there from the start, so it is
//                    announced, and again when a second count fails) and
//                    offers to count again; offline, it says it needs a
//                    connection. Never a made-up figure. While it first
//                    counts, one line's shape: the common answer is a line.
//                    Count again keeps its button, busy, while it counts
//                    (the shape would take it, and focus, away); a count that
//                    lands without one takes focus to what it reads.
//   What it earns    the ladder (utils/referrals.js#invitesModel): the next
//                    step and a bar toward it (how far you are is the bar's
//                    value, "4 of 10", for a screen reader: the figure above
//                    already prints the count), then one row per step (the
//                    badge and the rank it earns, Reached once it is, the
//                    highest reached marked as where you are), and the XP
//                    each person earns you. Only rewards that exist: the
//                    model leaves out referralService's premium colour
//                    schemes (the app has System, Light and Dark only) and
//                    free supporter perks (none exist yet).
//   One privacy sentence: who joined through your link is public.
// Opened from You or from Settings, its way back names which
// (hooks/useYouBack).
import { useEffect, useId, useRef, useState } from 'react'
import { AlertIcon, Button, Card, Icons, List, ListRow, Loading, PrivacyNote, ProgressBar, Section, Skeleton, SubColumn } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { useAuth } from '../../hooks/useAuth.js'
import { useReferralStats } from '../../hooks/useReferralStats.js'
import { useYouBack } from '../../hooks/useYouBack.js'
import { openBskyCompose } from '../../state/uiStore.js'
import { referralInvitePayload } from '../../utils/shareText.js'
import { INVITES_PUBLIC, invitesModel } from '../../utils/referrals.js'
import { canShare, copyLink, inviteLink, shareLink } from '../friends/share.js'
import { BadgeIcon } from '../you/BadgeIcon.jsx'
import s from './Invites.module.css'

function YourLink({ session, payload }) {
  const link = payload?.link || inviteLink(session)
  const sharing = canShare()
  const handle = session?.handle ? `@${String(session.handle).replace(/^@/, '')}` : ''
  const share = () => (sharing ? shareLink({ url: link, title: 'Track with me', text: payload?.message }, 'Invite link') : copyLink(link, 'Invite link'))
  return (
    <Section title="Your link" className={s.panel}>
      <p className={s.line}>
        {handle ? `It carries your handle, ${handle}, ` : 'It carries your account, '}
        so anyone who signs up through it can say you invited them.
      </p>
      <div className={s.actions}>
        <Button size="sm" icon={sharing ? <Icons.share size={18} /> : undefined} onClick={share}>
          {sharing ? 'Share your link' : 'Copy your link'}
        </Button>
        <Button variant="secondary" size="sm" onClick={() => payload && openBskyCompose(payload)} disabled={!payload}>
          Post the invite on Bluesky
        </Button>
      </div>
    </Section>
  )
}

/**
 * Count again: `busy` from the press until that read comes back
 * (`stats.settled` moves); then, if its button went with the answer, focus
 * goes to `reading` (the figure, or the line said in its place).
 */
function useCountAgain(stats) {
  const [at, setAt] = useState(null)
  const busy = at != null && at === stats.settled && stats.online
  const reading = useRef(null)
  const was = useRef(false)
  useEffect(() => {
    if (busy) {
      was.current = true
      return
    }
    if (!was.current) return
    was.current = false
    const el = document.activeElement
    if (!el || el === document.body) reading.current?.focus({ preventScroll: true })
  }, [busy])
  const press = () => {
    setAt(stats.settled)
    stats.refresh()
  }
  return { busy, press, reading }
}

function Joined({ m, stats, again }) {
  const { reading } = m
  const failed = stats.failed && stats.online && (!stats.loading || again.busy)
  let body = null
  let countAgain = false
  if (stats.loading && !again.busy && stats.state !== 'dark') {
    body = (
      <Loading label="Counting who joined through your link">
        <div className={s.lineSkeleton}>
          <Skeleton width="60%" height={14} />
        </div>
      </Loading>
    )
  } else if (failed) {
    countAgain = true
  } else if (reading.figure) {
    body = (
      <>
        <p ref={again.reading} tabIndex={-1} className={s.reading}>
          <span className={s.figure}>{reading.figure}</span> <span className={s.noun}>{reading.noun}</span>
        </p>
        <p className={s.line}>{`${m.xp.toLocaleString()} XP toward your level so far.`}</p>
      </>
    )
  } else {
    body = (
      <p ref={again.reading} tabIndex={-1} className={s.line}>
        {reading.line}
      </p>
    )
    countAgain = stats.state === 'unknown' && stats.online
  }
  return (
    <Section title="Joined through your link" className={s.panel}>
      <div role="status">
        {/* Keyed by the reads that came back, so a second failure is said again. */}
        {failed && (
          <p key={stats.settled} className={s.failed}>
            <AlertIcon />
            <span>{reading.line}</span>
          </p>
        )}
      </div>
      {body}
      {/* One Count again in one place, so a failed count that comes back
          hedged (a 0 the AppView hasn't proved) keeps the same button, and
          focus on it. */}
      {countAgain && (
        <div className={s.actions}>
          <Button variant="secondary" size="sm" busy={again.busy} busyLabel="Counting" onClick={again.press}>
            Count again
          </Button>
        </div>
      )}
    </Section>
  )
}

/** A step that earns a rank alone (Champion): the badge's circle with a trophy. */
function RankMark({ reached }) {
  return (
    <span className={s.rankMark} data-reached={reached || undefined} aria-hidden="true">
      <Icons.trophy size={17} />
    </span>
  )
}

function Ladder({ m }) {
  return (
    <Section title="What it earns" className={s.panel}>
      {m.next && (
        <Card tone="sunken" className={s.next}>
          {/* The bar is named by these words, so they are said once, by it. */}
          <p className={s.nextWords} aria-hidden="true">
            {m.next.words}
          </p>
          <ProgressBar value={m.progress.value} max={m.progress.max} tone="ink" label={m.next.words} valueText={m.progress.words} />
        </Card>
      )}
      <List label="What invites earn" className={s.steps}>
        {m.steps.map((st) => (
          <ListRow
            key={st.at}
            size="lg"
            current={st.current ? 'step' : false}
            leading={st.badge ? <BadgeIcon id={st.badge.id} locked={!st.reached} /> : <RankMark reached={st.reached} />}
            title={<span className={s.stepTitle}>{st.people}</span>}
            subtitle={st.words}
            value={st.reached ? 'Reached' : undefined}
            chevron={false}
          />
        ))}
      </List>
      <p className={s.line}>{m.xpWords}</p>
    </Section>
  )
}

export default function Invites() {
  const back = useYouBack('settings')
  const titleId = useId()
  const { session } = useAuth()
  const stats = useReferralStats()
  const again = useCountAgain(stats)
  // A Count again keeps saying what the last count did until its own lands.
  const m = invitesModel({ count: stats.count, state: stats.state, online: stats.online, loading: stats.loading && !again.busy, failed: stats.failed })
  const payload = referralInvitePayload({ session })
  return (
    <Screen name="invites" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader title="Invite friends" back={back} titleId={titleId} />
        <ScreenBody>
          <div className={s.sections}>
            <YourLink session={session} payload={payload} />
            <Joined m={m} stats={stats} again={again} />
            <Ladder m={m} />
            <PrivacyNote kind="public" className={s.note}>
              {INVITES_PUBLIC}
            </PrivacyNote>
          </div>
        </ScreenBody>
      </SubColumn>
    </Screen>
  )
}
