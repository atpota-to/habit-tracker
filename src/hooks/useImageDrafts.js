import { useCallback, useEffect, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { pushToast } from '../state/toastStore.js'
import { uploadEntryImages, MAX_ENTRY_IMAGES } from '../utils/images.js'

function readOnline() {
  return typeof navigator === 'undefined' ? true : navigator.onLine !== false
}

/**
 * useImageDrafts({ noun, disabled }) → the images a composer is about to
 * attach to an entry, before they are uploaded.
 *
 *   drafts       [{ id, file, previewUrl, alt }]
 *   add(files)   take a FileList, an array, or an <input type=file> change
 *                event; only image/* files, capped at 4 with a toast
 *   remove(id), setAlt(id, alt), clear()
 *   canAttach    signed in, the agent can upload blobs, and not `disabled`
 *                (pass true while editing an entry: images only go on new ones)
 *   online       the browser's online state, kept current
 *   full         no room for another draft (four, or `max`)
 *   upload()     → the entry's `images` (undefined with no drafts); throws
 *                when offline, since an image needs a connection (the
 *                text of an entry still rides the offline outbox)
 *
 * Preview object URLs are created per draft and revoked on remove, clear and
 * unmount. Salvaged from the legacy `LogComposerSheet.jsx` and
 * `FormComposerSheet.jsx`.
 *
 * @param {{ noun?: string, disabled?: boolean, max?: number }} [opts]  `noun`
 *   names what the images belong to in the cap toast ("an entry", "a row");
 *   `max` is how many new photos fit (an edit that keeps two of an entry's
 *   photos passes 2; default 4)
 */
export function useImageDrafts({ noun = 'an entry', disabled = false, max = MAX_ENTRY_IMAGES } = {}) {
  const cap = Math.max(0, Math.min(MAX_ENTRY_IMAGES, Number.isFinite(Number(max)) ? Number(max) : MAX_ENTRY_IMAGES))
  const { oauthClient, isAuthenticated } = useAuth()
  const [drafts, setDrafts] = useState([])
  const [online, setOnline] = useState(readOnline)

  useEffect(() => {
    if (typeof window === 'undefined') return undefined
    const update = () => setOnline(readOnline())
    window.addEventListener('online', update)
    window.addEventListener('offline', update)
    return () => {
      window.removeEventListener('online', update)
      window.removeEventListener('offline', update)
    }
  }, [])

  // The list lives in a ref beside the state, written together, so every
  // edit reads the latest list without a state updater. The side effects (a
  // toast, an object URL, a revoke) run once per call, never inside an
  // updater, which React may call twice (StrictMode) and leak a URL.
  const draftsRef = useRef(drafts)
  const commit = useCallback((list) => {
    draftsRef.current = list
    setDrafts(list)
  }, [])
  useEffect(() => () => draftsRef.current.forEach((d) => URL.revokeObjectURL(d.previewUrl)), [])

  const add = useCallback(
    (input) => {
      const list = input?.target?.files ?? input
      const files = [...(list || [])].filter((f) => f?.type?.startsWith('image/'))
      if (input?.target && 'value' in input.target) input.target.value = ''
      if (!files.length) return
      const ds = draftsRef.current
      const room = Math.max(0, cap - ds.length)
      if (files.length > room) pushToast(`Up to ${MAX_ENTRY_IMAGES} images ${noun}.`, 'info')
      if (!room) return
      const next = files.slice(0, room).map((file) => ({
        id: `${file.name}-${file.size}-${Math.random().toString(36).slice(2, 8)}`,
        file,
        previewUrl: URL.createObjectURL(file),
        alt: '',
      }))
      commit([...ds, ...next])
    },
    [noun, commit, cap],
  )

  const remove = useCallback(
    (id) => {
      const ds = draftsRef.current
      const d = ds.find((x) => x.id === id)
      if (!d) return
      URL.revokeObjectURL(d.previewUrl)
      commit(ds.filter((x) => x.id !== id))
    },
    [commit],
  )

  const setAlt = useCallback(
    (id, alt) => {
      commit(draftsRef.current.map((x) => (x.id === id ? { ...x, alt } : x)))
    },
    [commit],
  )

  const clear = useCallback(() => {
    const ds = draftsRef.current
    if (!ds.length) return
    ds.forEach((d) => URL.revokeObjectURL(d.previewUrl))
    commit([])
  }, [commit])

  const upload = useCallback(async () => {
    const list = draftsRef.current
    if (!list.length) return undefined
    if (!readOnline()) throw new Error('Images need a connection. Remove them or reconnect.')
    return uploadEntryImages(oauthClient, list)
  }, [oauthClient])

  const canAttach = !!isAuthenticated && !!oauthClient?.agent?.uploadBlob && !disabled

  return {
    drafts,
    add,
    remove,
    setAlt,
    clear,
    upload,
    canAttach,
    online,
    full: drafts.length >= cap,
    max: cap,
  }
}

export default useImageDrafts
