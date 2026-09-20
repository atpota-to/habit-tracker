import { useRef } from 'react'
import Avatar from '../mt/Avatar.jsx'
import Btn from '../mt/Btn.jsx'
import Field, { TextInput, TextArea } from '../mt/Field.jsx'
import { DISPLAY_NAME_MAX, BIO_MAX } from '../../utils/profile.js'

// The shared, presentational profile-edit fields (avatar + optional banner,
// display name, bio), used by EditProfileSheet and the onboarding profile
// step. Fully controlled — the parent owns state, uploads and saving.
//
// MULTITRACK: a square preview with the two words that change it beside it
// ("Change · Remove"), then two fields. No camera bubble over a round
// portrait, no icon doing a word's job (§J).
export default function ProfileFormFields({
  name,
  handle,
  avatarUrl,
  bannerUrl,
  displayName,
  onDisplayName,
  description,
  onDescription,
  onPickAvatar,
  onRemoveAvatar,
  onPickBanner,
  onRemoveBanner,
  showBanner = true,
}) {
  const avatarInput = useRef(null)
  const bannerInput = useRef(null)
  const pick = (ref) => ref.current?.click()
  const onFile = (e, cb) => {
    const file = e.target.files?.[0]
    e.target.value = '' // allow re-picking the same file
    if (file) cb(file)
  }

  const shownName = displayName || name || handle || 'Your name'

  return (
    <div>
      {showBanner ? (
        <div className="mt-you-pick">
          {bannerUrl ? (
            <img className="mt-you-banner" src={bannerUrl} alt="" />
          ) : (
            <span className="mt-you-banner mt-caps--s mt-center">No banner</span>
          )}
          <span className="mt-flex mt-gap-2">
            <Btn variant="text" onClick={() => pick(bannerInput)}>
              {bannerUrl ? 'Change banner' : 'Add a banner'}
            </Btn>
            {bannerUrl && onRemoveBanner ? (
              <>
                <span className="mt-dim" aria-hidden="true">
                  ·
                </span>
                <Btn variant="text" onClick={onRemoveBanner} ariaLabel="Remove the banner">
                  Remove
                </Btn>
              </>
            ) : null}
          </span>
          <input ref={bannerInput} type="file" accept="image/*" hidden onChange={(e) => onFile(e, onPickBanner)} />
        </div>
      ) : null}

      <div className="mt-you-pick">
        <Avatar src={avatarUrl} name={shownName} size={56} />
        <span className="mt-grow">
          <span className="mt-flex mt-gap-2">
            <Btn variant="text" onClick={() => pick(avatarInput)}>
              {avatarUrl ? 'Change photo' : 'Add a photo'}
            </Btn>
            {avatarUrl && onRemoveAvatar ? (
              <>
                <span className="mt-dim" aria-hidden="true">
                  ·
                </span>
                <Btn variant="text" onClick={onRemoveAvatar} ariaLabel="Remove the photo">
                  Remove
                </Btn>
              </>
            ) : null}
          </span>
          {handle ? <span className="mt-meta mt-dim mt-ellipsis">@{handle}</span> : null}
        </span>
        <input ref={avatarInput} type="file" accept="image/*" hidden onChange={(e) => onFile(e, onPickAvatar)} />
      </div>

      <Field k="Name" note={`${displayName.length}/${DISPLAY_NAME_MAX}`}>
        <TextInput
          id="pe-name"
          value={displayName}
          maxLength={DISPLAY_NAME_MAX}
          placeholder={name || handle || 'Your name'}
          onChange={(v) => onDisplayName(v.slice(0, DISPLAY_NAME_MAX))}
        />
      </Field>

      <Field k="Bio" note={`${description.length}/${BIO_MAX}`} top>
        <TextArea
          id="pe-bio"
          rows={3}
          value={description}
          maxLength={BIO_MAX}
          placeholder="A short line about you (optional)."
          onChange={(v) => onDescription(v.slice(0, BIO_MAX))}
        />
      </Field>
    </div>
  )
}
