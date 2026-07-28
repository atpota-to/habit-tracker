import { useState, useEffect, useMemo, useRef } from 'react'
import { Search, X } from 'lucide-react'
import Row, { Group } from './grain/Row.jsx'
import { fetchRepoCollections } from '../state/trackerStore.js'
import { isTouchDevice } from '../utils/device.js'
import NsidText from './NsidText.jsx'

// Looks-like-an-NSID (reversed-domain with at least one dot), for the free-entry row.
const looksLikeNsid = (s) => /^[a-z][a-z0-9-]*(\.[a-z][a-z0-9-]*){2,}$/i.test(s.trim())

// Picker for a collection (lexicon) NSID from the signed-in user's repo. The
// repo's collections come from com.atproto.repo.describeRepo; a typed NSID that
// isn't in the repo can still be used (the feature connects ANY lexicon).
//
// GRAIN: this is not a modal any more. The current selection is a row; tapping it
// unfolds a search row and the collection list INLINE, directly underneath —
// which is also what makes it work inside the create sheet without a portal, a
// second scrim, or a stacked dialog.
export default function LexiconPicker({ value, onChange }) {
  const [open, setOpen] = useState(false)
  const [query, setQuery] = useState('')
  const [collections, setCollections] = useState([])
  const [loading, setLoading] = useState(false)
  const [loaded, setLoaded] = useState(false)
  const searchRef = useRef(null)

  // Fetch the repo's collections the first time the list opens.
  useEffect(() => {
    if (!open || loaded) return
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

  // Offer the typed value as a custom choice when it's a plausible NSID we don't
  // already list, so power users can connect a collection describeRepo didn't return.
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
        units={2}
        label="Collection"
        value={value ? <NsidText nsid={value} /> : 'Choose a collection'}
        tone={value ? 'ink' : 'quiet'}
        onPress={() => (open ? close() : setOpen(true))}
        aria-expanded={open}
        chevron
      />
      {open && (
        <>
          <div className="g-search">
            <Search size={15} aria-hidden="true" />
            <input
              ref={searchRef}
              className="g-search-in"
              placeholder="Search your lexicons…"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Escape') {
                  e.preventDefault()
                  close()
                }
              }}
              autoCapitalize="none"
              autoCorrect="off"
              spellCheck={false}
              aria-label="Search collections"
            />
            <button type="button" className="g-btn g-btn--icon g-btn--quiet" onClick={close} aria-label="Close the collection list">
              <X size={16} />
            </button>
          </div>

          {custom && (
            <Row units={2} label={<NsidText nsid={custom} />} value="Use this id" tone="quiet" onPress={() => pick(custom)} />
          )}
          {/* A status line is not a name: `label` renders as `.g-k b` — ink,
              weight 600 — so "No collections found in your repo." read as a
              heading. Children put it in the quiet `.g-k` voice instead. */}
          {loading && !loaded && (
            <Row units={1}>
              <span className="g-k">Reading your collections…</span>
            </Row>
          )}
          {loaded && filtered.length === 0 && !custom && (
            <Row units={1}>
              <span className="g-k">
                {collections.length ? 'Nothing matches that.' : 'No collections in your repo yet.'}
              </span>
            </Row>
          )}
          {filtered.map((nsid) => (
            <Row
              key={nsid}
              units={2}
              label={<NsidText nsid={nsid} />}
              value={nsid === value ? 'Selected' : undefined}
              tone="quiet"
              on={nsid === value}
              onPress={() => pick(nsid)}
            />
          ))}
        </>
      )}
    </Group>
  )
}
