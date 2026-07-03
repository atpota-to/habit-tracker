import { useRef } from 'react'
import { Camera, X } from 'lucide-react'
import { DISPLAY_NAME_MAX, BIO_MAX } from '../../utils/profile.js'

// Shared, presentational profile-edit fields (avatar + optional banner, display
// name, bio) used by both the EditProfileSheet and the onboarding profile step.
// Fully controlled — the parent owns state, uploads, and saving.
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

  return (
    <div className="profile-edit">
      {showBanner && (
        <div className="pe-banner">
          {bannerUrl ? <img className="pe-banner-img" src={bannerUrl} alt="" /> : <div className="pe-banner-img pe-banner-empty" />}
          <button type="button" className="pe-cam pe-cam-banner" onClick={() => pick(bannerInput)} aria-label="Change banner">
            <Camera size={16} />
          </button>
          {bannerUrl && onRemoveBanner && (
            <button type="button" className="pe-remove pe-remove-banner" onClick={onRemoveBanner} aria-label="Remove banner">
              <X size={14} />
            </button>
          )}
          <input ref={bannerInput} type="file" accept="image/*" hidden onChange={(e) => onFile(e, onPickBanner)} />
        </div>
      )}

      <div className="pe-avatar-row" style={showBanner ? { marginTop: -34 } : undefined}>
        <div className="pe-avatar-wrap">
          {avatarUrl ? (
            <img className="pe-avatar" src={avatarUrl} alt="" />
          ) : (
            <div className="pe-avatar center">{(displayName || name || handle || '?')[0]?.toUpperCase()}</div>
          )}
          <button type="button" className="pe-cam" onClick={() => pick(avatarInput)} aria-label="Change avatar">
            <Camera size={15} />
          </button>
          {avatarUrl && onRemoveAvatar && (
            <button type="button" className="pe-remove" onClick={onRemoveAvatar} aria-label="Remove avatar">
              <X size={12} />
            </button>
          )}
          <input ref={avatarInput} type="file" accept="image/*" hidden onChange={(e) => onFile(e, onPickAvatar)} />
        </div>
        <div className="pe-ident">
          <div className="pe-ident-name truncate">{displayName || name || handle || 'Your name'}</div>
          {handle && <div className="small muted truncate">@{handle}</div>}
        </div>
      </div>

      <div className="field">
        <label htmlFor="pe-name">Display name</label>
        <input
          id="pe-name"
          className="input"
          type="text"
          value={displayName}
          maxLength={DISPLAY_NAME_MAX * 2}
          placeholder={name || handle || 'Your name'}
          onChange={(e) => onDisplayName(e.target.value.slice(0, DISPLAY_NAME_MAX))}
        />
      </div>

      <div className="field">
        <label htmlFor="pe-bio">
          Bio <span className="muted small tnum">{description.length}/{BIO_MAX}</span>
        </label>
        <textarea
          id="pe-bio"
          className="textarea"
          rows={3}
          value={description}
          placeholder="A short line about you (optional)."
          onChange={(e) => onDescription(e.target.value.slice(0, BIO_MAX))}
        />
      </div>
    </div>
  )
}
