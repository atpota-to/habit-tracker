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
// A pending ?ref= invite (state.pendingReferrer) asks after the editor:
// "Did Mira Okafor invite you?" Yes writes the referral record
// (acceptReferral, plus a follow when asked; the follow is only offered once
// the inviter has a name or handle), No thanks writes nothing. The answer
// lives in FirstRun, so Back and Next never ask it twice.
import { useRef } from 'react'
import { Avatar, Button, Card, Checkbox, ChoiceCard, ChoiceGroup, Field, PrivacyNote, TextArea } from '../../ui'
import { BIO_MAX, DISPLAY_NAME_MAX } from '../../utils/profile.js'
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
          <Button variant="text" size="sm" onClick={image.reset}>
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

/** The invite (a ?ref= link), asked as a question; once answered, only the answer. */
function Invite({ name, handle, invite, onAnswer, onFollow }) {
  const { answer, follow, busy } = invite
  return (
    <Card className={s.invite}>
      <div className={s.inviteBody}>
        <div className={s.inviteHead}>
          <h2 className={s.inviteTitle}>{name ? `Did ${name} invite you?` : 'Did someone invite you?'}</h2>
          {handle && handle !== name && <p className={s.inviteHandle}>{handle}</p>}
        </div>
        {answer == null ? (
          <>
            <p className={s.inviteText}>Say yes and they get the credit for bringing you here.</p>
            {name && <Checkbox label="Also follow them" checked={follow} onChange={(e) => onFollow(e.target.checked)} disabled={busy} />}
            <div className={s.inviteActions}>
              <Button variant="secondary" size="sm" busy={busy} busyLabel="Saving" onClick={() => onAnswer(true)}>
                Yes
              </Button>
              <Button variant="text" size="sm" onClick={() => onAnswer(false)} disabled={busy}>
                No thanks
              </Button>
            </div>
          </>
        ) : null}
        <p className={s.inviteText} role="status">
          {answer === 'yes'
            ? name
              ? `Thanks. ${name} gets the credit.`
              : 'Thanks. They get the credit.'
            : answer === 'no'
              ? 'No problem. Nothing was saved.'
              : answer === 'none'
                ? 'That invite was already answered.'
                : ''}
        </p>
      </div>
    </Card>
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
  inviter,
  invite,
  onInvite,
  onInviteFollow,
  online,
}) {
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

      {referrer && (
        <Invite name={inviter.name} handle={inviter.handle} invite={invite} onAnswer={onInvite} onFollow={onInviteFollow} />
      )}

      {showProfile ? (
        <PrivacyNote kind="public">
          {referrer ? 'Your profile is public, like a Bluesky profile, and so is saying yes to an invite.' : 'Your profile is public, like a Bluesky profile.'}
        </PrivacyNote>
      ) : (
        referrer && <PrivacyNote kind="public">Saying yes to an invite is public, like a Bluesky post.</PrivacyNote>
      )}
    </>
  )
}
