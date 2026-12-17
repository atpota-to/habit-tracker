// A catalogue search as you type (D-31): Bookhive's books or Wikidata's
// films (services/catalogService.js), sent after a pause in typing, the last
// one only (an earlier answer arriving late is dropped). Network only: offline
// it says so rather than finding nothing.
//
//   const { status, results } = useCatalogSearch('books', query)
//   status: 'idle' (too short to send) | 'searching' | 'done' | 'error' | 'offline'
import { useEffect, useState } from 'react'
import { MIN_QUERY, searchBooks, searchFilms } from '../services/catalogService.js'
import { useSync } from '../state/syncStore.js'

const PAUSE_MS = 350
const IDLE = { status: 'idle', results: [], query: '' }

export function useCatalogSearch(kind, query) {
  const { online } = useSync()
  const [state, setState] = useState(IDLE)
  const q = String(query || '').trim()
  useEffect(() => {
    if (q.length < MIN_QUERY) {
      setState(IDLE)
      return undefined
    }
    if (!online) {
      setState({ status: 'offline', results: [], query: q })
      return undefined
    }
    const ctrl = new AbortController()
    setState((s) => ({ status: 'searching', results: s.results, query: q }))
    const t = setTimeout(() => {
      const search = kind === 'films' ? searchFilms : searchBooks
      search(q, { signal: ctrl.signal })
        .then((results) => setState({ status: 'done', results, query: q }))
        .catch((e) => {
          if (e?.name === 'AbortError') return
          setState({ status: 'error', results: [], query: q })
        })
    }, PAUSE_MS)
    return () => {
      clearTimeout(t)
      ctrl.abort()
    }
  }, [kind, q, online])
  return state
}

export default useCatalogSearch
