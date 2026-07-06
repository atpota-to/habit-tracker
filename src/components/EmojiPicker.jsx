import { useState, useMemo, useEffect } from 'react'
import { createPortal } from 'react-dom'
import { motion, AnimatePresence, useMotionValue, useTransform, useDragControls, animate } from 'motion/react'
import { Search, X } from 'lucide-react'
import SubstrateIcon from './SubstrateIcon.jsx'
import { EMOJI_CATEGORIES, ALL_EMOJIS, isEmojiGlyph } from '../constants/emojis.js'
import { isTouchDevice } from '../utils/device.js'

// Drag past this far (px) or fling faster than this (px/s) to dismiss.
const DISMISS_OFFSET = 100
const DISMISS_VELOCITY = 700

// Emoji picker for choosing a tracker glyph. Dependency-free: renders a trigger
// showing the current glyph; tapping it opens a half-height bottom sheet with a
// searchable, categorized grid. Like the app's other sheets it has a drag handle
// and can be flung down to dismiss. `value` is the emoji string (or '');
// `onChange(emoji|'')` updates it. `substrate` (tolerant `kind` alias) drives the
// fallback icon preview when no emoji is chosen.
//
// The overlay is portaled to document.body because this picker is used inside
// other sheets, whose motion transform would otherwise clip a fixed-position
// child to the sheet instead of the viewport.
export default function EmojiPicker({ value, onChange, substrate, kind, variant = 'full' }) {
  const [open, setOpen] = useState(false)
  const [query, setQuery] = useState('')
  const [cat, setCat] = useState(EMOJI_CATEGORIES[0].id)

  const dragControls = useDragControls()
  // Live drag distance (px, >= 0) — drives the backdrop dim while dragging.
  const dragY = useMotionValue(0)
  const scrimOpacity = useTransform(dragY, [0, 360], [1, 0.2])

  const results = useMemo(() => {
    const q = query.trim().toLowerCase()
    if (q) return ALL_EMOJIS.filter(([e, k]) => e.includes(q) || k.includes(q)).map(([e]) => e)
    return (EMOJI_CATEGORIES.find((c) => c.id === cat) || EMOJI_CATEGORIES[0]).emojis.map(([e]) => e)
  }, [query, cat])

  const close = () => {
    setOpen(false)
    setQuery('')
  }

  const pick = (emoji) => {
    onChange(emoji === value ? '' : emoji)
    close()
  }

  // Escape to close + lock body scroll while the overlay is up.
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

  // `glyph` variant is just the emoji tile — no label, no clear button — for
  // inlining next to another field (e.g. the compact icon+name row in Settings).
  const glyph = isEmojiGlyph(value) ? value : <SubstrateIcon substrate={substrate ?? kind} size={22} />

  return (
    <div className={`emoji-picker${variant === 'glyph' ? ' emoji-picker-glyph' : ''}`}>
      {variant === 'glyph' ? (
        <button
          type="button"
          className="emoji-glyph-btn"
          onClick={() => setOpen(true)}
          aria-haspopup="dialog"
          aria-expanded={open}
          aria-label={isEmojiGlyph(value) ? 'Change emoji' : 'Choose an emoji'}
        >
          <span className="emoji-trigger-glyph">{glyph}</span>
        </button>
      ) : (
        <button type="button" className="emoji-trigger" onClick={() => setOpen(true)} aria-haspopup="dialog" aria-expanded={open}>
          <span className="emoji-trigger-glyph">{glyph}</span>
          <span className="emoji-trigger-label">{isEmojiGlyph(value) ? 'Change emoji' : 'Choose an emoji'}</span>
          {isEmojiGlyph(value) && (
            <span
              className="emoji-clear"
              role="button"
              tabIndex={0}
              aria-label="Remove emoji"
              onClick={(e) => {
                e.stopPropagation()
                onChange('')
              }}
            >
              <X size={14} />
            </span>
          )}
        </button>
      )}

      {createPortal(
        <AnimatePresence onExitComplete={() => dragY.set(0)}>
          {open && (
            <motion.div
              className="sheet-backdrop emoji-backdrop"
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
                aria-label="Choose an emoji"
                onClick={(e) => e.stopPropagation()}
                drag="y"
                dragControls={dragControls}
                dragListener={false}
                dragMomentum={false}
                dragConstraints={{ top: 0, bottom: 0 }}
                dragElastic={{ top: 0, bottom: 1 }}
                onDrag={(_, info) => dragY.set(Math.max(0, info.offset.y))}
                onDragEnd={(_, info) => {
                  if (info.offset.y > DISMISS_OFFSET || info.velocity.y > DISMISS_VELOCITY) {
                    close()
                  } else {
                    animate(dragY, 0, { type: 'spring', stiffness: 550, damping: 45 })
                  }
                }}
                initial={{ y: '100%' }}
                animate={{ y: 0 }}
                exit={{ y: '100%' }}
                transition={{ duration: 0.3, ease: [0.22, 1, 0.36, 1] }}
              >
                <div
                  className="sheet-handle-hit"
                  onPointerDown={(e) => dragControls.start(e)}
                  aria-hidden="true"
                >
                  <div className="sheet-handle" />
                </div>
                <div className="sheet-head">
                  <h2>Choose an emoji</h2>
                  <button className="btn btn-icon btn-ghost" onClick={close} aria-label="Close">
                    <X size={18} />
                  </button>
                </div>
                <div className="emoji-sheet-body">
                  <div className="emoji-search">
                    <Search size={15} className="muted" />
                    <input
                      className="emoji-search-input"
                      placeholder="Search emoji…"
                      value={query}
                      onChange={(e) => setQuery(e.target.value)}
                      autoFocus={!isTouchDevice()}
                    />
                  </div>
                  {!query && (
                    <div className="emoji-tabs">
                      {EMOJI_CATEGORIES.map((c) => (
                        <button
                          key={c.id}
                          type="button"
                          className={`emoji-tab${cat === c.id ? ' active' : ''}`}
                          onClick={() => setCat(c.id)}
                          title={c.label}
                          aria-label={c.label}
                        >
                          {c.icon}
                        </button>
                      ))}
                    </div>
                  )}
                  <div className="emoji-grid emoji-grid-full">
                    {results.length === 0 && <div className="tiny muted" style={{ padding: '10px 4px' }}>No matches</div>}
                    {results.map((e) => (
                      <button
                        key={e}
                        type="button"
                        className={`emoji-cell${e === value ? ' selected' : ''}`}
                        onClick={() => pick(e)}
                      >
                        {e}
                      </button>
                    ))}
                  </div>
                </div>
              </motion.div>
            </motion.div>
          )}
        </AnimatePresence>,
        document.body
      )}
    </div>
  )
}
