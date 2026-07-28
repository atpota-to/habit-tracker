import { useState, useEffect } from 'react'
import FadeImg from './FadeImg.jsx'
import { resolveImageUrl, imageCid } from '../utils/images.js'

// The image strip on a list/dataset entry (timeline pages, log detail, feed
// cards). Resolves each blob to a public getBlob URL on the owner's PDS via
// com.atproto.sync.getBlob — unchanged; images that fail to resolve are simply
// dropped. Tapping opens the full-size blob.
//
// Grain: flat square thumbnails on a hairline (`.g-avatar`), no radius, no
// shadow. `size` rides the `--av` custom property the class already owns.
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
    <div className="g-inline" onClick={(e) => e.stopPropagation()}>
      {images.map((img, i) =>
        urls[i] ? (
          <a key={imageCid(img) || i} href={urls[i]} target="_blank" rel="noreferrer">
            {/* FadeImg, not a bare <img>: a blob arriving over the network
                snapped in against the paper. Opacity only — the Grain fade. */}
            <FadeImg
              className="g-avatar"
              style={{ '--av': `${size}px` }}
              src={urls[i]}
              alt={img.alt || ''}
              loading="lazy"
            />
          </a>
        ) : null,
      )}
    </div>
  )
}
