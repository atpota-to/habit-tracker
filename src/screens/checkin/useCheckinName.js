// The check-in a route's `:id` names, and its display name ("Evening check-in").
import { useCheckinConfig } from '../../state/trackerStore.js'

export function useCheckinName(id) {
  const config = useCheckinConfig()
  const checkin = (config?.value?.checkins || []).find((c) => c?.id === id) || null
  return { checkin, name: checkin ? `${checkin.name || 'Your'} check-in` : 'Check-in' }
}

export default useCheckinName
