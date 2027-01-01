// The Trackers screens' shared state: how they group (by area, D-53, unless
// the address says `?group=checkin`; D-13, D-27), what the search holds, and
// the query string the List | Board switch carries so both views group the
// same way. Which grouping an address names is utils/boardGroups.js's to say.
import { useCallback, useState } from 'react'
import { useSearchParams } from 'react-router-dom'
import { groupFrom, groupQuery } from '../../utils/boardGroups.js'

export function useTrackersView() {
  const [params, setParams] = useSearchParams()
  const group = groupFrom(params.get('group'))
  const setGroup = useCallback(
    (g) => {
      setParams(
        (prev) => {
          const next = new URLSearchParams(prev)
          // The default needs no word: an address that names it loses the word.
          next.delete('group')
          if (groupQuery(g)) next.set('group', groupFrom(g))
          return next
        },
        { replace: true },
      )
    },
    [setParams],
  )
  const [query, setQuery] = useState('')
  return { group, setGroup, query, setQuery, search: groupQuery(group) }
}

export default useTrackersView
