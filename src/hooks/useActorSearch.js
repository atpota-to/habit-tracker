import { useCallback, useEffect, useMemo, useState } from 'react'
import { searchActorsTypeahead } from '../services/bskyService.js'

/**
 * Debounced account search by name or handle
 * (`bskyService.js#searchActorsTypeahead`: an index of every account, then
 * Bluesky), for invite pickers, people search and the sign-in field. Salvaged from `HandleTypeahead`, `PeopleSearch` and
 * `landing/SignInForm` (data-map §7.2).
 *
 * - The query is trimmed and a leading "@" dropped; below `minLength`
 *   characters nothing is searched and the results clear.
 * - Each change waits 220 ms; a late answer to a query that has since changed
 *   never lands (the sign-in copy had no such guard).
 * - `exclude` (DIDs, or `{ did }` rows such as the people already chosen) is
 *   filtered out of the results without searching again.
 *
 * Returns `{ results, loading, settled, failed, retry }`: `results` are
 * `[{ did, handle, displayName, avatar }]` (the last answer stays while the
 * next is pending); `loading` is true from the keystroke until the answer
 * lands; `settled` is true only once the answer for the current query is in,
 * so "matched nobody" can be told from "still looking"; `failed` says that
 * answer was the search not answering (not "nobody matches"), and `retry()`
 * asks again with the same query: `failed` holds while it does (`loading`),
 * so the line and its Try again stay put until the new answer lands.
 */
export function useActorSearch(query, { limit = 8, minLength = 1, exclude = [], delay = 220 } = {}) {
  const q = String(query || '').trim().replace(/^@/, '')
  const min = Math.max(1, minLength)
  const [answer, setAnswer] = useState({ q: '', results: [], failed: false })
  const [loading, setLoading] = useState(false)
  const [nonce, setNonce] = useState(0)
  const retry = useCallback(() => setNonce((n) => n + 1), [])

  useEffect(() => {
    if (q.length < min) {
      setAnswer({ q, results: [], failed: false })
      setLoading(false)
      return undefined
    }
    // The flag is read after the await, so a superseded answer is dropped.
    let live = true
    setLoading(true)
    const t = setTimeout(async () => {
      let failed = false
      const found = await searchActorsTypeahead(q, limit, {
        onError: () => {
          failed = true
        },
      })
      if (!live) return
      setAnswer({ q, results: found, failed })
      setLoading(false)
    }, delay)
    return () => {
      live = false
      clearTimeout(t)
    }
  }, [q, min, limit, delay, nonce])

  const excludeKey = (exclude || [])
    .map((x) => (typeof x === 'string' ? x : x?.did))
    .filter(Boolean)
    .join(',')
  const results = useMemo(() => {
    if (!excludeKey) return answer.results
    const skip = new Set(excludeKey.split(','))
    return answer.results.filter((a) => !skip.has(a.did))
  }, [answer, excludeKey])

  const settled = !loading && q.length >= min && answer.q === q
  return { results, loading, settled, failed: q.length >= min && answer.q === q && answer.failed, retry }
}
