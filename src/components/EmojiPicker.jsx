import { useState, useMemo, useEffect } from 'react'
import { createPortal } from 'react-dom'
import { Search, X } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Btn from './grain/Btn.jsx'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import SubstrateIcon from './SubstrateIcon.jsx'
import { EMOJI_CATEGORIES, ALL_EMOJIS, isEmojiGlyph } from '../constants/emojis.js'
import { isTouchDevice } from '../utils/device.js'
import { cx } from '../utils/grain.js'

// Emoji picker for choosing a tracker glyph. Dependency-free: the trigger shows
// the current glyph; tapping it opens a sheet with a searchable, categorized
// grid. `value` is the emoji string (or ''); `onChange(emoji|'')` updates it.
// `substrate` (tolerant `kind` alias) drives the fallback icon when no emoji is
// chosen. `variant='glyph'` renders the tile alone, for inlining beside a field.
//
// GRAIN: flat bordered cells, no radius, no tint — the chosen cell is ink-filled.
// The sheet is PORTALED to document.body because this picker lives inside other
// sheets, whose slide transform would otherwise clip a fixed-position child.
export default function EmojiPicker({ value, onChange, substrate, kind, variant = 'full' }) {
  const [open, setOpen] = useState(false)
  const [query, setQuery] = useState('')
  const [cat, setCat] = useState(EMOJI_CATEGORIES[0].id)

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

  // Escape closes. (The sheet owns focus management and the body-scroll lock.)
  useEffect(() => {
    if (!open) return undefined
    const onKey = (e) => {
      if (e.key === 'Escape') close()
    }
    document.addEventListener('keydown', onKey)
    return () => document.removeEventListener('keydown', onKey)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open])

  const chosen = isEmojiGlyph(value)
  const glyph = chosen ? value : <SubstrateIcon substrate={substrate ?? kind} size={18} />
  const label = chosen ? 'Change emoji' : 'Choose an emoji'

  return (
    <>
      {variant === 'glyph' ? (
        <Btn
          iconOnly
          icon={<span className="g-glyph">{glyph}</span>}
          onClick={() => setOpen(true)}
          ariaLabel={label}
          aria-haspopup="dialog"
          aria-expanded={open}
        />
      ) : (
        <div className="g-inline">
          <Btn icon={<span className="g-glyph">{glyph}</span>} onClick={() => setOpen(true)} aria-haspopup="dialog" aria-expanded={open}>
            {label}
          </Btn>
          {chosen && <Btn variant="quiet" size="sm" icon={<X size={14} />} onClick={() => onChange('')} ariaLabel="Remove emoji" />}
        </div>
      )}

      {createPortal(
        <Sheet open={open} onClose={close} title="Choose an emoji" scrollResetKey={query ? 'q' : cat}>
          <div className="g-search g-bleed">
            <Search size={15} aria-hidden="true" />
            <input
              className="g-search-in"
              placeholder="Search emoji…"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              autoFocus={!isTouchDevice()}
              aria-label="Search emoji"
            />
            {query && <Btn iconOnly variant="quiet" icon={<X size={16} />} ariaLabel="Clear search" onClick={() => setQuery('')} />}
          </div>

          {!query && (
            <ChipStrip>
              {EMOJI_CATEGORIES.map((c) => (
                <Chip key={c.id} selected={cat === c.id} onClick={() => setCat(c.id)} ariaLabel={c.label} title={c.label}>
                  {c.icon}
                </Chip>
              ))}
            </ChipStrip>
          )}

          {results.length === 0 ? (
            <p className="g-lede g-mt-4">No matches</p>
          ) : (
            <div
              className="g-mt-3"
              style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(var(--tap), 1fr))', gap: 'var(--sp-1)' }}
            >
              {results.map((e) => (
                <button
                  key={e}
                  type="button"
                  className={cx('g-btn', e === value && 'g-btn--primary')}
                  style={{ padding: 0, height: 'var(--tap)' }}
                  onClick={() => pick(e)}
                  aria-pressed={e === value}
                >
                  {e}
                </button>
              ))}
            </div>
          )}
        </Sheet>,
        document.body,
      )}
    </>
  )
}
