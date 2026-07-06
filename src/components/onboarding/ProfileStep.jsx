import { forwardRef, useEffect, useImperativeHandle, useState } from 'react'
import ProfileFormFields from '../profile/ProfileFormFields.jsx'
import { useAuth } from '../../hooks/useAuth.js'
import { getBskyProfileRecord, saveProfile } from '../../state/trackerStore.js'
import { useAvatarUrl } from '../../hooks/useAvatarUrl.js'
import { uploadBlobImage } from '../../utils/images.js'

// Onboarding profile step. Detects an existing Bluesky profile and offers three
// paths: keep using Bluesky (sync — writes nothing, the app falls back to it),
// import it into our custom profile so it can be edited, or start fresh. Users
// without a Bluesky profile get the fresh editor directly. The parent drives
// navigation and calls the imperative `commit()` before advancing, so the actual
// write (avatar upload + saveProfile) happens on Continue.
const ProfileStep = forwardRef(function ProfileStep(_props, ref) {
  const { session, oauthClient } = useAuth()
  const [checking, setChecking] = useState(true)
  const [bsky, setBsky] = useState(null)
  const [mode, setMode] = useState('fresh') // 'sync' | 'import' | 'fresh'
  const [displayName, setDisplayName] = useState('')
  const [description, setDescription] = useState('')
  const [avatarFile, setAvatarFile] = useState(null)
  const [preview, setPreview] = useState(null)

  // Detect a Bluesky profile once. Default to keeping it when present.
  useEffect(() => {
    let alive = true
    getBskyProfileRecord().then((r) => {
      if (!alive) return
      setBsky(r)
      setMode(r ? 'sync' : 'fresh')
      if (!r) setDisplayName(session?.displayName || '')
      setChecking(false)
    })
    return () => {
      alive = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  useEffect(() => {
    if (!(avatarFile instanceof File)) return
    const url = URL.createObjectURL(avatarFile)
    setPreview(url)
    return () => URL.revokeObjectURL(url)
  }, [avatarFile])

  const selectMode = (m) => {
    setMode(m)
    setAvatarFile(null)
    if (m === 'import' && bsky) {
      setDisplayName(bsky.displayName || session?.displayName || '')
      setDescription(bsky.description || '')
    } else if (m === 'fresh') {
      setDisplayName(session?.displayName || '')
      setDescription('')
    }
  }

  // In import mode (no fresh pick), preview the Bluesky avatar via getBlob.
  const importAvatarUrl = useAvatarUrl(session?.did, mode === 'import' ? bsky?.avatar : null, mode === 'import' ? session?.avatar : null)
  const avatarUrl = avatarFile instanceof File ? preview : mode === 'import' ? importAvatarUrl : null

  useImperativeHandle(
    ref,
    () => ({
      // Persist the chosen profile. 'sync' writes nothing (app falls back to
      // Bluesky). Never throws — onboarding must not trap the user.
      async commit() {
        if (mode === 'sync') return
        const fields = {}
        const dn = displayName.trim()
        const ds = description.trim()
        if (dn) fields.displayName = dn
        if (ds) fields.description = ds
        try {
          if (avatarFile instanceof File) fields.avatar = await uploadBlobImage(oauthClient, avatarFile)
          else if (mode === 'import' && bsky?.avatar) fields.avatar = bsky.avatar
        } catch {
          // Avatar upload needs a connection; keep the text fields regardless.
        }
        if (mode === 'import' && bsky?.banner) fields.banner = bsky.banner
        if (Object.keys(fields).length) {
          try {
            await saveProfile(fields)
          } catch {}
        }
      },
    }),
    [mode, displayName, description, avatarFile, bsky, oauthClient, session],
  )

  return (
    <div className="ob-body">
      <h1 className="ob-title">Make it yours</h1>
      <p className="ob-sub">Add a photo and a short bio, or skip and do it later from your profile.</p>

      {checking ? (
        <p className="muted small">Checking your Bluesky profile…</p>
      ) : (
        <>
          {bsky && (
            <div className="ob-profile-modes" role="tablist" aria-label="Profile source">
              <button type="button" role="tab" aria-selected={mode === 'sync'} className={mode === 'sync' ? 'on' : ''} onClick={() => selectMode('sync')}>
                Use Bluesky
              </button>
              <button type="button" role="tab" aria-selected={mode === 'import'} className={mode === 'import' ? 'on' : ''} onClick={() => selectMode('import')}>
                Import &amp; edit
              </button>
              <button type="button" role="tab" aria-selected={mode === 'fresh'} className={mode === 'fresh' ? 'on' : ''} onClick={() => selectMode('fresh')}>
                Start fresh
              </button>
            </div>
          )}

          {mode === 'sync' ? (
            <p className="muted small">
              We’ll use your Bluesky name, avatar, and bio. You can switch to a profile you fully own anytime from your profile page.
            </p>
          ) : (
            <ProfileFormFields
              showBanner={false}
              name={session?.displayName}
              handle={session?.handle}
              avatarUrl={avatarUrl}
              displayName={displayName}
              onDisplayName={setDisplayName}
              description={description}
              onDescription={setDescription}
              onPickAvatar={setAvatarFile}
            />
          )}
        </>
      )}
    </div>
  )
})

export default ProfileStep
