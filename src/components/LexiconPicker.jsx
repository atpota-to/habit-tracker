import { useState, useEffect, useMemo } from 'react'
import { createPortal } from 'react-dom'
import { motion, AnimatePresence, useMotionValue, useTransform, useDragControls, animate } from 'motion/react'
import { Search, X, Check, ChevronDown, Database } from 'lucide-react'
import { fetchRepoCollections } from '../state/trackerStore.js'
import { isTouchDevice } from '../utils/device.js'
import NsidText from './NsidText.jsx'

const DISMISS_OFFSET = 100
const DISMISS_VELOCITY = 700

// Looks-like-an-NSID (reversed-domain with at least one dot), for the free-entry row.
const looksLikeNsid = (s) => /^[a-z][a-z0-9-]*(\.[a-z][a-z0-9-]*){2,}$/i.test(s.trim())

// Searchable picker for a collection (lexicon) NSID from the signed-in user's
// repo. Dependency-free, modeled on EmojiPicker: a trigger showing the current
// selection opens a half-height bottom sheet (portaled to body so the parent
// sheet's transform doesn't clip it) with a search box + scrollable list. The
// repo's collections come from com.atproto.repo.describeRepo; a typed NSID that
// isn't in the repo can still be used (the feature connects ANY lexicon).
export default function LexiconPicker({ value, onChange }) {
  const [open, setOpen] = useState(false)
  const [query, setQuery] = useState('')
  const [collections, setCollections] = useState([])
  const [loading, setLoading] = useState(false)
  const [loaded, setLoaded] = useState(false)

  const dragControls = useDragControls()
  const dragY = useMotionValue(0)
  const scrimOpacity = useTransform(dragY, [0, 360], [1, 0.2])

  // Fetch the repo's collections the first time the sheet opens.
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

  useEffect(() => {
    if (!open) return
    const onKey = (e) => {
      if (e.key === 'Escape') close()
    }
    document.addEventListener('keydown', onKey)
    const prev = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    return () => {
      document.removeEventListener('keydown', onKey)
      document.body.style.overflow = prev
    }
  }, [open])

  return (
    <div className="lex-picker">
      <button type="button" className="lex-trigger" onClick={() => setOpen(true)} aria-haspopup="dialog" aria-expanded={open}>
        <Database size={15} className="muted" />
        <span className={`lex-trigger-label${value ? '' : ' placeholder'}`}>{value ? <NsidText nsid={value} /> : 'Choose a collection'}</span>
        <ChevronDown size={16} className="muted" />
      </button>

      {createPortal(
        <AnimatePresence onExitComplete={() => dragY.set(0)}>
          {open && (
            <motion.div
              className="sheet-backdrop lex-backdrop"
              onClick={close}
              // No entry fade — Safari defers the scrim/panel backdrop-filter
              // inside an opacity-animated ancestor (the blur popped in late).
              // The scrim fades itself in via the sheet-scrim-in keyframes.
              initial={{ opacity: 1 }}
              animate={{ opacity: 1 }}
              exit={{ opacity: 0, transition: { duration: 0.3, ease: 'easeIn' } }}
            >
              <motion.div className="sheet-scrim" style={{ opacity: scrimOpacity }} aria-hidden="true" />
              <motion.div
                className="sheet emoji-sheet"
                role="dialog"
                aria-modal="true"
                aria-label="Choose a collection"
                onClick={(e) => e.stopPropagation()}
                drag="y"
                dragControls={dragControls}
                dragListener={false}
                dragMomentum={false}
                dragConstraints={{ top: 0, bottom: 0 }}
                dragElastic={{ top: 0, bottom: 1 }}
                onDrag={(_, info) => dragY.set(Math.max(0, info.offset.y))}
                onDragEnd={(_, info) => {
                  if (info.offset.y > DISMISS_OFFSET || info.velocity.y > DISMISS_VELOCITY) close()
                  else animate(dragY, 0, { type: 'spring', stiffness: 550, damping: 45 })
                }}
                initial={{ y: '100%' }}
                animate={{ y: 0 }}
                exit={{ y: '100%' }}
                transition={{ duration: 0.3, ease: [0.22, 1, 0.36, 1] }}
              >
                <div className="sheet-handle-hit" onPointerDown={(e) => dragControls.start(e)} aria-hidden="true">
                  <div className="sheet-handle" />
                </div>
                <div className="sheet-head">
                  <h2>Choose a collection</h2>
                  <button className="btn btn-icon btn-ghost" onClick={close} aria-label="Close">
                    <X size={18} />
                  </button>
                </div>
                <div className="emoji-sheet-body">
                  <div className="emoji-search">
                    <Search size={15} className="muted" />
                    <input
                      className="emoji-search-input"
                      placeholder="Search your lexicons…"
                      value={query}
                      onChange={(e) => setQuery(e.target.value)}
                      autoCapitalize="none"
                      autoCorrect="off"
                      spellCheck={false}
                      autoFocus={!isTouchDevice()}
                    />
                  </div>
                  <div className="lex-list">
                    {custom && (
                      <button type="button" className="lex-row" onClick={() => pick(custom)}>
                        <span className="lex-nsid truncate">
                          <NsidText nsid={custom} />
                        </span>
                        <span className="lex-use tiny">Use this NSID</span>
                      </button>
                    )}
                    {loading && !loaded && <div className="tiny muted lex-empty">Loading your collections…</div>}
                    {loaded && filtered.length === 0 && !custom && (
                      <div className="tiny muted lex-empty">
                        {collections.length ? 'No collection matches.' : 'No collections found in your repo.'}
                      </div>
                    )}
                    {filtered.map((nsid) => (
                      <button
                        key={nsid}
                        type="button"
                        className={`lex-row${nsid === value ? ' selected' : ''}`}
                        onClick={() => pick(nsid)}
                      >
                        <span className="lex-nsid truncate">
                          <NsidText nsid={nsid} />
                        </span>
                        {nsid === value && <Check size={15} strokeWidth={3} className="lex-check" />}
                      </button>
                    ))}
                  </div>
                </div>
              </motion.div>
            </motion.div>
          )}
        </AnimatePresence>,
        document.body,
      )}
    </div>
  )
}
