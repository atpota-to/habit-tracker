import { useState, useEffect } from 'react'
import { resolveImageUrl, imageCid } from '../utils/images.js'

// The image strip on a logbook entry (timeline pages, log detail, feed cards).
// Resolves each blob to a public getBlob URL on the owner's PDS; images that
// fail to resolve are simply dropped. Tapping opens the full-size blob.
export default function EntryImages({ did, images, size = 96 }) {
  const [urls, setUrls] = useState([])
  const key = (images || []).map(imageCid).join(',')
  useEffect(() => {
    let alive = true
    if (!did || !images?.length) {
      setUrls([])
      return
    }
    Promise.all(images.map((img) => resolveImageUrl(did, img))).then((list) => {
      if (alive) setUrls(list)
    })
    return () => {
      alive = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [did, key])

  if (!images?.length) return null
  return (
    <div className="lb-images" onClick={(e) => e.stopPropagation()}>
      {images.map((img, i) =>
        urls[i] ? (
          <a key={imageCid(img) || i} href={urls[i]} target="_blank" rel="noreferrer" className="lb-thumb-link">
            <img className="lb-thumb" src={urls[i]} alt={img.alt || ''} loading="lazy" style={{ height: size }} />
          </a>
        ) : null,
      )}
    </div>
  )
}
