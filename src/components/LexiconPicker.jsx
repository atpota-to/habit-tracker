import { useState, useEffect, useMemo, useRef } from 'react'
import Row, { Group } from './mt/Row.jsx'
import { TextInput } from './mt/Field.jsx'
import { fetchRepoCollections } from '../state/trackerStore.js'
import { isTouchDevice } from '../utils/device.js'

/**
 * Pick a collection from the signed-in repository.
 *
 * The chosen collection is a row; pressing it unfolds a search line and the
 * list INLINE underneath, which is also what lets it live inside a sheet
 * without a second scrim or a stacked dialog. A typed NSID that
 * `describeRepo` did not return can still be used — the feature connects ANY
 * lexicon, so the row says "Use this id" rather than refusing.
 *
 * @param {string} value @param {Function} onChange  (nsid) => void
 */
const looksLikeNsid = (s) => /^[a-z][a-z0-9-]*(\.[a-z][a-z0-9-]*){2,}$/i.test(String(s).trim())

/** Two-tone id: the authority dim, the record type ink. */
function Nsid({ nsid }) {
  const s = String(nsid || '')
  const i = s.lastIndexOf('.')
  if (i < 0) return <span className="mt-ink">{s}</span>
  return (
    <>
      <span className="mt-dim">{s.slice(0, i + 1)}</span>
      <span className="mt-ink">{s.slice(i + 1)}</span>
    </>
  )
}

export default function LexiconPicker({ value, onChange }) {
  const [open, setOpen] = useState(false)
  const [query, setQuery] = useState('')
  const [collections, setCollections] = useState([])
  const [loading, setLoading] = useState(false)
  const [loaded, setLoaded] = useState(false)
  const searchRef = useRef(null)

  // Read the repo's collections the first time the list opens.
  useEffect(() => {
    if (!open || loaded) return undefined
    let alive = true
    setLoading(true)
    fetchRepoCollections()
      .then((cols) => {
        if (!alive) return
        setCollections([...cols].sort((a, b) => a.localeCompare(b)))
        setLoaded(true)
      })
      .finally(() => alive && setLoading(false))
    return () => {
      alive = false
    }
  }, [open, loaded])

  // Typing is the point of opening it — on a pointer device, put the caret there.
  useEffect(() => {
    if (open && !isTouchDevice()) searchRef.current?.focus()
  }, [open])

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase()
    if (!q) return collections
    return collections.filter((c) => c.toLowerCase().includes(q))
  }, [query, collections])

  const custom = useMemo(() => {
    const q = query.trim()
    if (!q || !looksLikeNsid(q) || collections.includes(q)) return null
    return q
  }, [query, collections])

  const close = () => {
    setOpen(false)
    setQuery('')
  }
  const pick = (nsid) => {
    onChange(nsid)
    close()
  }

  return (
    <Group>
      <Row
        k="Collection"
        v={value ? <Nsid nsid={value} /> : 'Choose a collection'}
        t={open ? 'Close' : '›'}
        onClick={() => (open ? close() : setOpen(true))}
        aria-expanded={open}
        ariaLabel="Choose a collection"
      />
      {open ? (
        <>
          <div className="mt-lex-search">
            <TextInput
              ref={searchRef}
              value={query}
              onChange={setQuery}
              onKeyDown={(e) => {
                if (e.key === 'Escape') {
                  e.preventDefault()
                  e.stopPropagation()
                  close()
                }
              }}
              label="Search your collections"
              placeholder="Search your collections"
              autoCapitalize="none"
              autoCorrect="off"
              spellCheck={false}
            />
          </div>

          {custom ? <Row k={<Nsid nsid={custom} />} v="Not in your repo" t="Use this id" onClick={() => pick(custom)} /> : null}
          {loading && !loaded ? <Row k="" v="Reading your collections…" /> : null}
          {loaded && filtered.length === 0 && !custom ? (
            <Row k="" v={collections.length ? 'Nothing matches that.' : 'No collections in your repository yet.'} />
          ) : null}
          {filtered.map((nsid) => (
            <Row
              key={nsid}
              k={<Nsid nsid={nsid} />}
              v=""
              t={nsid === value ? 'Chosen' : 'Use'}
              onClick={() => pick(nsid)}
              ariaLabel={`Use ${nsid}`}
            />
          ))}
        </>
      ) : null}
    </Group>
  )
}
