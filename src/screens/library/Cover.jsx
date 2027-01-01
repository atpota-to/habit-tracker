// A book's cover or a film's poster (D-31): the blob kept in the record (on
// the owner's PDS, through useAvatarUrl), else an address the catalogue or
// the record gave, else the tracker's glyph on its tint. In a list
// (`thumbnail`) one kept on a Bluesky host is asked for at the small size its
// picture host gives, and whole where that doesn't draw. Decorative: the row
// or the sheet names the work.
import { Icons } from '../../ui'
import { usePicture } from '../../ui/usePicture.js'
import { useAvatarUrl } from '../../hooks/useAvatarUrl.js'
import { smallPicture } from '../../utils/bskyPictures.js'
import c from './Library.module.css'

/** The DID an at:// URI names ('' for none). */
export const didOfUri = (uri) => (String(uri || '').startsWith('at://') ? String(uri).slice(5).split('/')[0] : '')

/**
 * @param {{ did?: string, blob?: object, url?: string, kind?: 'book'|'film', size?: 'sm'|'md'|'lg', thumbnail?: boolean }} props
 */
export default function Cover({ did = '', blob = null, url = null, kind = 'book', size = 'sm', thumbnail = false, className }) {
  const whole = useAvatarUrl(did, blob, url || null)
  const { src, onError } = usePicture(thumbnail ? smallPicture(whole) : null, whole)
  const Icon = kind === 'film' ? Icons.film : Icons.book
  return (
    <span className={[c.cover, className].filter(Boolean).join(' ')} data-size={size} aria-hidden="true">
      {src ? <img src={src} alt="" loading="lazy" decoding="async" onError={onError} /> : <Icon size={size === 'sm' ? 18 : 24} />}
    </span>
  )
}
