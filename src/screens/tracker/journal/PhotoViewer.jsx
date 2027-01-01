// A journal entry's photos up close (plan P6.7): one photo at a time with its
// description under it, Previous and Next (also ← and →), in the app's sheet
// (a centred dialog from 1000px). Focus moves in on open and back to the
// photo that opened it on close; Esc closes (ui/Sheet). A step says which
// photo is now shown in a polite live line, since focus stays on Previous or
// Next while the photo changes.
import { useEffect, useRef, useState } from 'react'
import { Button, Icons, ResponsiveSheet } from '../../../ui'
import { usePhotoUrl } from '../../../hooks/useJournalPhotos.js'
import { photoLabel, stepPhoto } from '../../../utils/journal.js'
import s from './Journal.module.css'

function Picture({ did, space, img }) {
  const { src, fail, failed } = usePhotoUrl(did, img, space)
  const alt = String(img?.alt || '').trim()
  return (
    <div className={s.viewerFrame}>
      {src ? (
        <img className={s.viewerImg} src={src} alt={alt || 'A photo with no description'} onError={fail} />
      ) : (
        <span className={s.viewerWait} role="img" aria-label={alt || 'A photo'}>
          <Icons.noteDoc size={28} />
          <span>{failed ? 'This photo can’t be shown right now.' : 'Loading the photo…'}</span>
        </span>
      )}
    </div>
  )
}

/**
 * @param {{ open: boolean, onClose: Function, did: string, space?: string, photos: Array,
 *   index: number, onIndex: (i: number) => void, when?: string }} props
 *   `when` says which entry ("Thursday 15 October, 8:43 PM").
 */
export default function PhotoViewer({ open, onClose, did, space = null, photos = [], index = 0, onIndex, when }) {
  const count = photos.length
  const img = photos[Math.min(index, Math.max(0, count - 1))]
  const alt = String(img?.alt || '').trim()
  const first = index <= 0
  const last = index >= count - 1
  // Words for the live line, set only by a step (opening is announced by the sheet itself).
  const [said, setSaid] = useState('')
  useEffect(() => {
    if (!open) setSaid('')
  }, [open])
  const step = (dir) => {
    const to = stepPhoto(index, count, dir)
    if (to === index) return
    onIndex?.(to)
    const next = photos[to]
    const words = String(next?.alt || '').trim() || 'no description'
    setSaid(`${photoLabel(to, count)}: ${words}`)
  }

  // ← and → move between the photos while the viewer is open (not while
  // typing, and not with a modifier, so the browser's own keys still work).
  const stepRef = useRef(step)
  stepRef.current = step
  useEffect(() => {
    if (!open || count < 2) return undefined
    const onKey = (e) => {
      if (e.altKey || e.ctrlKey || e.metaKey || e.defaultPrevented) return
      const t = e.target
      if (t && (t.tagName === 'INPUT' || t.tagName === 'TEXTAREA' || t.isContentEditable)) return
      if (e.key === 'ArrowLeft') {
        e.preventDefault()
        stepRef.current(-1)
      } else if (e.key === 'ArrowRight') {
        e.preventDefault()
        stepRef.current(1)
      }
    }
    document.addEventListener('keydown', onKey)
    return () => document.removeEventListener('keydown', onKey)
  }, [open, count])

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={photoLabel(index, count)}
      description={when || undefined}
      footer={
        count > 1 ? (
          <>
            <Button
              variant="secondary"
              icon={<Icons.chevronLeft size={18} />}
              aria-disabled={first || undefined}
              onClick={() => !first && step(-1)}
            >
              Previous
            </Button>
            <Button
              variant="secondary"
              full
              iconEnd={<Icons.chevronRight size={18} />}
              aria-disabled={last || undefined}
              onClick={() => !last && step(1)}
            >
              Next
            </Button>
          </>
        ) : (
          <Button variant="secondary" full onClick={onClose}>
            Close
          </Button>
        )
      }
    >
      {img ? (
        <figure className={s.viewer}>
          <Picture did={did} space={space} img={img} />
          {/* The description is the photo's alt text, so a reader hears it once, from the photo. */}
          <figcaption className={alt ? s.viewerCaption : s.viewerNoCaption} aria-hidden="true">
            {alt || 'No description'}
          </figcaption>
        </figure>
      ) : null}
      <p className="sr" aria-live="polite">
        {said}
      </p>
    </ResponsiveSheet>
  )
}
