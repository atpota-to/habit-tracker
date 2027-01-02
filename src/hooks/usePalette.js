// usePalette(query): what Search and commands shows for what is typed
// (D-49, P24; the model and its words are utils/palette.js, pure).
//
//   const { groups, options, status, retry } = usePalette(query)
//
// - `groups`: `[{ id, label, items, more?, note?, retry? }]`, in order: the
//   home groups before a search, the search's groups (the offer to find
//   people last), or the People group alone for a search that begins with @.
// - `options`: every item in the order it is drawn, for the arrow keys.
// - `status`: what a reader hears as the list changes.
// - `retry()`: ask the people search again after it failed.
//
// It reads only what this device already holds (the store's slices, the
// spaces' and groups' names already read, the challenges Friends reads), so
// opening the palette asks the network nothing. Bluesky's people search runs
// only for a search that begins with @ (utils/palette.js, "People").
import { useEffect, useMemo } from 'react'
import { useLocation } from 'react-router-dom'
import { useAuth } from './useAuth.js'
import { useNextCheckin } from './useNextCheckin.js'
import { useHomeChallenges } from './useHomeChallenges.js'
import { useActorSearch } from './useActorSearch.js'
import { useSettingsTheme } from './useSettingsTheme.js'
import { useMinute } from './useMinute.js'
import { useCanStartGroup, useSpaceKind } from './useSpaceKind.js'
import { useCheckinConfig, useClock, useTrackers } from '../state/trackerStore.js'
import { loadSpaceLabel, useSpaces } from '../state/spaceStore.js'
import { useGroupStore } from '../state/groupStore.js'
import { useOnline } from '../state/syncStore.js'
import { PLACE_PATHS } from '../app/nav.js'
import { pageOf } from '../app/commands.js'
import { parseRecordRoute } from '../utils/permalinks.js'
import { challengeEntries } from '../utils/friendsGroups.js'
import { groupName } from '../utils/atgroups.js'
import { NAMELESS_CIRCLE } from '../utils/groupKind.js'
import { AUTO_KIND, KINDS } from '../utils/trackerForm.js'
import { PEOPLE_MIN, flatten, isPeopleQuery, paletteGroups, paletteItems, peopleQuery, statusWords } from '../utils/palette.js'

const ALL_KINDS = [...KINDS, AUTO_KIND]

/** Your circles and groups, as the palette lists them: `[{ key, name, kind }]`. */
function useGroupRows() {
  const spaces = useSpaces()
  const atGroups = useGroupStore()
  // A group's own tracker space is the group, which is listed by its account.
  const kindOf = useSpaceKind()
  const list = spaces.supported ? (spaces.groups || []).filter((g) => kindOf(g.uri) === 'circle') : []
  const key = list.map((g) => g.uri).join(' ')
  // A circle's name is its descriptor's, read once and kept (as Friends does).
  useEffect(() => {
    for (const g of list) if (spaces.labelsBySpace[g.uri] === undefined) loadSpaceLabel(g.uri)
    // The labels are read as a guard; the loader caches what it reads.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key])
  return useMemo(
    () => [
      ...list.map((g) => ({ key: g.uri, kind: 'circle', name: spaces.labelsBySpace[g.uri] || NAMELESS_CIRCLE })),
      ...(atGroups.mine || []).map((did) => {
        const e = atGroups.groups?.[did]
        return { key: e?.handle || did, kind: 'group', name: groupName(e?.profile, e?.handle) }
      }),
    ],
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [key, spaces.labelsBySpace, atGroups.mine, atGroups.groups],
  )
}

export function usePalette(query) {
  const location = useLocation()
  const { session } = useAuth()
  const { trackers, folders, challenges, participations, dashboards } = useTrackers()
  const { running } = useClock()
  const config = useCheckinConfig()
  const next = useNextCheckin()
  const spaces = useSpaces()
  const groups = useGroupRows()
  const ownGroups = useCanStartGroup()
  const kindOf = useSpaceKind()
  const online = useOnline()
  const [theme] = useSettingsTheme()
  const now = useMinute()

  // The challenges you joined but didn't make, as Friends reads them (cached for the session).
  const own = useMemo(() => new Set((challenges || []).map((c) => c.uri)), [challenges])
  const remote = useHomeChallenges((participations || []).map((p) => p.value?.challenge).filter((u) => u && !own.has(u)))
  const hour = `${now.getFullYear()}-${now.getMonth()}-${now.getDate()}-${now.getHours()}`
  const entries = useMemo(
    () => challengeEntries({ challenges: [...(challenges || []), ...remote.values()], participations, now, kindOf }),
    // The order only moves by the hour.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [challenges, remote, participations, hour, kindOf],
  )

  const checkins = config?.value?.checkins
  const page = useMemo(
    () => pageOf(location, parseRecordRoute(location.pathname), trackers),
    [location, trackers],
  )
  const items = useMemo(
    () =>
      paletteItems({
        trackers,
        running,
        folders,
        did: session?.did || null,
        checkins: Array.isArray(checkins) ? checkins : [],
        next,
        challenges: entries,
        dashboards,
        groups,
        kinds: ALL_KINDS,
        page,
        theme,
        can: { spaces: !!spaces.supported, groups: !!spaces.supported, ownGroups },
        paths: PLACE_PATHS,
      }),
    [trackers, running, folders, session?.did, checkins, next, entries, dashboards, groups, ownGroups, page, theme, spaces.supported],
  )

  // People: asked only by a search that begins with @.
  const asking = isPeopleQuery(query)
  const people = useActorSearch(asking ? peopleQuery(query) : '', { limit: 5, minLength: PEOPLE_MIN })
  const { results, loading, failed, settled, retry } = people
  const shown = useMemo(
    () => paletteGroups(items, query, { results, loading, failed, settled, online }),
    [items, query, results, loading, failed, settled, online],
  )
  const options = useMemo(() => flatten(shown), [shown])
  return { groups: shown, options, status: statusWords(shown, query), retry }
}

export default usePalette
