// Edit your profile (/profile/edit; plan P5.5; not drawn, built from the
// primitives): your picture and banner, your name, a few words about you
// with a count (first run's words for the same fields: ProfileStep), and
// Import from Bluesky when there is a Bluesky profile to copy (a line and Try
// again when it couldn't be read). The record is your app profile
// (`app.ethogram.profile`), which wins field by field over Bluesky's
// wherever the app shows you.
//
// A field left empty, or a picture removed, falls back to your Bluesky one
// (utils/profile.js#effectiveProfile), and the page says so where it applies.
// The words save offline (the outbox); a picture or a banner is uploaded first
// and needs a connection, which the page says when there is none. Save and
// Cancel sit in the foot (the bottom bar on a phone, sticky at the window's
// foot on desktop, spec §4.1), and a field Tab lands on is shown whole above
// it (WCAG 2.4.11). While something is unsaved, leaving (Cancel, Back, a
// tab, a reload) asks first.
import { useCallback, useEffect, useId, useRef, useState } from 'react'
import { useBlocker } from 'react-router-dom'
import { Avatar, Button, Field, FieldLabel, PrivacyNote, ResponsiveSheet, ScrollFoot, SubColumn, TextArea } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { usePageFoot } from '../../app/usePageFoot.js'
import { YOU_PATH, useBack, useGoBack } from '../../app/nav.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useProfileDraft } from '../../hooks/useProfileDraft.js'
import LoadNotice from '../shared/LoadNotice.jsx'
import { useOnline } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { BIO_MAX, DISPLAY_NAME_MAX } from '../../utils/profile.js'
import s from './EditProfile.module.css'

const isImage = (f) => !!f && /^image\//.test(f.type || '')

const TEXT_FIELD = 'textarea, input[type="text"]'

/**
 * The form's `onFocus`: a text field that keyboard focus lands on is shown
 * whole, clear of the foot (WCAG 2.4.11). The browser scrolls only the
 * caret into view, so About you's first line can show while the rest of
 * its box, and the ring round it, sit under the foot. Once Tab lands on
 * one, the field (its label, its box and the lines under it) is scrolled
 * into the page's scroll padding when it fits there, else its box. It
 * waits a frame, for the browser's own scroll. A tap or a click never
 * scrolls.
 */
function useRevealField() {
  const pointer = useRef(false)
  useEffect(() => {
    const down = () => (pointer.current = true)
    const key = () => (pointer.current = false)
    window.addEventListener('pointerdown', down, true)
    window.addEventListener('keydown', key, true)
    return () => {
      window.removeEventListener('pointerdown', down, true)
      window.removeEventListener('keydown', key, true)
    }
  }, [])
  return useCallback((e) => {
    const t = e.target
    if (pointer.current || !(t instanceof Element) || !t.matches(TEXT_FIELD)) return
    requestAnimationFrame(() => {
      if (document.activeElement !== t) return
      const box = t.parentElement
      const field = t.labels?.[0]?.parentElement
      if (!box) return
      const cs = getComputedStyle(document.scrollingElement || document.documentElement)
      const room = window.innerHeight - (parseFloat(cs.scrollPaddingTop) || 0) - (parseFloat(cs.scrollPaddingBottom) || 0)
      const whole = field && field.contains(box) && field.getBoundingClientRect().height <= room ? field : box
      // 'nearest' does nothing when it is in view already, and keeps to the scroll padding.
      whole.scrollIntoView({ block: 'nearest', inline: 'nearest' })
    })
  }, [])
}

/**
 * A picture (your picture or the banner): its preview, Choose, and Remove.
 * `saved` says whether the app profile holds one now (a Bluesky picture shown
 * as a fallback isn't ours to remove). `fallback` is what shows once it is
 * removed ("Your Bluesky picture shows instead."), said while a removal waits.
 */
