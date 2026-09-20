import { forwardRef, useEffect, useImperativeHandle, useState } from 'react'
import ProfileFormFields from '../profile/ProfileFormFields.jsx'
import { Section } from '../mt/Row.jsx'
import { useAuth } from '../../hooks/useAuth.js'
import { getBskyProfileRecord, saveProfile } from '../../state/trackerStore.js'
import { useAvatarUrl } from '../../hooks/useAvatarUrl.js'
import { uploadBlobImage } from '../../utils/images.js'

const MODES = [
  { id: 'sync', label: 'Use Bluesky', sub: 'Keep the name, photo and bio you already have' },
  { id: 'import', label: 'Import and edit', sub: 'Copy them across, then change what you like' },
  { id: 'fresh', label: 'Start fresh', sub: 'Write a profile of your own from scratch' },
]

// Onboarding profile step. Detects an existing Bluesky profile and offers
// three paths: keep using Bluesky (sync — writes nothing, the app falls back
// to it), import it into our own profile record so it can be edited, or start
// fresh. Users without a Bluesky profile get the fresh editor directly. The
// parent drives navigation and calls the imperative `commit()` before
// advancing, so the write (avatar upload + saveProfile) happens on Next.
//
// MULTITRACK: the three paths are option rows (New-1-Kind.dc.html), chosen
// with a 2px ink outline — not a segmented control.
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
      // Persist the chosen profile. 'sync' writes nothing (the app falls back
      // to Bluesky). Never throws — onboarding must not trap the user.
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
      <h1 className="mt-h">Make it yours</h1>
      <p className="mt-copy mt-dim mt-mt-2">
        Add a photo and a short line about you, or leave them blank — nothing is saved until you type, and you
        can edit all of it later from the You tab.
      </p>

      {checking ? (
        <p className="mt-copy mt-dim mt-mt-3">Checking your Bluesky profile…</p>
      ) : (
        <>
          {bsky ? (
            <Section label="Profile source">
              <div role="radiogroup" aria-label="Profile source">
                {/* A run of options opens on a 1px ink line, as the wizard's
                    groups do (New-1-Kind.dc.html). */}
                <div className="mt-rule" aria-hidden="true" />
                {MODES.map((m) => {
                  const on = mode === m.id
                  return (
                    <button
                      key={m.id}
                      type="button"
                      role="radio"
                      aria-checked={on}
                      className={`mt-opt${on ? ' mt-opt--on' : ''}`}
                      onClick={() => selectMode(m.id)}
                    >
                      <span className="mt-col">
                        <span className="mt-ob-opt-name">{m.label}</span>
                        <span className="mt-meta mt-dim">{m.sub}</span>
                      </span>
                      <span className="mt-row-t mt-right">{on ? 'Chosen' : ''}</span>
                    </button>
                  )
                })}
              </div>
            </Section>
          ) : null}

          {mode === 'sync' ? (
            <p className="mt-copy mt-dim mt-mt-3">
              We will use your Bluesky name, photo and bio. You can switch to a profile you fully own at any
              time from the You tab.
            </p>
          ) : (
            <div className="mt-mt-3">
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
            <p className="mt-copy mt-dim">
              {mode === 'sync'
                ? 'Nothing is written yet — the app just reads your Bluesky profile. Make one of your own at any time from the You tab, and it takes over field by field.'
                : 'Your name, photo and bio save as a record in your own account, so any app on the network can read them and they stay yours. You can add a banner later, on the same screen.'}
            </p>
          </Section>
        </>
      )}
    </>
  )
})

export default ProfileStep
