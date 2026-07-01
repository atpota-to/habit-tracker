import { useState, useMemo } from 'react'
import { Search, X } from 'lucide-react'
import KindIcon from './KindIcon.jsx'
import { EMOJI_CATEGORIES, ALL_EMOJIS, isEmojiGlyph } from '../constants/emojis.js'

// Inline emoji picker for choosing a tracker glyph. Dependency-free: renders a
// trigger showing the current glyph; tapping it expands a searchable, categorized
// grid. `value` is the emoji string (or ''); `onChange(emoji|'')` updates it.
// `kind` drives the fallback icon preview when no emoji is chosen.
export default function EmojiPicker({ value, onChange, kind }) {
  const [open, setOpen] = useState(false)
  const [query, setQuery] = useState('')
  const [cat, setCat] = useState(EMOJI_CATEGORIES[0].id)

  const results = useMemo(() => {
    const q = query.trim().toLowerCase()
    if (q) return ALL_EMOJIS.filter(([e, k]) => e.includes(q) || k.includes(q)).map(([e]) => e)
    return (EMOJI_CATEGORIES.find((c) => c.id === cat) || EMOJI_CATEGORIES[0]).emojis.map(([e]) => e)
  }, [query, cat])

  const pick = (emoji) => {
    onChange(emoji === value ? '' : emoji)
    setOpen(false)
    setQuery('')
  }

  return (
    <div className="emoji-picker">
      <button type="button" className="emoji-trigger" onClick={() => setOpen((o) => !o)} aria-expanded={open}>
        <span className="emoji-trigger-glyph">
          {isEmojiGlyph(value) ? value : <KindIcon kind={kind} size={22} />}
        </span>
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

      {open && (
        <div className="emoji-panel">
          <div className="emoji-search">
            <Search size={15} className="muted" />
            <input
              className="emoji-search-input"
              placeholder="Search emoji…"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              autoFocus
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
          <div className="emoji-grid">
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
      )}
    </div>
  )
}