function Picture({ kind, draft, saved, online, preview, fallback }) {
  const inputRef = useRef(null)
  const addRef = useRef(null)
  const labelId = useId()
  const what = kind === 'avatar' ? 'picture' : 'banner'
  const pick = (e) => {
    const file = e.target.files?.[0]
    e.target.value = ''
    if (!file) return
    if (!isImage(file)) {
      pushToast('That file isn’t a picture. Choose a JPEG, PNG or similar.', 'error')
      return
    }
    draft.pick(file)
  }
  const picked = draft.draft instanceof File
  let second = null
  if (draft.draft === 'remove') {
    second = { label: `Keep the ${what}`, onClick: draft.reset }
  } else if (picked) {
    // Without a saved one, Remove only drops the pick and the button goes:
    // focus moves to Add rather than falling to the page.
    second = saved
      ? { label: `Remove ${what}`, onClick: draft.remove }
      : {
          label: `Remove ${what}`,
          onClick: () => {
            draft.reset()
            requestAnimationFrame(() => addRef.current?.focus())
          },
        }
  } else if (saved) {
    second = { label: `Remove ${what}`, onClick: draft.remove }
  }
  return (
    <div className={s.picture} role="group" aria-labelledby={labelId}>
      <FieldLabel id={labelId} as="span">
        {kind === 'avatar' ? 'Picture' : 'Banner'}
      </FieldLabel>
      <div className={kind === 'avatar' ? s.avatarRow : s.bannerCol}>
        {preview}
        <div className={s.pictureActions}>
          <Button ref={addRef} variant="secondary" size="sm" onClick={() => inputRef.current?.click()} disabled={!online}>
            {draft.url ? `Choose another ${what}` : `Choose a ${what}`}
          </Button>
          {second && (
            <Button variant="secondary" size="sm" onClick={second.onClick}>
              {second.label}
            </Button>
          )}
        </div>
      </div>
      {draft.draft === 'remove' && fallback && <p className={s.note}>{fallback}</p>}
      <input ref={inputRef} type="file" accept="image/*" hidden tabIndex={-1} onChange={pick} />
    </div>
  )
}

