import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useAvatarUrl } from './useAvatarUrl.js'
import { useTrackers, saveProfile, importBskyProfile, getBskyProfileRecord } from '../state/trackerStore.js'
import { useOnline } from '../state/syncStore.js'
import { pushToast } from '../state/toastStore.js'
import { AVATAR, uploadBlobImage } from '../utils/images.js'
import { effectiveProfile } from '../utils/profile.js'

/**
 * One picked image (an avatar or a banner) before it is saved. The draft is
 * a `File` (freshly picked: uploaded on save), `'remove'` (clear it on save)
 * or null (unchanged). An object URL previews a picked file and is revoked
 * when the pick changes or the component unmounts.
 *
 * `savedUrl` is what shows while the draft is unchanged. Returns `{ draft,
 * url, pick(file), remove(), reset(), changed }`; `url` is null after
 * `remove()`.
 */
export function useImageDraft(savedUrl = null) {
  const [draft, setDraft] = useState(null)
  const [preview, setPreview] = useState(null)
  useEffect(() => {
    if (!(draft instanceof File)) return undefined
    const url = URL.createObjectURL(draft)
    setPreview(url)
    return () => URL.revokeObjectURL(url)
  }, [draft])
  const url = draft instanceof File ? preview : draft === 'remove' ? null : savedUrl
  return {
    draft,
    url,
    pick: useCallback((file) => setDraft(file || null), []),
    remove: useCallback(() => setDraft('remove'), []),
    reset: useCallback(() => setDraft(null), []),
    changed: draft !== null,
  }
}

/**
 * A profile field's blob from an image draft: the uploaded blob ref for a
 * picked file (needs a connection; throws when the upload fails), null for
 * 'remove' (saveProfile clears a null field), undefined when unchanged.
 * `size` is utils/images.js's AVATAR for an avatar.
 */
export async function blobForDraft(oauthClient, draft, size) {
  if (draft instanceof File) return uploadBlobImage(oauthClient, draft, size)
  if (draft === 'remove') return null
  return undefined
}

/**
 * Editing your own app profile (`app.ethogram.profile`). Salvaged from
 * `EditProfileSheet` (data-map §7.2).
 *
 * - The name and bio start from the record (else your Bluesky name). Opened
 *   cold, the record may still be loading: when it lands, a field you have
 *   not typed in yet takes its words, one you have keeps yours.
 * - Avatar and banner are `useImageDraft`s over the saved images.
 * - `save()` uploads picked images first, then merge-writes the record
 *   through the offline-first outbox. It sends only what changed: null for a
 *   cleared name, bio or image (saveProfile deletes null fields, and the app
 *   then falls back to Bluesky's), the new words otherwise; an untouched name
 *   is left out, so saving only a bio never copies the Bluesky name into the
 *   record. It toasts and resolves true on success, and resolves false when
 *   the upload or the write fails or the store refuses the write (the profile
 *   isn't known yet: saveProfile says so in a toast), so the form stays open.
 * - `hasBsky` is true when there is a Bluesky profile to import and no custom
 *   record yet (probed once the store is ready); `importFromBluesky()` copies
 *   it across and resolves true when it did. `bskyFailed` says the probe
 *   couldn't be answered, so nobody knows; `lookForBsky()` asks again
 *   (`lookingForBsky` while it does), and so does the connection coming back.
 *
 * Returns `{ effective, displayName, setDisplayName, description,
 * setDescription, avatar, banner, dirty, busy, hasBsky, bskyFailed,
 * lookingForBsky, lookForBsky, save, importFromBluesky }`.
 */
