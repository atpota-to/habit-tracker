import { useState, useMemo, useEffect } from 'react'
import { createPortal } from 'react-dom'
import { Search, X } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Btn from './grain/Btn.jsx'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import SubstrateIcon from './SubstrateIcon.jsx'
import { EMOJI_CATEGORIES, isEmojiGlyph } from '../constants/emojis.js'
import { searchEmojis, suggestEmojis } from '../utils/emojiSearch.js'
import { isTouchDevice } from '../utils/device.js'
import { cx } from '../utils/grain.js'

// Emoji picker for choosing a tracker glyph. Dependency-free: the trigger shows
// the current glyph; tapping it opens a sheet with a searchable, categorized
// grid. `value` is the emoji string (or ''); `onChange(emoji|'')` updates it.
// `substrate` (tolerant `kind` alias) drives the fallback icon when no emoji is
// chosen. `variant='glyph'` renders the tile alone, for inlining beside a field.
// `suggestFrom` is the thing's own words — its name, and its description if it
// has one — which seed the Suggested row (see utils/emojiSearch.js).
//
// THE SHEET IS A FIXED HEIGHT (`fixedHeight`), and that is not cosmetic.
// Sized by its content, it stood at the 88dvh ceiling while a category was
// showing and collapsed to ~200px the moment a search returned two matches, so
// the panel resized under the thumb on every keystroke and the search field
// walked up and down the screen — on iOS, with the keyboard up, right out of
// view. A picker you type into has to hold still: the height is now pinned, the
// search row is sticky at the top of the body, and only the grid under it
// changes.
//
// GRAIN: flat bordered cells, no radius, no tint — the chosen cell is ink-filled.
// The sheet is PORTALED to document.body because this picker lives inside other
// sheets, whose slide transform would otherwise clip a fixed-position child.
export default function EmojiPicker({ value, onChange, substrate, kind, variant = 'full', suggestFrom }) {
  const [open, setOpen] = useState(false)
  const [query, setQuery] = useState('')
  const [cat, setCat] = useState(EMOJI_CATEGORIES[0].id)

  const searching = query.trim().length > 0
  const found = useMemo(() => (searching ? searchEmojis(query) : null), [query, searching])
  // Only while open: deriving suggestions walks the whole emoji set per word,
  // and a form can hold half a dozen of these pickers.
  const suggested = useMemo(() => (open ? suggestEmojis(suggestFrom) : []), [open, suggestFrom])
  const browse = useMemo(
    () => (EMOJI_CATEGORIES.find((c) => c.id === cat) || EMOJI_CATEGORIES[0]).emojis.map(([e]) => e),
    [cat],
  )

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

  const cell = (e) => (
    <button
      key={e}
      type="button"
      className={cx('g-btn', 'g-emoji-cell', e === value && 'g-btn--primary')}
      onClick={() => pick(e)}
      aria-pressed={e === value}
    >
      {e}
    </button>
  )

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
        <Sheet
          open={open}
          onClose={close}
          title="Choose an emoji"
          fixedHeight
          // A new query is a new list, so it starts at the top; browsing keeps
          // its place until you change category.
          scrollResetKey={searching ? `q:${query}` : cat}
          headerActions={
            chosen ? (
              <Btn variant="quiet" size="sm" onClick={() => { onChange(''); close() }}>
                Remove
              </Btn>
            ) : undefined
          }
          // THE SEARCH IS THE FOOTER. It is the one thing you operate in this
          // sheet, and the sheet is 88dvh tall — at the top of one, on a big
          // phone, it is a stretch. The app's own rule: primary data entry
          // lives in the sticky bottom bar, at the thumb. It also lands right
          // above the keyboard it opens (see --kb in grain/Sheet.jsx).
          footer={
            <div className="g-search">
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
          }
        >
          {searching && found.total === 0 && (
            <p className="g-lede g-mt-4">No emoji matches “{query.trim()}”.</p>
          )}

          {/* Suggested shows while browsing AND under a dead search — a sheet
              holding one line of "no matches" is the moment you most want
              something to pick. It hides once real results are on screen. */}
          {(!searching || found.total === 0) && suggested.length > 0 && (
            <>
              <div className="g-label g-mt-4">Suggested</div>
              <div className="g-emoji-grid g-emoji-grid--strip g-scroll-x g-mt-3" role="group" aria-label="Suggested emoji">
                {suggested.map(cell)}
              </div>
            </>
          )}

          {!searching && (
            <>
              <ChipStrip>
                {EMOJI_CATEGORIES.map((c) => (
                  <Chip key={c.id} selected={cat === c.id} onClick={() => setCat(c.id)} ariaLabel={c.label} title={c.label}>
                    {c.icon}
                  </Chip>
                ))}
              </ChipStrip>

              <div className="g-emoji-grid">{browse.map(cell)}</div>
            </>
          )}

          {searching && found.total > 0 && (
            <>
              <div className="g-emoji-grid g-mt-4">{found.emojis.map(cell)}</div>
              {found.total > found.emojis.length && (
                <p className="g-lede g-mt-4">
                  The first {found.emojis.length} of {found.total}. Add a word to narrow it.
                </p>
              )}
            </>
          )}
        </Sheet>,
        document.body,
      )}
    </>
  )
}
