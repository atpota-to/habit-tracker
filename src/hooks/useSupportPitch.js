// What the Support card, the sidebar's link and the Support sheet draw (D-47):
// your supporter status and the plans' prices (useSupportInfo), the free
// limits this device knows (state/limitsStore.js) and how much of them your
// trackers and boards use, put together by utils/supportPitch.js.
//
//   const pitch = useSupportPitch()
//   pitch.support    useSupportInfo()'s reading and its two actions
//   pitch.places     { supporter, card, row }: who is shown what
//   pitch.via        'anisota' | 'grant' for full access without paying, else null
//   pitch.reading    the limits reading kept on this device, or null
//   pitch.usage      { trackers, boards } against the free limits, or null
//   pitch.prices     { monthly, yearly } or null
//   pitch.card       the card's words: { line, price, grace }
import { useMemo } from 'react'
import { useAuth } from './useAuth.js'
import { useMinute } from './useMinute.js'
import { useSupportInfo, useSupportReading } from './useSupportInfo.js'
import { useLimitsState } from '../state/limitsStore.js'
import { useTrackers } from '../state/trackerStore.js'
import { supportCard, supportPlaces, supportVia, usageOf } from '../utils/supportPitch.js'

/**
 * Where the Support card, link and row show, `via` (supportVia: full access
 * without paying, D-55) and whether you keep the list of it (`admin`). For the shell and the settings
 * rows: it reads nothing from the tracker store (so a log redraws neither) and
 * asks the server nothing of its own (useSupportReading), so the sidebar's
 * link adds no request to a launch.
 */
export function useSupportPlaces() {
  const support = useSupportReading()
  const { reading } = useLimitsState()
  const places = supportPlaces({
    isSupporter: support.isSupporter,
    wasSupporter: reading?.active === true,
    heard: support.stripeConfigured !== null,
    kept: !!reading,
    showStripe: support.showStripe,
    patreonUrl: support.patreonUrl,
  })
  return { ...places, via: supportVia(support.supporter, reading), admin: support.admin }
}

export function useSupportPitch() {
  const support = useSupportInfo()
  const { reading, over } = useLimitsState()
  const { session } = useAuth()
  const { trackers, dashboards, participations } = useTrackers()
  const now = useMinute()
  const did = session?.did || null
  const limits = reading?.limits || null
  const usage = useMemo(() => usageOf({ trackers, dashboards, participations }, { limits, did, over }), [trackers, dashboards, participations, limits, did, over])
  const places = supportPlaces({
    isSupporter: support.isSupporter,
    wasSupporter: reading?.active === true,
    heard: support.stripeConfigured !== null,
    kept: !!reading,
    showStripe: support.showStripe,
    patreonUrl: support.patreonUrl,
  })
  const prices = support.prices
  const card = useMemo(() => supportCard({ reading, usage, prices }, now.getTime()), [reading, usage, prices, now])
  return { support, places, via: supportVia(support.supporter, reading), reading, usage, prices, card }
}
