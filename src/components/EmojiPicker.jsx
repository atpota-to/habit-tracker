import { useState, useMemo, useCallback } from 'react'
import Row from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import { TextInput } from './mt/Field.jsx'
import { cx } from './mt/cx.js'
import useEscapeClose from './settings/useEscapeClose.js'
import { EMOJI_CATEGORIES, isEmojiGlyph } from '../constants/emojis.js'
import { searchEmojis, suggestEmojis } from '../utils/emojiSearch.js'
import { isTouchDevice } from '../utils/device.js'

/**
 * EmojiPicker — a track's glyph, chosen IN PLACE.
 *
 * MULTITRACK bans emoji as UI (§J): a tracker's `icon` still exists in the
 * data and renders in the solo head at 14px, nowhere else. This is the one
 * place it is EDITED, so the picker shows the characters themselves — a search
 * line and a flush grid of character buttons, and no category chrome: the
 * chips were navigation doing a search's job. It opens as a block right under
 * its trigger (the Emoji row in Settings, the glyph square in a form), never
 * as an overlay; Escape or Close folds it away, and a pick closes it.
 *
 * `variant` picks the trigger:
 *   'row'   the settings row — "Emoji · 🏃 · Change" (Settings.dc.html)
 *   'glyph' a bare 44px square holding the glyph, for a line of controls
 *   'full'  the square plus the words, for a form
 *
 * @param {string} value            the chosen emoji, or ''
 * @param {Function} onChange       (emoji|'') => void
 * @param {string} [substrate]      (alias `kind`) what the track is, for the fallback word
 * @param {'row'|'glyph'|'full'} [variant='full']
 * @param {string} [suggestFrom]    the thing's own words, seeding "Suggested"
 */
export default function EmojiPicker({ value, onChange, substrate, kind, variant = 'full', suggestFrom }) {
  const [open, setOpen] = useState(false)
  const [query, setQuery] = useState('')

  const close = useCallback(() => {
    setOpen(false)
    setQuery('')
  }, [])
  useEscapeClose(open, close)

  const searching = query.trim().length > 0
  const found = useMemo(() => (searching ? searchEmojis(query) : null), [query, searching])
  // Only while open: deriving suggestions walks the whole emoji set per word,
  // and a form can hold half a dozen of these pickers.
  const suggested = useMemo(() => (open ? suggestEmojis(suggestFrom) : []), [open, suggestFrom])
  const browse = useMemo(() => EMOJI_CATEGORIES.flatMap((c) => c.emojis.map(([e]) => e)), [])

  const pick = (emoji) => {
    onChange(emoji === value ? '' : emoji)
    close()
  }

  const chosen = isEmojiGlyph(value)
  const label = chosen ? 'Change the emoji' : 'Choose an emoji'

  const cell = (e) => (
    <button
      key={e}
      type="button"
      className={cx('mt-emoji', e === value && 'mt-emoji--on')}
      onClick={() => pick(e)}
      aria-pressed={e === value}
      aria-label={e}
    >
      {e}
    </button>
  )

  const grid = (list, name) => (
    <div className="mt-emoji-grid" role="group" aria-label={name}>
      {list.map(cell)}
    </div>
  )

  const panel = open ? (
    <div className="mt-emoji-panel" role="group" aria-label="Emoji">
      <div className="mt-emoji-search">
        <div className="mt-emoji-panel-head">
          <TextInput
            value={query}
            onChange={setQuery}
            label="Search emoji"
            placeholder="Search emoji"
            autoFocus={!isTouchDevice()}
          />
          {chosen ? (
            <button
              type="button"
              className="mt-btn--text"
              onClick={() => {
                onChange('')
                close()
              }}
            >
              Remove
            </button>
          ) : null}
          <button type="button" className="mt-btn--text" onClick={close}>
            Close
          </button>
        </div>
      </div>

      {searching && found.total === 0 ? (
        <p className="mt-copy mt-dim mt-mt-3">No emoji matches “{query.trim()}”.</p>
      ) : null}

      {(!searching || found.total === 0) && suggested.length > 0 ? (
        <>
          <div className="mt-caps--s mt-mt-3">Suggested</div>
          {grid(suggested, 'Suggested emoji')}
        </>
      ) : null}

      {searching && found.total > 0 ? (
        <>
          {grid(found.emojis, 'Search results')}
          {found.total > found.emojis.length ? (
            <p className="mt-copy mt-dim mt-mt-3">
              The first {found.emojis.length} of {found.total}. Add a word to narrow it.
            </p>
          ) : null}
        </>
      ) : null}

      {!searching ? (
        <>
          <div className="mt-caps--s mt-mt-3">All</div>
          {grid(browse, 'All emoji')}
        </>
      ) : null}
    </div>
  ) : null

  if (variant === 'row') {
    return (
      <>
        <Row
          k="Emoji"
          v={chosen ? <span className="mt-emoji-read">{value}</span> : 'None'}
          t={open ? 'Close' : 'Change'}
          onClick={() => (open ? close() : setOpen(true))}
          ariaLabel={label}
          aria-expanded={open}
        />
        {panel}
      </>
    )
  }

  const face = chosen ? value : (substrate ?? kind ?? 'Track').slice(0, 1).toUpperCase()

  return (
    <>
      {variant === 'glyph' ? (
        <button
          type="button"
          className="mt-emoji mt-emoji--trigger"
          onClick={() => (open ? close() : setOpen(true))}
          aria-label={label}
          aria-expanded={open}
        >
          {face}
        </button>
      ) : (
        <div className="mt-flex mt-gap-2 mt-center">
          <button
            type="button"
            className="mt-emoji mt-emoji--trigger"
            onClick={() => (open ? close() : setOpen(true))}
            aria-label={label}
            aria-expanded={open}
          >
            {face}
          </button>
          <Btn variant="text" onClick={() => (open ? close() : setOpen(true))}>
            {label}
          </Btn>
          {chosen ? (
            <Btn variant="text" onClick={() => onChange('')} ariaLabel="Remove the emoji">
              Remove
            </Btn>
          ) : null}
        </div>
      )}
      {panel}
    </>
  )
}
