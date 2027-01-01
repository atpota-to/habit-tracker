// The photos on a list or dataset entry (data-map §2.9, §3.14): each blob is
// read from its owner's PDS, through the backend for one in a space
// (hooks/useJournalPhotos.js#usePhotoUrl, NET). While a photo loads, or
// offline where this device doesn't keep it, its alt text stands in.
import { imageCid } from '../../utils/images.js'
import { usePhotoUrl } from '../../hooks/useJournalPhotos.js'
import s from './Tracker.module.css'

function Photo({ did, space, img }) {
  const { src, fail } = usePhotoUrl(did, img, space)
  const alt = img?.alt || 'A photo'
  return (
    <li className={s.image}>
      {src ? <img src={src} alt={img?.alt || ''} loading="lazy" onError={fail} /> : <span>{alt}</span>}
    </li>
  )
}

export default function EntryImages({ did, space = null, images = [] }) {
  if (!images.length) return null
  return (
    <ul className={s.images} aria-label={images.length === 1 ? 'Photo' : `${images.length} photos`}>
      {images.map((img, i) => (
        <Photo key={imageCid(img) || i} did={did} space={space} img={img} />
      ))}
    </ul>
  )
}
