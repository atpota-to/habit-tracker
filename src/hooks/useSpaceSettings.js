// useSpaceSettings(): Settings → Private spaces (plan P6.10; data-map §6.12,
// docs/SPACES.md "Turning it on").
//
//   const m = useSpaceSettings()
//   m.gate       utils/spacesView.js#spaceGate: 'checking' | 'ready' | 'off' (+ words,
//                and `canRecheck`: whether Check again could change it)
//   m.personal   { uri, exists, trackers, words }  your own space ("Just you")
//   m.groups     useGroupRows' rows (both kinds: name, members, mine, kind,
//                handle, added…), yours first, then the ones you're in, then a
//                group host's that haven't added this app
//   m.hosted     the group host lookup: { status: 'off' | 'idle' | 'loading' |
//                'ready' | 'error', truncated }; `m.lookup` whether this device
//                looks your groups up there; `m.setLookup(on)` turns it on
//                (and looks now) or off; `m.lookUpWords` what it tells which
//                host (utils/spacesView.js#hostedLookUpWords)
//   m.wildcard   this sign-in's grant is the development form, which lets the
//                app manage every private space you own (one line says so)
//   m.recheck()  re-probe both gates (refreshSpaces({ force: true })), then
//                say what changed in `m.said` ({ text, quiet }: recheckWords;
//                quiet words are for a screen reader, the page shows the rest)
//   m.checking   a re-check is running
//   m.makePersonal()  make your personal space now (ensurePersonalSpace, NET)
//   m.making     it is being made
//   m.online
//
// The writers are NET and spaceStore toasts its own failures.
import { useCallback, useMemo, useRef, useState } from 'react'
import { ensurePersonalSpace, getSpaceState, refreshHosted, refreshSpaces, setHostedLookup, useSpaces } from '../state/spaceStore.js'
import { spaceOf, useTrackers } from '../state/trackerStore.js'
import { useSync } from '../state/syncStore.js'
import { hostedLookUpWords, personalWords, recheckWords, spaceGate, trackersInSpace } from '../utils/spacesView.js'
import { useGroupRows } from './useGroups.js'
import { useMinute } from './useMinute.js'

export function useSpaceSettings() {
  const sp = useSpaces()
  const { trackers } = useTrackers()
  const { online } = useSync()
  const now = useMinute()
  const rows = useGroupRows(now)
  const [checking, setChecking] = useState(false)
  const [making, setMaking] = useState(false)
  const [said, setSaid] = useState({ text: '', quiet: false })
  const busy = useRef(false)
  const onlineRef = useRef(online)
  onlineRef.current = online

  const gate = spaceGate(sp, { online })
  const personal = useMemo(() => {
    const list = trackersInSpace(trackers, sp.personal, spaceOf).sort((a, b) => String(a.value?.name || '').localeCompare(String(b.value?.name || '')))
    return { uri: sp.personal || null, exists: !!sp.personal, trackers: list, words: personalWords({ exists: !!sp.personal, count: list.length }) }
  }, [trackers, sp.personal])
  // Yours, then the ones you're in, then a group host's not added yet.
  const rank = (g) => (g.mine ? 0 : g.kind === 'hosted' && !g.added && !g.joined ? 2 : 1)
  const groups = useMemo(() => [...rows.groups].sort((a, b) => rank(a) - rank(b)), [rows.groups])
  const setLookup = useCallback((on) => setHostedLookup(!!on), [])
  const retryHosted = useCallback(() => refreshHosted({ force: true }), [])
  // The host the lookup asks: the one this app's server names, else one a group came from.
  const host = sp.capabilities?.groupHosts?.[0] || (sp.groups || []).find((g) => g.kind === 'hosted' && g.host)?.host || undefined

  const recheck = useCallback(async () => {
    if (busy.current) return
    busy.current = true
    setChecking(true)
    setSaid({ text: '', quiet: false })
    const before = spaceGate(getSpaceState(), { online: onlineRef.current })
    let answered = false
    try {
      answered = !!(await refreshSpaces({ force: true }))?.answered
    } catch {
      // refreshSpaces keeps what it knew; the gate words say the rest.
    } finally {
      busy.current = false
      setChecking(false)
      setSaid(recheckWords(before, getSpaceState(), { online: onlineRef.current, answered }))
    }
  }, [])

  const makePersonal = useCallback(async () => {
    if (making) return null
    setMaking(true)
    try {
      return await ensurePersonalSpace()
    } finally {
      setMaking(false)
    }
  }, [making])

  return {
    sp,
    gate,
    personal,
    groups,
    hosted: sp.hosted,
    lookup: !!sp.lookup,
    setLookup,
    retryHosted,
    lookUpWords: hostedLookUpWords(host),
    wildcard: !!sp.capabilities?.spacesWildcard,
    recheck,
    checking,
    said,
    makePersonal,
    making,
    online,
  }
}

export default useSpaceSettings