export function useProfileDraft() {
  const { session, oauthClient } = useAuth()
  const { profile, status } = useTrackers()
  const online = useOnline()
  const did = session?.did || null
  const effective = useMemo(() => effectiveProfile(profile?.value, session), [profile, session])

  const savedName = profile?.value?.displayName || session?.displayName || ''
  const savedBio = profile?.value?.description || ''
  const [displayName, setName] = useState(savedName)
  const [description, setBio] = useState(savedBio)
  const touched = useRef({ name: false, bio: false })
  useEffect(() => {
    if (!touched.current.name) setName(savedName)
    if (!touched.current.bio) setBio(savedBio)
  }, [savedName, savedBio])
  const setDisplayName = useCallback((v) => {
    touched.current.name = true
    setName(v)
  }, [])
  const setDescription = useCallback((v) => {
    touched.current.bio = true
    setBio(v)
  }, [])

  const savedAvatarUrl = useAvatarUrl(did, effective.avatarBlob, effective.bskyAvatarUrl)
  const savedBannerUrl = useAvatarUrl(did, effective.bannerBlob, null)
  const avatar = useImageDraft(savedAvatarUrl)
  const banner = useImageDraft(savedBannerUrl)

  const [busy, setBusy] = useState(false)
  const [bsky, setBsky] = useState('none') // 'none' | 'found' | 'failed'
  const [lookingForBsky, setLooking] = useState(false)
  const [looks, setLooks] = useState(0)
  const lookForBsky = useCallback(() => setLooks((n) => n + 1), [])
  // The probe needs the store's agent, so it waits for the load (before that
  // it would only ever answer "none").
  useEffect(() => {
    if (status !== 'ready') return undefined
    if (effective.hasCustom) {
      setBsky('none')
      return undefined
    }
    let alive = true
    setLooking(true)
    getBskyProfileRecord()
      .then((r) => (r ? 'found' : 'none'), () => 'failed')
      .then((said) => {
        if (!alive) return
        setBsky(said)
        setLooking(false)
      })
    return () => {
      alive = false
    }
  }, [status, effective.hasCustom, looks])
  const wasOnline = useRef(online)
  useEffect(() => {
    if (online && !wasOnline.current && bsky === 'failed') lookForBsky()
    wasOnline.current = online
  }, [online, bsky, lookForBsky])

  const dirty = displayName !== savedName || description !== savedBio || avatar.changed || banner.changed

  const save = useCallback(async () => {
    setBusy(true)
    try {
      const fields = {}
      if (displayName !== savedName) fields.displayName = displayName.trim() || null
      if (description !== savedBio) fields.description = description.trim() || null
      const a = await blobForDraft(oauthClient, avatar.draft, AVATAR)
      if (a !== undefined) fields.avatar = a
      const b = await blobForDraft(oauthClient, banner.draft)
      if (b !== undefined) fields.banner = b
      const res = await saveProfile(fields)
      if (res?.ok === false) return false
      pushToast('Profile saved', 'success', 2000)
      return true
    } catch (e) {
      pushToast(e?.message || 'Couldn’t save your profile. Try again.', 'error')
      return false
    } finally {
      setBusy(false)
    }
  }, [displayName, description, savedName, savedBio, avatar.draft, banner.draft, oauthClient])

  const importFromBluesky = useCallback(async () => {
    setBusy(true)
    try {
      const res = await importBskyProfile()
      if (res.ok) {
        pushToast('Imported your Bluesky profile', 'success')
        return true
      }
      // A refused write has already said why (the profile hasn't loaded yet).
      if (!res.refused) pushToast('No Bluesky profile to import', 'info')
      return false
    } catch {
      pushToast('Couldn’t import. Try again.', 'error')
      return false
    } finally {
      setBusy(false)
    }
  }, [])

  return {
    effective,
    displayName,
    setDisplayName,
    description,
    setDescription,
    avatar,
    banner,
    dirty,
    busy,
    hasBsky: bsky === 'found',
    bskyFailed: bsky === 'failed',
    lookingForBsky,
    lookForBsky,
    save,
    importFromBluesky,
  }
}

/**
 * The first-run profile step's write. Salvaged from `onboarding/ProfileStep`
 * (`commit()`): `mode` 'sync' writes nothing (the app reads Bluesky);
 * 'import' and 'fresh' write the typed name and bio (blank ones are left out,
 * never cleared), a picked avatar (else, on 'import', the Bluesky avatar
 * blob) and, on 'import', the Bluesky banner. `bsky` is the Bluesky profile
 * record (first run's own probe). Never throws: first run must not trap
 * anyone, so a failed upload keeps the text and a failed write is dropped.
 */
export async function commitOnboardingProfile({ mode, displayName = '', description = '', avatarDraft = null, bsky = null, oauthClient = null } = {}) {
  if (mode === 'sync') return
  const fields = {}
  const dn = String(displayName || '').trim()
  const ds = String(description || '').trim()
  if (dn) fields.displayName = dn
  if (ds) fields.description = ds
  try {
    if (avatarDraft instanceof File) fields.avatar = await uploadBlobImage(oauthClient, avatarDraft, AVATAR)
    else if (mode === 'import' && bsky?.avatar) fields.avatar = bsky.avatar
  } catch {
    // The upload needs a connection; keep the text fields regardless.
  }
  if (mode === 'import' && bsky?.banner) fields.banner = bsky.banner
  if (Object.keys(fields).length) {
    try {
      await saveProfile(fields)
    } catch {
      /* dropped: first run moves on */
    }
  }
}
