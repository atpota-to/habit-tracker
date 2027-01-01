// The photos on a list or dataset entry (data-map §2.9, §3.14): each blob is
// read from its owner's PDS (utils/images.js#resolveImageUrl, a network read
// cached per DID). While a photo loads, or offline where this device doesn't
// keep it, its alt text stands in.
import { useEffect, useState } from 'react'
import { resolveImageUrl, imageCid } from '../../utils/images.js'
import s from './Tracker.module.css'

function Photo({ did, img }) {
  const [src, setSrc] = useState(null)
  const [failed, setFailed] = useState(false)
  useEffect(() => {
    let alive = true
    setSrc(null)
    setFailed(false)
    resolveImageUrl(did, img)
      .then((url) => alive && setSrc(url || null))
      .catch(() => alive && setFailed(true))
    return () => {
      alive = false
    }
  }, [did, img])
  const alt = img?.alt || 'A photo'
  return (
    <li className={s.image}>
      {src && !failed ? <img src={src} alt={img?.alt || ''} loading="lazy" onError={() => setFailed(true)} /> : <span>{alt}</span>}
    </li>
  )
}

export default function EntryImages({ did, images = [] }) {
  if (!images.length) return null
  return (
    <ul className={s.images} aria-label={images.length === 1 ? 'Photo' : `${images.length} photos`}>
      {images.map((img, i) => (
        <Photo key={imageCid(img) || i} did={did} img={img} />
      ))}
    </ul>
  )
}
