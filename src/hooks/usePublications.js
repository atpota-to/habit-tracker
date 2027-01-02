import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { fetchPublicationNames, fetchPublications } from '../state/trackerStore.js'
import { useOnline } from '../state/syncStore.js'
import { isRecordAddress, pickedPublications, publicationChoices, publicationSource } from '../utils/publications.js'

/**
 * usePublications(connection) → the publications a connection's records are in
 * (D-79), to pick from: `{ status: 'idle' | 'loading' | 'ready' | 'offline' |
 * 'error', choices, capped, retry }`. Read once picking has begun
 * (pickedPublications says there is a pick, even an empty one), once for a
 * source; a failed read is read again on retry() or on coming back online, and
 * never passes for an account with none.
 */
export function usePublications(connection) {
  const online = useOnline()
  const collection = publicationSource(connection) ? String(connection.collection).trim() : ''
  const picked = pickedPublications(connection)
  const wanted = !!collection && !!picked
  // What was picked when the list was read stays on it, ticked or not.
  const pickedRef = useRef(picked)
  pickedRef.current = picked
  const [read, setRead] = useState({ collection: '', status: 'idle', choices: [], capped: false })
  const [nonce, setNonce] = useState(0)
  const here = read.collection === collection ? read : { collection, status: 'idle', choices: [], capped: false }
  const done = here.status === 'ready'
  useEffect(() => {
    if (!wanted || done) return undefined
    if (!online) {
      setRead({ collection, status: 'offline', choices: [], capped: false })
      return undefined
    }
    let stale = false
    setRead({ collection, status: 'loading', choices: [], capped: false })
    const before = pickedRef.current || []
    fetchPublications({ collection }, { picked: before }).then((res) => {
      if (stale) return
      setRead(res ? { collection, status: 'ready', choices: publicationChoices({ ...res, picked: before }), capped: res.capped } : { collection, status: 'error', choices: [], capped: false })
    })
    return () => {
      stale = true
    }
  }, [collection, wanted, done, online, nonce])
  const retry = useCallback(() => setNonce((n) => n + 1), [])
  const { status, choices, capped } = here
  return useMemo(() => ({ status, choices, capped, retry }), [status, choices, capped, retry])
}

/**
 * usePublicationNames(connection) → the records of the publications a tracker
 * counts, by address, for the row that names them (connectionForm.summaryRows);
 * null until they are read, offline, and for a tracker that counts every one.
 */
export function usePublicationNames(connection) {
  const online = useOnline()
  const key = (pickedPublications(connection) || []).filter(isRecordAddress).join(' ')
  const [read, setRead] = useState({ key: '', named: null })
  useEffect(() => {
    if (!key || !online) return undefined
    let stale = false
    fetchPublicationNames(key.split(' ')).then((named) => {
      if (!stale) setRead({ key, named })
    })
    return () => {
      stale = true
    }
  }, [key, online])
  return key ? (read.key === key ? read.named : null) : NONE
}

// A pick of web addresses alone needs no record to name it.
const NONE = {}
