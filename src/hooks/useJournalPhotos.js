// Photos on a journal entry (plan P6.7; data-map §2.9, §3.14, §7.2).
//
//   useJournalPhotos({ entry, disabled })   the composer's photos: the ones an
//     entry already has (keep or remove each) plus new drafts with alt text
//     (hooks/useImageDrafts), never more than four in all. New photos need a
//     connection (`online`); keeping or removing existing ones is a plain
//     record edit and works offline.
//
//   usePhotoUrl(did, img, space)   the display URL of one stored photo, read
//     from its owner's PDS (utils/images.js#resolveImageUrl, cached per DID;
//     NET); one on an entry in a space comes through the backend
//     (services/privatePhotos.js, D-50).
//     `{ src, failed, fail }`: `src` is null while it resolves, or offline
//     where this device doesn't keep it, and `fail()` is the <img>'s onError.
import { useCallback, useEffect, useMemo, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useImageDrafts } from './useImageDrafts.js'
import { privatePhotoUrl } from '../services/privatePhotos.js'
import { resolveImageUrl } from '../utils/images.js'
import { imagesForEdit, keptPhotos, photoRoom, photosOf } from '../utils/journal.js'

export function useJournalPhotos({ entry = null, disabled = false, noun = 'an entry' } = {}) {
  const [removed, setRemoved] = useState([])
  const rkey = entry?.rkey || null
  // A different entry starts with every one of its photos kept.
  useEffect(() => setRemoved([]), [rkey])
  const kept = useMemo(() => keptPhotos(entry, removed), [entry, removed])
  const drafts = useImageDrafts({ noun, disabled, max: photoRoom(kept) })
  const existing = useMemo(
    () => photosOf(entry).map((img, index) => ({ img, index, removed: removed.includes(index) })),
    [entry, removed],
  )
  const removeExisting = useCallback((index) => setRemoved((r) => (r.includes(index) ? r : [...r, index])), [])
  const keepExisting = useCallback((index) => setRemoved((r) => r.filter((i) => i !== index)), [])
  const total = kept.length + drafts.drafts.length
  return {
    ...drafts,
    existing,
    kept,
    removed,
    removeExisting,
    keepExisting,
    total,
    // No room for another photo, kept and new together.
    full: total >= 4,
    changed: removed.length > 0 || drafts.drafts.length > 0,
    /** The `images` an edit writes (undefined when nothing changed), after uploading the drafts. */
    imagesFor: (uploaded) => imagesForEdit(entry, removed, uploaded),
  }
}

export function usePhotoUrl(did, img, space = null) {
  const { oauthClient } = useAuth()
  const [src, setSrc] = useState(null)
  const [failed, setFailed] = useState(false)
  const cid = img?.image?.ref?.$link || img?.image?.ref?.toString?.() || ''
  useEffect(() => {
    let alive = true
    setSrc(null)
    setFailed(false)
    if (!did || !img) return undefined
    ;(space ? privatePhotoUrl(oauthClient, space, did, img) : resolveImageUrl(did, img))
      .then((url) => alive && setSrc(url || null))
      .catch(() => alive && setFailed(true))
    return () => {
      alive = false
    }
    // The blob's CID names the photo; a new object for the same photo is not a new photo.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [did, cid, space, oauthClient])
  const fail = useCallback(() => setFailed(true), [])
  return { src: failed ? null : src, failed, fail }
}

export default useJournalPhotos
