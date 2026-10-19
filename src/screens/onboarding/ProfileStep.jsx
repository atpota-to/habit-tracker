// First run, the profile step (data-map §6.13): how friends see you. With a
// Bluesky profile: Use Bluesky (writes nothing; the app reads it), Import and
// edit (a copy for this app) or Start fresh. Without one: a name, a picture
// and a line about you. Nothing is written until Finish
// (hooks/useProfileDraft#commitOnboardingProfile), so Back and Skip lose
// nothing. When a ?ref= invite is pending (state.pendingReferrer), the
// invite asks here, and is answered at once: Yes writes the referral record
// (acceptReferral, plus a follow when asked), No thanks writes nothing.
import { useEffect, useRef, useState } from 'react'
import { Avatar, Button, Card, Checkbox, ChoiceCard, ChoiceGroup, Field, PrivacyNote, TextArea } from '../../ui'
import { BIO_MAX, DISPLAY_NAME_MAX } from '../../utils/profile.js'
import { acceptReferral, declineReferral, followUser } from '../../state/trackerStore.js'
import { getProfiles } from '../../services/bskyService.js'
import { pushToast } from '../../state/toastStore.js'
import s from './FirstRun.module.css'

const MODES = [
  { value: 'sync', title: 'Use Bluesky', description: 'Your Bluesky name and picture. A change there shows here too.' },
  { value: 'import', title: 'Import and edit', description: 'A copy for this app, yours to change.' },
  { value: 'fresh', title: 'Start fresh', description: 'A name and picture just for this app.' },
]

/** The picked picture: a preview, Choose and Remove, over a hidden file input. */
function PicturePicker({ image, name, online }) {
  const input = useRef(null)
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
        {image.url && (
          <Button variant="text" size="sm" onClick={image.remove}>
            Remove
          </Button>
        )}
        {!online && <p className={s.note}>A picture needs a connection to save. The rest saves now and syncs later.</p>}
      </div>
    </div>
  )
}

function Editor({ draft, online, nameRef }) {
  return (
    <div className={s.editor}>
      <PicturePicker image={draft.avatar} name={draft.displayName} online={online} />
      <Field
        ref={nameRef}
        label="Name"
        value={draft.displayName}
        maxLength={DISPLAY_NAME_MAX}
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

/** The invite (a ?ref= link): who asked you here, and Yes or No thanks. */
function Invite({ referrer }) {
  const [who, setWho] = useState(() => (referrer.ref && !referrer.ref.startsWith('did:') ? `@${referrer.ref.replace(/^@/, '')}` : 'Someone'))
  const [follow, setFollow] = useState(false)
  const [answer, setAnswer] = useState(null)
  const [busy, setBusy] = useState(false)
  useEffect(() => {
    let live = true
    getProfiles([referrer.did]).then((m) => {
      const p = m.get(referrer.did)
      if (live && p) setWho(p.displayName || `@${p.handle}`)
    })
    return () => {
      live = false
    }
  }, [referrer.did])

  const yes = async () => {
    setBusy(true)
    try {
      const res = await acceptReferral()
      if (follow) await followUser(referrer.did)
      setAnswer(res?.ok === false ? 'none' : 'yes')
    } catch {
      pushToast('Couldn’t save that. Try again from Settings.', 'error')
      setAnswer('none')
    } finally {
      setBusy(false)
    }
  }
  const no = () => {
    declineReferral()
    setAnswer('no')
  }

  return (
    <Card className={s.invite}>
      <div className={s.inviteBody}>
        <h2 className={s.inviteTitle}>{who} invited you</h2>
        {answer == null ? (
          <>
            <p className={s.inviteText}>Say yes and they get the credit for bringing you here.</p>
            <Checkbox label="Also follow them" checked={follow} onChange={(e) => setFollow(e.target.checked)} />
            <div className={s.inviteActions}>
              <Button variant="secondary" size="sm" busy={busy} busyLabel="Saving" onClick={yes}>
                Yes, they did
              </Button>
              <Button variant="text" size="sm" onClick={no} disabled={busy}>
                No thanks
              </Button>
            </div>
          </>
        ) : null}
        <p className={s.inviteText} role="status">
          {answer === 'yes' ? (who === 'Someone' ? 'Thanks. They get the credit.' : `Thanks. ${who} gets the credit.`) : answer === 'no' ? 'No problem. Nothing was saved.' : answer === 'none' ? 'That invite was already answered.' : ''}
        </p>
      </div>
    </Card>
  )
}

export default function ProfileStep({ titleId, titleRef, showProfile, bsky, bskyProbed, mode, onMode, draft, session, referrer, online }) {
  const nameRef = useRef(null)
  const editing = !bsky || mode !== 'sync'
  const bskyName = bsky?.displayName || session?.displayName || session?.handle || ''
  return (
    <>
      <div className={s.head}>
        <h1 id={titleId} ref={titleRef} tabIndex={-1} className={s.title}>
          {showProfile ? 'How friends see you' : 'You were invited'}
        </h1>
        {showProfile && <p className={s.lede}>Your name and picture show beside what you share. You can change them any time in You.</p>}
      </div>

      {referrer && <Invite referrer={referrer} />}

      {showProfile && bskyProbed && bsky && (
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

      {showProfile && bskyProbed && editing && <Editor draft={draft} online={online} nameRef={nameRef} />}

      {showProfile && (
        <PrivacyNote kind="public">
          {referrer ? 'Your profile is public, like a Bluesky profile, and so is saying yes to an invite.' : 'Your profile is public, like a Bluesky profile.'}
        </PrivacyNote>
      )}
    </>
  )
}
