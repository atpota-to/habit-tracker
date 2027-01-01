import { Icons } from './icons.jsx'
import s from './PrivacyNote.module.css'

const ICONS = { public: Icons.globe, 'off-profile': Icons.eyeOff, space: Icons.lock }

/**
 * PrivacyNote: the one privacy sentence on a screen (spec 2.4, 7), with the
 * icon that says which kind it is: a globe for public (D3, D4b, D14), an
 * eye-slash for off your profile (DD1), a lock for a space.
 *
 *   <PrivacyNote kind="public">Run is public, so this entry and its note will be too.</PrivacyNote>
 *   <PrivacyNote kind="off-profile">Mood is off your profile. The rest is public.</PrivacyNote>
 *   <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted}>Only members can ask for this.</PrivacyNote>
 *   <PrivacyNote kind="space" fold notEncrypted={SPACE_COPY.notEncrypted}>These standings are in a private space.</PrivacyNote>
 *
 * Props
 *   kind          "public" | "off-profile" | "space"
 *   notEncrypted  for a space, the not-encrypted sentence (the screen passes
 *                 the one constant, decision D-8); it always follows the words
 *   fold          a space note on a surface that only SHOWS something from a
 *                 space (Home's challenge card, Friends' groups, the list of
 *                 private groups): the words on one line, a press on which
 *                 opens the not-encrypted sentence under them (a native
 *                 <details>; its summary is a 44px target). Never where a
 *                 space is chosen, made or written to: there the sentence
 *                 follows the words, always in view (spec §7).
 *   size          "sm" 13px (default: under a field, a table) | "md" 14px
 *                 (a sheet's body, D14)
 *   tone          "dim" (default) | "ink" (--ink-2, a stronger line in a sheet)
 *   id            so a control can point at it (aria-describedby)
 *   as            the element ("p")
 */
export default function PrivacyNote({ kind = 'public', notEncrypted, fold = false, size = 'sm', tone = 'dim', id, as: Tag = 'p', className, children }) {
  const Icon = ICONS[kind] || Icons.globe
  if (kind === 'space' && !notEncrypted && import.meta.env?.DEV)
    console.warn('PrivacyNote: a space note needs the not-encrypted sentence (notEncrypted).')
  if (kind === 'space' && fold && notEncrypted) {
    return (
      <details id={id} className={[s.fold, className].filter(Boolean).join(' ')} data-size={size} data-tone={tone}>
        <summary className={s.summary}>
          <Icon size={size === 'md' ? 16 : 14} />
          <span>{children}</span>
          <Icons.chevronDown size={14} className={s.chevron} />
        </summary>
        <p className={s.folded}>{notEncrypted}</p>
      </details>
    )
  }
  return (
    <Tag id={id} className={[s.note, className].filter(Boolean).join(' ')} data-size={size} data-tone={tone}>
      <Icon size={size === 'md' ? 16 : 14} />
      <span>
        {children}
        {kind === 'space' && notEncrypted ? <> {notEncrypted}</> : null}
      </span>
    </Tag>
  )
}
