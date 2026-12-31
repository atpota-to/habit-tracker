// First run, the profile step (data-map §6.13): how friends see you. With a
// Bluesky profile: Use Bluesky (writes nothing; the app reads it), Import and
// edit (a copy for this app) or Start fresh (your own name and words; what
// you leave blank, and the picture until you choose one, keep coming from
// Bluesky, because a profile here overrides Bluesky field by field). Without
// one: a name, a picture and a line about you. When Bluesky couldn't be
// asked (offline, a server error) the step says so and tries again; it never
// takes that for "no profile". Nothing is written until Finish
// (FirstRun → hooks/useProfileDraft#commitOnboardingProfile).
//
// Your Bluesky follows and blocks (D-36) ask under it, once hooks/useBskyGraph
// has found some and the AppView can count them: a switch each, on at first
// as "Use Bluesky" is, and written only by Finish. While it reads, one line
// says so; with nobody there, or no answer, the step says nothing of it
// (Settings has the same switches).
//
// A pending ?ref= invite (state.pendingReferrer, latched by FirstRun) asks
// after the editor: "Did Mira Okafor invite you?" It is the same prompt the
// Settings row opens (settings/ReferralSheet#ReferralPrompt over
// hooks/useReferralInvite: one name lookup, one yes, no and follow), which
// keeps the answer for the session, so Back and Next never ask it twice.
// The step's one privacy sentence says a yes is a public record naming who
// invited you, and Yes is described by it; once the invite is answered no
// (or was already answered), that clause no longer changes anything, so the
// sentence is the profile's alone (and an invite-only step has none).
import { useId, useRef } from 'react'
import { Avatar, Button, ChoiceCard, ChoiceGroup, Field, PrivacyNote, TextArea } from '../../ui'
import { useReferralInvite } from '../../hooks/useReferralInvite.js'
import { BIO_MAX, DISPLAY_NAME_MAX } from '../../utils/profile.js'
import { INVITE_PUBLIC } from '../../utils/referrals.js'
import { GRAPH_TITLE } from '../../utils/bskyGraph.js'
import BskyGraphChoice from '../shared/BskyGraphChoice.jsx'
import { ReferralPrompt } from '../settings/ReferralSheet.jsx'
import s from './FirstRun.module.css'

const MODES = [
  { value: 'sync', title: 'Use Bluesky', description: 'Your Bluesky name and picture. A change there shows here too.' },
  { value: 'import', title: 'Import and edit', description: 'A copy for this app, yours to change.' },
  { value: 'fresh', title: 'Start fresh', description: 'Your own name and picture for this app. Anything you leave blank comes from Bluesky.' },
]

/**
 * The picture: a preview and Choose, over a hidden file input. Remove only
 * takes back a picked file (the preview then shows what will really be
 * used, your Bluesky picture if there is one).
 */
function PicturePicker({ image, name, online }) {
  const input = useRef(null)
  const picked = image.draft instanceof File
  return (
    <div className={s.picture}>
      <Avatar name={name || 'You'} src={image.url || undefined} size={76} />
      <div className={s.pictureActions}>
        <input
          ref={input}
          type="file"
          accept="image/*"
          className="sr"
          tabIndex={-1}
          aria-hidden="true"
          onChange={(e) => {
            const f = e.target.files?.[0]
            if (f) image.pick(f)
            e.target.value = ''
          }}
        />
        <Button variant="secondary" size="sm" onClick={() => input.current?.click()}>
          {image.url ? 'Choose another picture' : 'Choose a picture'}
        </Button>
        {picked && (
          <Button variant="secondary" size="sm" onClick={image.reset}>
            Remove
          </Button>
        )}
        {!online && <p className={s.note}>A picture needs a connection to save. The rest saves now and syncs later.</p>}
      </div>
    </div>
  )
}

function Editor({ draft, online, namePlaceholder }) {
  return (
    <div className={s.editor}>
      <PicturePicker image={draft.avatar} name={draft.displayName || namePlaceholder} online={online} />
      <Field
        label="Name"
        value={draft.displayName}
        maxLength={DISPLAY_NAME_MAX}
        placeholder={namePlaceholder || undefined}
        onChange={(e) => draft.setDisplayName(e.target.value)}
        autoComplete="name"
      />
      <TextArea
        label="About you"
        note="optional"
        rows={3}
        maxLength={BIO_MAX}
        value={draft.description}
        onChange={(e) => draft.setDescription(e.target.value)}
      />
    </div>
  )
}

