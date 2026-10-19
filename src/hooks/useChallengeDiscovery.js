// useChallengeDiscovery({ exclude }): public challenges you could join, for
// D12's "Starting soon" (AV). Reads the challenges the consumer has indexed
// (`trackerapp_challenge_records`, public): the ones still to start first,
// soonest first, then, while there is room, ones running now (the most
// recently started first), with how many have joined each (an exact count
// per challenge, `trackerapp_challenge_participant_records`).
//
//   const { items, configured, loading } = useChallengeDiscovery({ exclude: [uri, …], viewerDid })
//   items: [{ uri, did, handle, value, joined }]   value is the challenge record
//
// Until the consumer is deployed the tables are empty and `items` is [], so
// the section hides: there is never sample data. Challenges you are in or
// made (`exclude`), invite-only ones you are not invited to, games, and
// challenges by accounts you blocked or who blocked you
// (useChallengeBlocks) are left out. Never throws.
import { useEffect, useState } from 'react'
import { supabase } from '../services/supabase.js'
import { CHALLENGE_SUBSTRATES } from '../utils/challenge.js'
import { useChallengeBlocks } from './useChallengeBlocks.js'

const PAGE = 24
const TABLE = 'trackerapp_challenge_records'
const PARTICIPANTS = 'trackerapp_challenge_participant_records'
const COLUMNS = 'uri,did,handle,name,start_date,end_date,visibility,record'

export function useChallengeDiscovery({ exclude = [], viewerDid = null, limit = 6 } = {}) {
  const skip = [...new Set((exclude || []).filter(Boolean))].sort().join(' ')
  const blocked = useChallengeBlocks(viewerDid)
  const blockKey = [...blocked].sort().join(' ')
  const [state, setState] = useState({ items: [], loading: !!supabase })

  useEffect(() => {
    if (!supabase) {
      setState({ items: [], loading: false })
      return undefined
    }
    let alive = true
    ;(async () => {
      try {
        const nowIso = new Date().toISOString()
        const skipSet = new Set(skip ? skip.split(' ') : [])
        const blockSet = new Set(blockKey ? blockKey.split(' ') : [])
        const open = (rows) =>
          (rows || []).filter((r) => {
            const v = r.record || {}
            if (skipSet.has(r.uri) || blockSet.has(r.did) || !CHALLENGE_SUBSTRATES.includes(v.substrate)) return false
            const allow = Array.isArray(v.allowlist) ? v.allowlist : []
            return !allow.length || (viewerDid && allow.includes(viewerDid))
          })
        // Still to start, soonest first.
        const upcoming = await supabase.from(TABLE).select(COLUMNS).eq('visibility', 'public').gt('start_date', nowIso).order('start_date', { ascending: true }).limit(PAGE)
        if (!alive) return
        if (upcoming.error || !Array.isArray(upcoming.data)) {
          setState({ items: [], loading: false })
          return
        }
        let picked = open(upcoming.data).slice(0, limit)
        // Then running ones, the most recently started first.
        if (picked.length < limit) {
          const running = await supabase.from(TABLE).select(COLUMNS).eq('visibility', 'public').lte('start_date', nowIso).gte('end_date', nowIso).order('start_date', { ascending: false }).limit(PAGE)
          if (!alive) return
          if (!running.error && Array.isArray(running.data)) {
            const have = new Set(picked.map((r) => r.uri))
            picked = [...picked, ...open(running.data).filter((r) => !have.has(r.uri))].slice(0, limit)
          }
        }
        // An exact count for each (a row fetch would stop at the API's row limit).
        const counts = await Promise.all(
          picked.map(async (r) => {
            try {
              const res = await supabase.from(PARTICIPANTS).select('challenge_uri', { count: 'exact', head: true }).eq('challenge_uri', r.uri)
              return Number(res?.count) || 0
            } catch {
              return 0
            }
          }),
        )
        if (!alive) return
        const items = picked.map((r, i) => ({ uri: r.uri, did: r.did, handle: r.handle || '', value: r.record || { name: r.name }, joined: counts[i] }))
        setState({ items, loading: false })
      } catch {
        if (alive) setState({ items: [], loading: false })
      }
    })()
    return () => {
      alive = false
    }
  }, [skip, viewerDid, limit, blockKey])

  return { items: state.items, loading: state.loading, configured: !!supabase }
}

export default useChallengeDiscovery
