import { useEffect, useState } from 'react'
import { getProfiles } from '../services/bskyService.js'

/**
 * Bluesky profiles for a list of DIDs, batched through `getProfiles`, in the
 * DIDs' order: `[{ did, handle, displayName, avatar }]`. A DID the AppView
 * doesn't know reads as a blank row (empty handle and name), never a gap.
 * Refetches only when the list of DIDs changes. Salvaged from
 * `UserProfileBody#useProfileRows` (data-map §7.2).
 */
export function useProfiles(dids) {
  const list = (dids || []).filter(Boolean)
  const key = list.join(',')
  const [rows, setRows] = useState([])
  useEffect(() => {
    const wanted = key ? key.split(',') : []
    if (!wanted.length) {
      setRows([])
      return undefined
    }
    let alive = true
    getProfiles(wanted).then((map) => {
      if (!alive) return
      setRows(wanted.map((did) => map.get(did) || { did, handle: '', displayName: '', avatar: '' }))
    })
    return () => {
      alive = false
    }
  }, [key])
  return rows
}
