import { useEffect, useMemo, useRef, useState } from 'react'
import PageFrame from './PageFrame.jsx'
import Btn from './mt/Btn.jsx'
import ProfileFormFields from './profile/ProfileFormFields.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useClosePage } from '../hooks/useClosePage.js'
import { useTrackers, saveProfile, importBskyProfile, getBskyProfileRecord } from '../state/trackerStore.js'
import { effectiveProfile } from '../utils/profile.js'
import { useAvatarUrl } from '../hooks/useAvatarUrl.js'
import { uploadBlobImage } from '../utils/images.js'
import { pushToast } from '../state/toastStore.js'
import { SHOW_PROFILE_BANNER } from '../constants/features.js'

// Edit your custom app profile (to.atpota.tracker.profile) — the page at
// /profile/edit, opened from the You tab's "Edit profile" word. Avatar/banner
// picks upload as blobs on save (that needs a connection); the record write
// itself rides the offline-first outbox. A returning user with a Bluesky
// profile but no custom record yet gets the one-tap import.
//
// A flow that holds a draft (docs/multitrack.md §C.3): Cancel in the bar,
// Save profile in the dock's action row, no tab row while you are in it.
export default function EditProfileSheet() {
  const close = useClosePage('/profile')
  const { session, oauthClient } = useAuth()
  const { profile, status } = useTrackers()
  const did = session?.did
  const eff = useMemo(() => effectiveProfile(profile?.value, session), [profile, session])

  const savedName = profile?.value?.displayName || session?.displayName || ''
  const savedBio = profile?.value?.description || ''
  const [displayName, setDisplayName] = useState(savedName)
  const [description, setDescription] = useState(savedBio)
  // Draft picks: File = freshly picked (upload on save); 'remove' = clear; null = unchanged.
  const [avatarDraft, setAvatarDraft] = useState(null)
  const [bannerDraft, setBannerDraft] = useState(null)
  const [avatarPreview, setAvatarPreview] = useState(null)
  const [bannerPreview, setBannerPreview] = useState(null)
  const [busy, setBusy] = useState(false)
  const [hasBsky, setHasBsky] = useState(false)

  // The page mounts fresh each time it opens, so the fields start from the
  // record. Opened cold, the record may still be loading: when it lands, a
  // field you have not typed in yet takes its words, one you have keeps yours.
  const touched = useRef({ name: false, bio: false })
  useEffect(() => {
    if (!touched.current.name) setDisplayName(savedName)
    if (!touched.current.bio) setDescription(savedBio)
  }, [savedName, savedBio])
  const editName = (v) => {
    touched.current.name = true
    setDisplayName(v)
  }
  const editBio = (v) => {
    touched.current.bio = true
    setDescription(v)
  }

  // Offer the import only when there's a Bluesky profile to import and we
  // haven't already made a custom one. The probe needs the store's agent, so
  // it waits for the load (before that it would only ever answer "none").
  useEffect(() => {
    if (status !== 'ready') return undefined
    if (eff.hasCustom) {
      setHasBsky(false)
      return undefined
    }
    let alive = true
    getBskyProfileRecord().then((r) => alive && setHasBsky(!!r))
    return () => {
      alive = false
    }
  }, [status, eff.hasCustom])

  // Object URLs for freshly-picked files; revoke on change/unmount.
  useEffect(() => {
    if (!(avatarDraft instanceof File)) return
    const url = URL.createObjectURL(avatarDraft)
    setAvatarPreview(url)
    return () => URL.revokeObjectURL(url)
  }, [avatarDraft])
  useEffect(() => {
    if (!(bannerDraft instanceof File)) return
    const url = URL.createObjectURL(bannerDraft)
    setBannerPreview(url)
    return () => URL.revokeObjectURL(url)
  }, [bannerDraft])

  const savedAvatarUrl = useAvatarUrl(did, eff.avatarBlob, eff.bskyAvatarUrl)
  const savedBannerUrl = useAvatarUrl(did, eff.bannerBlob, null)
  const avatarUrl = avatarDraft instanceof File ? avatarPreview : avatarDraft === 'remove' ? null : savedAvatarUrl
  const bannerUrl = bannerDraft instanceof File ? bannerPreview : bannerDraft === 'remove' ? null : savedBannerUrl

  const dirty = displayName !== savedName || description !== savedBio || avatarDraft !== null || bannerDraft !== null

  const doImport = async () => {
    setBusy(true)
    try {
      const res = await importBskyProfile()
      if (res.ok) {
        pushToast('Imported your Bluesky profile', 'success')
        close()
      } else {
        pushToast('No Bluesky profile to import', 'info')
      }
    } catch {
      pushToast('Couldn’t import. Try again.', 'error')
    } finally {
      setBusy(false)
    }
  }

  const save = async () => {
    setBusy(true)
    try {
      const fields = {}
      fields.displayName = displayName.trim() || null
      fields.description = description.trim() || null
      if (avatarDraft instanceof File) fields.avatar = await uploadBlobImage(oauthClient, avatarDraft)
      else if (avatarDraft === 'remove') fields.avatar = null
      if (bannerDraft instanceof File) fields.banner = await uploadBlobImage(oauthClient, bannerDraft)
      else if (bannerDraft === 'remove') fields.banner = null
      await saveProfile(fields)
      pushToast('Profile saved', 'success', 2000)
      close()
    } catch (e) {
      pushToast(e?.message || 'Couldn’t save your profile. Try again.', 'error')
    } finally {
      setBusy(false)
    }
  }

  return (
    <PageFrame
      title="Edit profile"
      onClose={close}
      left={
        <button type="button" className="mt-s mt-dim" onClick={close}>
          Cancel
        </button>
      }
      foot={
        <>
          {hasBsky ? (
            <Btn variant="text" onClick={doImport} disabled={busy}>
              Import from Bluesky
            </Btn>
          ) : (
            <span />
          )}
          <Btn onClick={save} disabled={!dirty || busy}>
            {busy ? 'Saving…' : 'Save profile'}
          </Btn>
        </>
      }
      tabs={false}
    >
      <ProfileFormFields
        name={session?.displayName}
        handle={eff.handle}
        avatarUrl={avatarUrl}
        bannerUrl={bannerUrl}
        showBanner={SHOW_PROFILE_BANNER}
        displayName={displayName}
        onDisplayName={editName}
        description={description}
        onDescription={editBio}
        onPickAvatar={(f) => setAvatarDraft(f)}
        onRemoveAvatar={() => setAvatarDraft('remove')}
        onPickBanner={(f) => setBannerDraft(f)}
        onRemoveBanner={() => setBannerDraft('remove')}
      />
    </PageFrame>
  )
}
