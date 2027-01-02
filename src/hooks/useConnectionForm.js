import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { fetchOtherLinks, fetchRepoCollections, fetchSampleFields, previewConnection } from '../state/trackerStore.js'
import { useOnline } from '../state/syncStore.js'
import { looksLikeNsid } from '../utils/connection.js'
import { previewFacts, readyConnection } from '../utils/connectionForm.js'

const PREVIEW_DELAY = 450

/**
 * useConnectionForm({ connection, scale, connectedAt }) → the network side of
 * the "From another app" form (plan P6.9; data-map §2.13). Every read is NET
 * and goes through the store; nothing here writes.
 *
 *   online
 *   repo        { status: 'loading' | 'ready' | 'offline' | 'error', collections }:
 *               the collections in your repo (describeRepo), read once it
 *               has worked: offline it waits, and a failed read ('error',
 *               fetchRepoCollections' null) is read again on retryRepo() or
 *               when the device comes back online. "Type a collection name"
 *               is offered in every state.
 *   retryRepo() read the repo's collections again
 *   links       { status: 'idle' | 'loading' | 'ready' | 'error', list }: what
 *               else names you (D-68), asked of the public index only on
 *   findLinks() (a stranger's server is told who you are, so opening the form
 *               never asks)
 *   sample      { collection, status: 'idle' | 'loading' | 'ready' | 'error',
 *               fields, count }: a page of the chosen collection's records and
 *               the dot-paths they carry, read on suggest() ("Suggest fields")
 *   suggest()
 *   preview     { status: 'idle' | 'offline' | 'loading' | 'ready' | 'error',
 *               facts }: the connection read in full and derived
 *               (previewConnection), PREVIEW_DELAY ms after the draft stops
 *               changing, once it could be saved; stale answers are dropped.
 *               `facts` is connectionForm.previewFacts.
 *   retry()     read the preview again
 *
 * @param {{ connection: object|null, scale?: number, connectedAt?: string|null, enabled?: boolean }} opts
 */
export function useConnectionForm({ connection, scale = 0, connectedAt = null, enabled = true } = {}) {
  const online = useOnline()
  const [repo, setRepo] = useState({ status: 'loading', collections: [] })
  const [sample, setSample] = useState({ collection: null, status: 'idle', fields: [], count: 0 })
  const [preview, setPreview] = useState({ status: 'idle', facts: null, key: '' })
  const [nonce, setNonce] = useState(0)
  const alive = useRef(true)
  useEffect(() => {
    alive.current = true
    return () => {
      alive.current = false
    }
  }, [])

  // The repo's collections: once it has worked; a failure or being offline
  // leaves it to be read again (on coming back online, or retryRepo()).
  const repoDone = useRef(false)
  const [repoTry, setRepoTry] = useState(0)
  useEffect(() => {
    if (!enabled) return
    if (!online) {
      if (!repoDone.current) setRepo((r) => ({ ...r, status: 'offline' }))
      return
    }
    if (repoDone.current) return
    let stale = false
    setRepo((r) => ({ ...r, status: 'loading' }))
    fetchRepoCollections().then((collections) => {
      if (stale || !alive.current) return
      if (collections == null) {
        setRepo((r) => ({ ...r, status: 'error' }))
        return
      }
      repoDone.current = true
      setRepo({ status: 'ready', collections })
    })
    return () => {
      stale = true
    }
  }, [online, enabled, repoTry])
  const retryRepo = useCallback(() => setRepoTry((n) => n + 1), [])

  const [links, setLinks] = useState({ status: 'idle', list: [] })
  const findLinks = useCallback(async () => {
    setLinks({ status: 'loading', list: [] })
    const list = await fetchOtherLinks()
    if (alive.current) setLinks(list ? { status: 'ready', list } : { status: 'error', list: [] })
  }, [])

  // A sample belongs to one collection: another one starts over.
  const collection = String(connection?.collection || '').trim()
  useEffect(() => {
    setSample((cur) => (cur.collection === collection ? cur : { collection, status: 'idle', fields: [], count: 0 }))
  }, [collection])

  const suggest = useCallback(async () => {
    if (!collection || !looksLikeNsid(collection)) return
    setSample({ collection, status: 'loading', fields: [], count: 0 })
    const res = await fetchSampleFields(collection)
    if (!alive.current) return
    setSample((cur) => {
      if (cur.collection !== collection) return cur
      // `count` is absent only when the read failed.
      if (res?.count == null) return { collection, status: 'error', fields: [], count: 0 }
      return { collection, status: 'ready', fields: res.fields || [], count: res.count }
    })
  }, [collection])

  // The preview: a whole read of the collection, so it waits for a pause.
  const ready = readyConnection(connection)
  const key = ready ? JSON.stringify([ready, scale, connectedAt || '']) : ''
  useEffect(() => {
    if (!enabled || !key) {
      setPreview({ status: 'idle', facts: null, key: '' })
      return
    }
    if (!online) {
      setPreview({ status: 'offline', facts: null, key })
      return
    }
    let stale = false
    setPreview((p) => ({ status: 'loading', facts: p.key === key ? p.facts : null, key }))
    const [conn, sc, at] = JSON.parse(key)
    const timer = setTimeout(() => {
      previewConnection(conn, sc)
        .then((res) => {
          if (stale || !alive.current) return
          setPreview({ status: res ? 'ready' : 'error', facts: res ? previewFacts(res, { scale: sc, connectedAt: at || null, now: new Date() }) : null, key })
        })
        .catch(() => {
          if (!stale && alive.current) setPreview({ status: 'error', facts: null, key })
        })
    }, PREVIEW_DELAY)
    return () => {
      stale = true
      clearTimeout(timer)
    }
  }, [key, online, enabled, nonce])

  const retry = useCallback(() => setNonce((n) => n + 1), [])

  return useMemo(
    () => ({ online, repo, retryRepo, links, findLinks, sample: sample.collection === collection ? sample : { collection, status: 'idle', fields: [], count: 0 }, suggest, preview, retry }),
    [online, repo, retryRepo, links, findLinks, sample, collection, suggest, preview, retry],
  )
}

export default useConnectionForm
