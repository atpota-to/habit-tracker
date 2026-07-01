import { useState, useEffect, useRef } from 'react'
import { X, Search } from 'lucide-react'
import { searchActorsTypeahead } from '../services/bskyService.js'

function Avatar({ actor, size = 26 }) {
  if (actor.avatar) return <img className="ta-avatar" src={actor.avatar} alt="" style={{ width: size, height: size }} />
  return (
    <div className="ta-avatar center" style={{ width: size, height: size, display: 'flex' }}>
      {(actor.handle || '?')[0]?.toUpperCase()}
    </div>
  )
}

// Bluesky handle typeahead → builds an allowlist of { did, handle, displayName, avatar }.
// `selected` is the current list; `onChange(next)` updates it. Debounced public
// AppView search; already-selected actors are filtered out of results.
export default function HandleTypeahead({ selected = [], onChange }) {
  const [query, setQuery] = useState('')
  const [results, setResults] = useState([])
  const [loading, setLoading] = useState(false)
  const timer = useRef(null)

  useEffect(() => {
    const q = query.trim()
    if (timer.current) clearTimeout(timer.current)
    if (!q) {
      setResults([])
      setLoading(false)
      return
    }
    setLoading(true)
    timer.current = setTimeout(async () => {
      const actors = await searchActorsTypeahead(q, 8)
      const chosen = new Set(selected.map((s) => s.did))
      setResults(actors.filter((a) => !chosen.has(a.did)))
      setLoading(false)
    }, 220)
    return () => timer.current && clearTimeout(timer.current)
  }, [query, selected])

  const add = (actor) => {
    if (!selected.some((s) => s.did === actor.did)) onChange([...selected, actor])
    setQuery('')
    setResults([])
  }
  const remove = (did) => onChange(selected.filter((s) => s.did !== did))

  return (
    <div className="ta">
      <div className="ta-input-wrap">
        <Search size={15} className="muted" />
        <input
          className="ta-input"
          placeholder="Search a Bluesky handle…"
          value={query}
          onChange={(e) => setQuery(e.target.value)}
          autoCapitalize="none"
          autoCorrect="off"
          spellCheck={false}
        />
      </div>

      {query.trim() && (
        <div className="ta-results">
          {loading && <div className="ta-empty tiny muted">Searching…</div>}
          {!loading && results.length === 0 && <div className="ta-empty tiny muted">No matches</div>}
          {results.map((a) => (
            <button key={a.did} type="button" className="ta-result" onClick={() => add(a)}>
              <Avatar actor={a} />
              <span className="ta-result-main">
                <span className="ta-result-name truncate">{a.displayName || a.handle}</span>
                <span className="ta-result-handle truncate">@{a.handle}</span>
              </span>
            </button>
          ))}
        </div>
      )}

      {selected.length > 0 && (
        <div className="ta-chips">
          {selected.map((a) => (
            <span key={a.did} className="ta-chip">
              <Avatar actor={a} size={20} />
              <span className="truncate">@{a.handle}</span>
              <button type="button" className="ta-chip-x" onClick={() => remove(a.did)} aria-label={`Remove ${a.handle}`}>
                <X size={13} />
              </button>
            </span>
          ))}
        </div>
      )}
    </div>
  )
}
