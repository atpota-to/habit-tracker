import { forwardRef, useEffect, useImperativeHandle, useState } from 'react'
import ProfileFormFields from '../profile/ProfileFormFields.jsx'
import Segmented from '../grain/Segmented.jsx'
import Section from '../grain/Section.jsx'
import { useAuth } from '../../hooks/useAuth.js'
import { getBskyProfileRecord, saveProfile } from '../../state/trackerStore.js'
import { useAvatarUrl } from '../../hooks/useAvatarUrl.js'
import { uploadBlobImage } from '../../utils/images.js'

const MODES = [
  { value: 'sync', label: 'Use Bluesky', short: 'Bluesky' },
  { value: 'import', label: 'Import & edit', short: 'Import' },
  { value: 'fresh', label: 'Start fresh', short: 'Fresh' },
]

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
  const importAvatarUrl = useAvatarUrl(
    session?.did,
    mode === 'import' ? bsky?.avatar : null,
    mode === 'import' ? session?.avatar : null,
  )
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
    <>
      <h1 className="g-h1">Make it yours</h1>
      {/* Don't point at the top-right Skip here — that control exits the WHOLE
          wizard, not this step. The harmless path through this screen is a
          blank Continue. */}
      <p className="g-lede g-mt-2">
        Add a photo and a short bio, or leave them blank — Continue saves nothing until you type, and you can
        edit everything later from the Profile tab.
      </p>

      {checking ? (
        <p className="g-lede g-mt-4">Checking your Bluesky profile…</p>
      ) : (
        // The step used to end at the bio box with 325px of empty paper above the
        // footer. The closing note is the thing a first-run user actually needs
        // to know here — where this profile lives and that nothing is final.
        <>
          {bsky && (
            <Section label="Profile source">
              <Segmented value={mode} onChange={selectMode} options={MODES} ariaLabel="Profile source" block />
            </Section>
          )}

          {mode === 'sync' ? (
            <p className="g-lede g-mt-4">
              We’ll use your Bluesky name, avatar, and bio. You can switch to a profile you fully own anytime
              from your profile page.
            </p>
          ) : (
            <div className="g-mt-4">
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
            </div>
          )}

          <Section label="Where this lives">
            <p className="g-lede">
              {mode === 'sync'
                ? 'Nothing is written yet — the app just reads your Bluesky profile. Make one of your own anytime from the Profile tab, and it takes over field by field.'
                : 'Your name, photo and bio save as a record in your own account, so any app on the network can read them and they stay yours. Nothing here is final — edit it whenever from the Profile tab.'}
            </p>
            <p className="g-lede g-mt-3">You can add a banner image later, on the same screen.</p>
          </Section>
        </>
      )}
    </>
  )
})

export default ProfileStep