export default function EditProfile() {
  const titleId = useId()
  const back = useBack(YOU_PATH, 'You')
  const leave = useGoBack(YOU_PATH)
  const phone = useIsMobile()
  const footRef = usePageFoot(phone)
  const { session } = useAuth()
  const online = useOnline()
  const d = useProfileDraft()
  const [importing, setImporting] = useState(false)
  const reveal = useRevealField()

  // Leaving with something unsaved asks first; our own moves after a save skip it.
  const bypass = useRef(false)
  const blocker = useBlocker(useCallback(({ currentLocation, nextLocation }) => d.dirty && !bypass.current && currentLocation.pathname !== nextLocation.pathname, [d.dirty]))
  useEffect(() => {
    if (!d.dirty) return undefined
    const onUnload = (e) => {
      e.preventDefault()
      e.returnValue = ''
    }
    window.addEventListener('beforeunload', onUnload)
    return () => window.removeEventListener('beforeunload', onUnload)
  }, [d.dirty])

  const picked = d.avatar.draft instanceof File || d.banner.draft instanceof File
  const blockedOffline = !online && picked
  const save = async () => {
    if (!d.dirty || blockedOffline) return false
    const ok = await d.save()
    if (ok) {
      bypass.current = true
      if (blocker.state === 'blocked') blocker.proceed()
      else leave()
    }
    return ok
  }

  const importBsky = async () => {
    setImporting(true)
    try {
      await d.importFromBluesky()
    } finally {
      setImporting(false)
    }
  }

  const bskyName = session?.displayName || ''
  const name = d.displayName.trim() || bskyName || d.effective.handle || 'You'
  // Removing your picture here shows your Bluesky one again: preview that.
  const bskyPhoto = d.effective.bskyAvatarUrl || null
  const avatarSrc = d.avatar.draft === 'remove' ? bskyPhoto : d.avatar.url
  const avatarPreview = <Avatar name={name} src={avatarSrc || undefined} size={76} />
  const bannerPreview = (
    <div className={s.banner} aria-hidden="true">
      {d.banner.url ? <img src={d.banner.url} alt="" className={s.bannerImg} /> : <span className={s.bannerEmpty}>No banner</span>}
    </div>
  )

  return (
    <Screen name="profile-edit" labelledBy={titleId} data-tabbar={phone ? 'off' : undefined}>
      <SubColumn>
        <ScreenHeader title="Edit profile" back={back} titleId={titleId} />
        <ScreenBody>
          <form
            className={s.form}
            noValidate
            onFocus={reveal}
            onSubmit={(e) => {
              e.preventDefault()
              save()
            }}
          >
            <Picture
              kind="avatar"
              draft={d.avatar}
              saved={!!d.effective.avatarBlob}
              online={online}
              preview={avatarPreview}
              fallback={bskyPhoto ? 'Your Bluesky picture shows instead.' : ''}
            />
            <Picture kind="banner" draft={d.banner} saved={!!d.effective.bannerBlob} online={online} preview={bannerPreview} />
            {!online && <p className={s.note}>You’re offline. A picture needs a connection to save. The rest saves now and syncs later.</p>}

            <Field
              label="Name"
              value={d.displayName}
              maxLength={DISPLAY_NAME_MAX}
              autoComplete="name"
              placeholder={bskyName || (d.effective.handle ? `@${d.effective.handle}` : undefined)}
              hint={bskyName ? 'Leave it empty to use your Bluesky name.' : 'Leave it empty to show your handle.'}
              onChange={(e) => d.setDisplayName(e.target.value)}
            />
            <TextArea
              label="About you"
              note="optional"
              value={d.description}
              maxLength={BIO_MAX}
              showCount
              rows={4}
              hint={session?.description ? 'Leave it empty to use what your Bluesky profile says.' : undefined}
              onChange={(e) => d.setDescription(e.target.value)}
            />

            {d.hasBsky && (
              <div className={s.import}>
                <div>
                  <Button variant="secondary" size="sm" onClick={importBsky} busy={importing} busyLabel="Importing" disabled={!online || d.busy}>
                    Import from Bluesky
                  </Button>
                </div>
                <p className={s.note}>Copies your Bluesky name, picture, banner and words about you here. You can still change them after.</p>
              </div>
            )}

            <LoadNotice notice={d.bskyFailed && online ? { text: 'Your Bluesky profile didn’t load.', retry: true } : null} onRetry={d.lookForBsky} busy={d.lookingForBsky} />

            <PrivacyNote kind="public">Your profile is public, like a Bluesky profile.</PrivacyNote>

            <ScrollFoot ref={footRef} className={s.foot}>
              {blockedOffline && (
                <p className={s.footNote} role="status">
                  Saving a new picture needs a connection.
                </p>
              )}
              <div className={s.footRow}>
                <Button variant="secondary" onClick={leave} disabled={d.busy}>
                  Cancel
                </Button>
                <Button type="submit" full busy={d.busy && !importing} busyLabel="Saving" disabled={!d.dirty || blockedOffline}>
                  Save
                </Button>
              </div>
            </ScrollFoot>
          </form>
        </ScreenBody>
      </SubColumn>

      <ResponsiveSheet
        open={blocker.state === 'blocked'}
        onClose={() => !d.busy && blocker.state === 'blocked' && blocker.reset()}
        closeLabel="Keep editing"
        title="Save your profile?"
        description={blockedOffline ? 'Your changes aren’t saved yet, and a new picture needs a connection to save.' : 'Your changes aren’t saved yet.'}
        footer={
          <>
            <Button
              variant="secondary"
              data-final=""
              disabled={d.busy}
              onClick={() => {
                bypass.current = true
                if (blocker.state === 'blocked') blocker.proceed()
              }}
            >
              Discard
            </Button>
            <Button full busy={d.busy} busyLabel="Saving" disabled={blockedOffline} onClick={save}>
              Save
            </Button>
          </>
        }
      />
    </Screen>
  )
}
