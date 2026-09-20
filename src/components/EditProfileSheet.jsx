import { useEffect, useMemo, useState } from 'react'
import Sheet from './mt/Sheet.jsx'
import Btn from './mt/Btn.jsx'
import ProfileFormFields from './profile/ProfileFormFields.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, saveProfile, importBskyProfile, getBskyProfileRecord } from '../state/trackerStore.js'
import { effectiveProfile } from '../utils/profile.js'
import { useAvatarUrl } from '../hooks/useAvatarUrl.js'
import { uploadBlobImage } from '../utils/images.js'
import { pushToast } from '../state/toastStore.js'
import { SHOW_PROFILE_BANNER } from '../constants/features.js'

// Edit your custom app profile (to.atpota.tracker.profile). Avatar/banner
// picks upload as blobs on save (that needs a connection); the record write
// itself rides the offline-first outbox. A returning user with a Bluesky
// profile but no custom record yet gets the one-tap import.
export default function EditProfileSheet({ open, onClose }) {
  const { session, oauthClient } = useAuth()
  const { profile } = useTrackers()
  const did = session?.did
  const eff = useMemo(() => effectiveProfile(profile?.value, session), [profile, session])

  const [displayName, setDisplayName] = useState('')
  const [description, setDescription] = useState('')
  // Draft picks: File = freshly picked (upload on save); 'remove' = clear; null = unchanged.
  const [avatarDraft, setAvatarDraft] = useState(null)
  const [bannerDraft, setBannerDraft] = useState(null)
  const [avatarPreview, setAvatarPreview] = useState(null)
  const [bannerPreview, setBannerPreview] = useState(null)
  const [busy, setBusy] = useState(false)
  const [hasBsky, setHasBsky] = useState(false)

  // Reinitialize from the current record every time the sheet opens.
  useEffect(() => {
    if (!open) return
    setDisplayName(profile?.value?.displayName || session?.displayName || '')
    setDescription(profile?.value?.description || '')
    setAvatarDraft(null)
    setBannerDraft(null)
    setAvatarPreview(null)
    setBannerPreview(null)
    setBusy(false)
    // Offer the import only when there's a Bluesky profile to import and we
    // haven't already made a custom one.
    if (!eff.hasCustom) getBskyProfileRecord().then((r) => setHasBsky(!!r))
    else setHasBsky(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open])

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

  const dirty =
    displayName !== (profile?.value?.displayName || session?.displayName || '') ||
    description !== (profile?.value?.description || '') ||
    avatarDraft !== null ||
    bannerDraft !== null

  const doImport = async () => {
    setBusy(true)
    try {
      const res = await importBskyProfile()
      if (res.ok) {
        pushToast('Imported your Bluesky profile', 'success')
        onClose?.()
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
      onClose?.()
    } catch (e) {
      pushToast(e?.message || 'Couldn’t save your profile. Try again.', 'error')
    } finally {
      setBusy(false)
    }
  }

  return (
    <Sheet
      open={open}
      onClose={onClose}
      title="Edit profile"
      scrim={false}
      left={
        <button type="button" className="mt-s mt-dim" onClick={onClose}>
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
    >
      <ProfileFormFields
        name={session?.displayName}
        handle={eff.handle}
        avatarUrl={avatarUrl}
        bannerUrl={bannerUrl}
        showBanner={SHOW_PROFILE_BANNER}
        displayName={displayName}
        onDisplayName={setDisplayName}
        description={description}
        onDescription={setDescription}
        onPickAvatar={(f) => setAvatarDraft(f)}
        onRemoveAvatar={() => setAvatarDraft('remove')}
        onPickBanner={(f) => setBannerDraft(f)}
        onRemoveBanner={() => setBannerDraft('remove')}
      />
    </Sheet>
  )
}
