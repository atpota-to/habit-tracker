// The Trackers screens' shared state: how they group (by area with
// `?group=folder`, D-13, D-27; by check-in otherwise), what the search
// holds, and the query string the List | Board switch carries so both views
// group the same way.
import { useCallback, useState } from 'react'
import { useSearchParams } from 'react-router-dom'

export function useTrackersView() {
  const [params, setParams] = useSearchParams()
  const group = params.get('group') === 'folder' ? 'folder' : 'checkin'
  const setGroup = useCallback(
    (g) => {
      setParams(
        (prev) => {
          const next = new URLSearchParams(prev)
          if (g === 'folder') next.set('group', 'folder')
          else next.delete('group')
          return next
        },
        { replace: true },
      )
    },
    [setParams],
  )
  const [query, setQuery] = useState('')
  return { group, setGroup, query, setQuery, search: group === 'folder' ? 'group=folder' : '' }
}

export default useTrackersView
