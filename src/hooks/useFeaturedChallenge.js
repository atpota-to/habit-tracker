// useFeaturedChallenge(entries, now): the challenge DD5's Friends rail
// features (data-map §6.11).
//
//   const featured = useFeaturedChallenge(entries, now)   // an entry, or null
//
// The next upcoming challenge of yours you haven't joined
// (utils/friendsGroups.js#featuredChallenge); else the soonest public one
// still to start that you could join, from the AppView
// (hooks/useChallengeDiscovery: not yours, not one you're in, not invite only
// without you, nobody you blocked or who blocked you), carrying how many are
// in and the first person you follow among them, so the card reads "214
// people in, including Jonas". `entries` are useFriendsGroups' (every
// challenge you can see). Until the AppView answers, and while it is dark,
// there is no public one: null, never sample data. Never throws.
import { useEffect, useMemo, useState } from 'react'
import { supabase } from '../services/supabase.js'
import { getProfiles } from '../services/bskyService.js'
import { useTrackers } from '../state/trackerStore.js'
import { useAuth } from './useAuth.js'
import { useChallengeDiscovery } from './useChallengeDiscovery.js'
import { featuredChallenge, featuredFromDiscovery, firstName } from '../utils/friendsGroups.js'

const PARTICIPANTS = 'trackerapp_challenge_participant_records'
// A follow list goes in the query string; past this it is read in part.
const MAX_FOLLOWS = 100

export function useFeaturedChallenge(entries = [], now = new Date()) {
  const own = featuredChallenge(entries)
  const { follows } = useTrackers()
  const { session } = useAuth()
  const viewerDid = session?.did || null
  const discovery = useChallengeDiscovery({ exclude: (entries || []).map((e) => e.uri), viewerDid, limit: 3 })
  const dayKey = `${now.getFullYear()}-${now.getMonth()}-${now.getDate()}`
  const found = useMemo(
    () => (own ? null : featuredFromDiscovery(discovery.items, now)),
    // Whether it has started only moves by the day.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [own, discovery.items, dayKey],
  )
  const followKey = [...new Set((follows || []).map((f) => f?.value?.subject).filter((d) => typeof d === 'string' && d.startsWith('did:')))].sort().join(' ')
  const [including, setIncluding] = useState({ uri: null, name: '' })

  const uri = found?.uri || null
  useEffect(() => {
    if (!uri || !supabase || !followKey) return undefined
    let alive = true
    ;(async () => {
      try {
        const dids = followKey.split(' ').slice(0, MAX_FOLLOWS)
        const { data, error } = await supabase.from(PARTICIPANTS).select('did,created_at').eq('challenge_uri', uri).in('did', dids).order('created_at', { ascending: true }).limit(1)
        if (!alive || error || !Array.isArray(data) || !data.length) return
        const profiles = await getProfiles([data[0].did])
        if (!alive) return
        const name = firstName(profiles.get(data[0].did) || {})
        if (name) setIncluding({ uri, name })
      } catch {
        // The card reads without "including …".
      }
    })()
    return () => {
      alive = false
    }
  }, [uri, followKey])

  if (own) return own
  if (!found) return null
  return including.uri === found.uri ? { ...found, including: including.name } : found
}

export default useFeaturedChallenge
