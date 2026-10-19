// useChallengeDiscovery({ exclude }): public challenges you could join, for
// D12's "Starting soon" (AV). Reads the challenges the consumer has indexed
// (`trackerapp_challenge_records`, public, not over yet), soonest first, with
// how many have joined each (`trackerapp_challenge_participant_records`).
//
//   const { items, configured, loading } = useChallengeDiscovery({ exclude: [uri, …] })
//   items: [{ uri, did, handle, value, joined }]   value is the challenge record
//
// Until the consumer is deployed the tables are empty and `items` is [], so
// the section hides: there is never sample data. Challenges you are in or
// made (`exclude`), invite-only ones you are not invited to, and games are
// left out. Never throws.
import { useEffect, useState } from 'react'
import { supabase } from '../services/supabase.js'
import { CHALLENGE_SUBSTRATES } from '../utils/challenge.js'

const LIMIT = 24

export function useChallengeDiscovery({ exclude = [], viewerDid = null, limit = 6 } = {}) {
  const skip = [...new Set((exclude || []).filter(Boolean))].sort().join(' ')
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
        const { data, error } = await supabase
          .from('trackerapp_challenge_records')
          .select('uri,did,handle,name,start_date,end_date,visibility,record')
          .eq('visibility', 'public')
          .gte('end_date', nowIso)
          .order('start_date', { ascending: true })
          .limit(LIMIT)
        if (!alive) return
        if (error || !Array.isArray(data)) {
          setState({ items: [], loading: false })
          return
        }
        const skipSet = new Set(skip ? skip.split(' ') : [])
        const open = data.filter((r) => {
          const v = r.record || {}
          if (skipSet.has(r.uri) || !CHALLENGE_SUBSTRATES.includes(v.substrate)) return false
          const allow = Array.isArray(v.allowlist) ? v.allowlist : []
          return !allow.length || (viewerDid && allow.includes(viewerDid))
        })
        const uris = open.map((r) => r.uri)
        const joined = new Map()
        if (uris.length) {
          const res = await supabase.from('trackerapp_challenge_participant_records').select('challenge_uri').in('challenge_uri', uris).limit(5000)
          for (const p of res?.data || []) joined.set(p.challenge_uri, (joined.get(p.challenge_uri) || 0) + 1)
        }
        if (!alive) return
        const items = open.slice(0, limit).map((r) => ({ uri: r.uri, did: r.did, handle: r.handle || '', value: r.record || { name: r.name }, joined: joined.get(r.uri) || 0 }))
        setState({ items, loading: false })
      } catch {
        if (alive) setState({ items: [], loading: false })
      }
    })()
    return () => {
      alive = false
    }
  }, [skip, viewerDid, limit])

  return { items: state.items, loading: state.loading, configured: !!supabase }
}

export default useChallengeDiscovery
