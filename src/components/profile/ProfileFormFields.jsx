import { useRef } from 'react'
import { Camera, X } from 'lucide-react'
import Avatar from '../grain/Avatar.jsx'
import Btn from '../grain/Btn.jsx'
import { TextField } from '../grain/Field.jsx'
import { DISPLAY_NAME_MAX, BIO_MAX } from '../../utils/profile.js'

// Shared, presentational profile-edit fields (avatar + optional banner, display
// name, bio) used by both the EditProfileSheet and the onboarding profile step.
// Fully controlled — the parent owns state, uploads, and saving.
//
// GRAIN: no floating camera bubbles over a rounded portrait. The avatar is a
// square hairline box and the actions that change it are ordinary bordered
// buttons sitting beside it, so the affordance is readable rather than implied.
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
    <div className="g-stack">
      {showBanner && (
        <div className="g-stack">
          {bannerUrl && <img className="g-banner-img" src={bannerUrl} alt="" />}
          <div className="g-inline">
            <Btn size="sm" icon={<Camera size={14} />} onClick={() => pick(bannerInput)}>
              {bannerUrl ? 'Change banner' : 'Add banner'}
            </Btn>
            {bannerUrl && onRemoveBanner && (
              <Btn size="sm" variant="quiet" icon={<X size={14} />} onClick={onRemoveBanner} ariaLabel="Remove banner">
                Remove
              </Btn>
            )}
          </div>
          <input ref={bannerInput} type="file" accept="image/*" hidden onChange={(e) => onFile(e, onPickBanner)} />
        </div>
      )}

      <div className="g-spread">
        <span className="g-ident g-grow">
          <Avatar src={avatarUrl} name={shownName} size={44} />
          {/* Name over handle, not beside it: both spans are inline and both
              nowrap, so side by side they render as one run-on token —
              "dame.art@dame.art" at 390px, "dame.art@da…" at 320px, which reads
              as a mangled email address. The row is 44px; two lines fit. */}
          <span className="g-grow g-trunc" style={{ display: 'flex', flexDirection: 'column', minWidth: 0 }}>
            <span className="g-ident-name g-trunc">{shownName}</span>
            {handle && <span className="g-handle g-trunc">@{handle}</span>}
          </span>
        </span>
        <span className="g-inline">
          <Btn size="sm" icon={<Camera size={14} />} onClick={() => pick(avatarInput)}>
            {avatarUrl ? 'Change' : 'Add photo'}
          </Btn>
          {avatarUrl && onRemoveAvatar && (
            <Btn
              size="sm"
              variant="quiet"
              iconOnly
              icon={<X size={14} />}
              onClick={onRemoveAvatar}
              ariaLabel="Remove avatar"
            />
          )}
        </span>
        <input ref={avatarInput} type="file" accept="image/*" hidden onChange={(e) => onFile(e, onPickAvatar)} />
      </div>

      <TextField
        id="pe-name"
        label="Display name"
        value={displayName}
        maxLength={DISPLAY_NAME_MAX * 2}
        placeholder={name || handle || 'Your name'}
        onChange={(v) => onDisplayName(v.slice(0, DISPLAY_NAME_MAX))}
      />

      <TextField
        id="pe-bio"
        label="Bio"
        multiline
        rows={3}
        value={description}
        placeholder="A short line about you (optional)."
        hint={`${description.length}/${BIO_MAX}`}
        onChange={(v) => onDescription(v.slice(0, BIO_MAX))}
      />
    </div>
  )
}
