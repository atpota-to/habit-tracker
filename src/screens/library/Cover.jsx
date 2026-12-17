// A book's cover or a film's poster (D-31): the blob kept in the record (on
// the owner's PDS, through useAvatarUrl), else an address the catalogue or
// the record gave, else the tracker's glyph on its tint. Decorative: the row
// or the sheet names the work.
import { useState } from 'react'
import { Icons } from '../../ui'
import { useAvatarUrl } from '../../hooks/useAvatarUrl.js'
import c from './Library.module.css'

/** The DID an at:// URI names ('' for none). */
export const didOfUri = (uri) => (String(uri || '').startsWith('at://') ? String(uri).slice(5).split('/')[0] : '')

/**
 * @param {{ did?: string, blob?: object, url?: string, kind?: 'book'|'film', size?: 'sm'|'md'|'lg' }} props
 */
export default function Cover({ did = '', blob = null, url = null, kind = 'book', size = 'sm', className }) {
  const src = useAvatarUrl(did, blob, url || null)
  const [failed, setFailed] = useState(null)
  const Icon = kind === 'film' ? Icons.film : Icons.book
  const show = src && failed !== src
  return (
    <span className={[c.cover, className].filter(Boolean).join(' ')} data-size={size} aria-hidden="true">
      {show ? <img src={src} alt="" loading="lazy" decoding="async" onError={() => setFailed(src)} /> : <Icon size={size === 'sm' ? 18 : 24} />}
    </span>
  )
}
