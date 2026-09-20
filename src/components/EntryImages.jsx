import { useState, useEffect } from 'react'
import { resolveImageUrl, imageCid } from '../utils/images.js'

/**
 * The images attached to a list page or a dataset row — MULTITRACK §H
 * ("Log detail"), §G (list: "the note text and image thumbnails").
 *
 * A flush row of SQUARE thumbnails: no radius, no shadow, no gap wider than a
 * hairline. Each blob resolves to a public `com.atproto.sync.getBlob` URL on
 * the owner's PDS (unchanged); one that cannot be resolved is simply dropped.
 * Tapping a thumbnail opens the full-size blob, exactly as before, and the
 * click never reaches the row underneath — a thumbnail inside a Log line must
 * not also open that line.
 *
 * `size` is geometry, so it rides an inline custom property.
 *
 * @param {string} did      the owner's DID (blobs resolve against their PDS)
 * @param {Array}  images   the entry's `images[]` ({ image: blobRef, alt })
 * @param {number} [size=72]
 */
export default function EntryImages({ did, images, size = 72 }) {
  const [urls, setUrls] = useState([])
  const key = (images || []).map(imageCid).join(',')

  useEffect(() => {
    let alive = true
    if (!did || !images?.length) {
      setUrls([])
      return undefined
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
    <div
      className="mt-sb-imgs"
      style={{ '--mt-thumb': `${size}px` }}
      onClick={(e) => e.stopPropagation()}
      role="presentation"
    >
      {images.map((img, i) =>
        urls[i] ? (
          <a
            key={imageCid(img) || i}
            className="mt-sb-img"
            href={urls[i]}
            target="_blank"
            rel="noreferrer"
            aria-label={img.alt ? `Open the image: ${img.alt}` : 'Open the image full size'}
          >
            <img src={urls[i]} alt={img.alt || ''} loading="lazy" decoding="async" />
          </a>
        ) : null,
      )}
    </div>
  )
}