export default function ProfileStep({
  titleId,
  titleRef,
  showProfile,
  bsky,
  bskyStatus,
  onRetryBsky,
  mode,
  onMode,
  draft,
  session,
  referrer,
  online,
  graph,
  graphSettings,
  graphValue,
  onGraph,
}) {
  const noteId = useId()
  const graphId = useId()
  // The invite clause stays while the question is open or answered yes (the
  // record it names is then written); after a no it says nothing you can act on.
  const invite = useReferralInvite(referrer)
  const inviteOpen = !!referrer?.did && invite.answer !== 'no' && invite.answer !== 'none' && invite.answer !== 'self'
  // 'checking' is a retry after 'failed': the editor stays while it runs.
  const known = bskyStatus !== 'pending'
  const checking = bskyStatus === 'pending' || bskyStatus === 'checking'
  const editing = !bsky || mode !== 'sync'
  const bskyName = bsky?.displayName || session?.displayName || session?.handle || ''
  // In Start fresh a blank name falls back to Bluesky's, so the field says which.
  const namePlaceholder = bsky && mode === 'fresh' ? bskyName : ''
  return (
    <>
      <div className={s.head}>
        <h1 id={titleId} ref={titleRef} tabIndex={-1} className={s.title}>
          {showProfile ? 'How friends see you' : 'An invite'}
        </h1>
        {showProfile && <p className={s.lede}>Your name and picture show beside what you share. You can change them any time in You.</p>}
      </div>

      {showProfile && checking && (
        <p className={s.note} role="status">
          Checking for your Bluesky profile
        </p>
      )}

      {showProfile && bskyStatus === 'failed' && (
        <div className={s.retry} role="status">
          <p className={s.note}>
            {online ? 'Couldn’t check for your Bluesky profile.' : 'You’re offline, so your Bluesky profile can’t be checked.'} What you type here is
            saved, and anything you leave blank still comes from Bluesky.
          </p>
          {online && (
            <Button variant="text" size="sm" onClick={onRetryBsky}>
              Try again
            </Button>
          )}
        </div>
      )}

      {showProfile && bsky && (
        <>
          <div className={s.bsky}>
            <Avatar name={bskyName} src={session?.avatar || undefined} size={44} />
            <span className={s.bskyWords}>
              <span className={s.bskyName}>{bskyName}</span>
              {session?.handle && <span className={s.bskyHandle}>@{session.handle} on Bluesky</span>}
            </span>
          </div>
          <ChoiceGroup legend="Your profile here" hideLegend value={mode} onChange={onMode}>
            {MODES.map((m) => (
              <ChoiceCard key={m.value} value={m.value} title={m.title} description={m.description} />
            ))}
          </ChoiceGroup>
        </>
      )}

      {showProfile && known && editing && <Editor draft={draft} online={online} namePlaceholder={namePlaceholder} />}

      {graph.status === 'checking' && !checking && (
        <p className={s.note} role="status">
          Checking who you follow and block on Bluesky
        </p>
      )}

      {graph.status === 'found' && (
        <section aria-labelledby={graphId} className={s.who}>
          <h2 id={graphId} className={s.h2}>
            {GRAPH_TITLE}
          </h2>
          <BskyGraphChoice read={graph.read} settings={graphSettings} value={graphValue} onChange={onGraph} legend={GRAPH_TITLE} />
        </section>
      )}

      {referrer?.did && <ReferralPrompt referrer={referrer} describedBy={noteId} />}

      {showProfile ? (
        <PrivacyNote kind="public" id={noteId}>
          {inviteOpen
            ? 'Your profile is public, like a Bluesky profile, and a yes to the invite is a public record that names who invited you.'
            : 'Your profile is public, like a Bluesky profile.'}
        </PrivacyNote>
      ) : (
        inviteOpen && (
          <PrivacyNote kind="public" id={noteId}>
            {INVITE_PUBLIC}
          </PrivacyNote>
        )
      )}
    </>
  )
}
