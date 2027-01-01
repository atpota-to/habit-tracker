// useSpaceSettings(): Settings → Private spaces (plan P6.10; data-map §6.12,
// docs/SPACES.md "Turning it on").
//
//   const m = useSpaceSettings()
//   m.gate       utils/spacesView.js#spaceGate: 'checking' | 'ready' | 'off' (+ words)
//   m.personal   { uri, exists, trackers, forms, checkins, boards, words }  your own space ("Just you";
//                `checkins` and `boards`: the private ones, D-50;
//                `forms`: the forms outside it whose private columns it keeps, D-26,
//                or a workout's private routes, D-28, as rows { uri, name, columns,
//                routes, subtitle, tracker } (spacesView#formsWithPrivateColumns);
//                `words` counts the trackers, those columns and the workouts
//                whose routes it keeps: "1 tracker and 1 column")
//   m.groups     useGroupRows' rows (name, members, mine), yours first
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
import { ensurePersonalSpace, getSpaceState, refreshSpaces, useSpaces } from '../state/spaceStore.js'
import { spaceOf, useTrackers } from '../state/trackerStore.js'
import { useOnline } from '../state/syncStore.js'
import { formsWithPrivateColumns, personalWords, recheckWords, spaceGate, trackersInSpace } from '../utils/spacesView.js'
import { isPrivateCheckin } from '../utils/privateCheckins.js'
import { useGroupRows } from './useGroups.js'
import { useMinute } from './useMinute.js'

export function useSpaceSettings() {
  const sp = useSpaces()
  const { trackers, checkins: setup, dashboards, privateSettings } = useTrackers()
  const online = useOnline()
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
    const forms = formsWithPrivateColumns(trackers, spaceOf)
    const columns = forms.reduce((n, f) => n + f.columns.length, 0)
    // A workout's routes kept there (P8.6) count too, so it never reads empty while it holds them.
    const routes = forms.filter((f) => f.routes).length
    const checkins = (setup?.value?.checkins || []).filter(isPrivateCheckin)
    const boards = (dashboards || []).filter((d) => spaceOf(d))
    const words = personalWords({ exists: !!sp.personal, count: list.length, columns, routes, checkins: checkins.length, boards: boards.length, settings: !!privateSettings })
    return { uri: sp.personal || null, exists: !!sp.personal, trackers: list, forms, checkins, boards, words }
  }, [trackers, sp.personal, setup, dashboards, privateSettings])
  const groups = useMemo(() => [...rows.groups].sort((a, b) => Number(b.mine) - Number(a.mine)), [rows.groups])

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

  return { sp, gate, personal, groups, recheck, checking, said, makePersonal, making, online }
}

export default useSpaceSettings
