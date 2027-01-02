// Pick an emoji (D-37; no artboard: built from ResponsiveSheet, SearchField,
// Emoji and Button). A tracker's emoji, from every emoji there is:
//
//   <EmojiSheet open={open} onClose={close} value={draft.icon} name={draft.name}
//     onPick={(emoji) => patch({ icon: emoji })} />
//
// The search and the nine groups (a radiogroup) stay put above the grid. With
// nothing typed, the grid is "Suggested for <name>" (what the tracker's name
// asks for first, utils/trackerMark.js#suggestFor) and then the open group;
// typing searches every emoji by its name and keywords, whole words first
// (searchEmojis), and says so when there are none or more than fit. The
// words and the small rules are utils/pickers.js's, where they are checked.
//
// One press takes an emoji and closes the sheet (D-71): what was picked shows
// at once on the page under it, and another press there opens it again. Enter
// in the search takes its first answer. The cells are buttons in one Tab
// stop, the one worn now first: the arrows move through the rows and columns,
// Home and End go to the ends. Each is read by its emoji's own name.
//
// Props
//   open, onClose
//   value     the emoji now held ('' for none)
//   name      the tracker's name, for the suggestions
//   onPick    (emoji) => void
import { memo, useDeferredValue, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { Emoji, ResponsiveSheet, SearchField, useRovingRadio } from '../../ui'
import { EMOJI_CATEGORIES } from '../../constants/emojis.js'
import { SEARCH_LIMIT, searchEmojis } from '../../utils/emojiSearch.js'
import { EMOJI_SUGGESTIONS, emojiGroupOf, searchNote, suggestedHeading } from '../../utils/pickers.js'
import { suggestFor } from '../../utils/trackerMark.js'
import { isTouchDevice } from '../../utils/device.js'
import s from './EmojiSheet.module.css'

// One emoji. There are hundreds, so an arrow or a letter draws only the ones it
// changes: each keeps its words and `on`, the sheet's one set of handlers.
const Cell = memo(function Cell({ emoji, i, worn, tabStop, on }) {
  return (
    <button
      ref={(el) => on.hold(i, el)}
      type="button"
      aria-pressed={worn}
      tabIndex={tabStop ? 0 : -1}
      className={s.cell}
      onClick={() => on.use(emoji)}
      onFocus={() => on.focus(i)}
      onKeyDown={(e) => on.keyDown(e, i)}
    >
      <Emoji size={26} spoken>
        {emoji}
      </Emoji>
    </button>
  )
})

export default function EmojiSheet({ open, onClose, value = '', name = '', onPick }) {
  const searchRef = useRef(null)
  const cells = useRef([])
  const drawn = useRef(null)
  const [on] = useState(() => ({
    hold: (i, el) => {
      cells.current[i] = el
    },
    focus: (i) => setAt(i),
    use: (emoji) => drawn.current.use(emoji),
    keyDown: (e, i) => drawn.current.onKeyDown(e, i),
  }))
  const [query, setQuery] = useState('')
  const [group, setGroup] = useState(() => emojiGroupOf(value))
  // The cell the arrows have moved to; null until one has focus.
  const [at, setAt] = useState(null)

  // Each opening starts from what the tracker holds now.
  useEffect(() => {
    if (!open) return
    setQuery('')
    setGroup(emojiGroupOf(value))
    // `value` is read as the sheet opens, not followed while it is up.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open])

  // What the grid is drawn for: the letter shows in the field first, and its
  // answers as soon as they are drawn. None typed is none at once, so a sheet
  // opened again never shows the last search.
  const typed = useDeferredValue(query)
  const shown = query.trim() ? typed : ''
  const searching = shown.trim().length > 0
  const found = useMemo(() => searchEmojis(shown, SEARCH_LIMIT), [shown])
  const suggested = useMemo(() => (searching ? [] : suggestFor(name, EMOJI_SUGGESTIONS)), [searching, name])
  const inGroup = useMemo(() => (EMOJI_CATEGORIES.find((c) => c.id === group) || EMOJI_CATEGORIES[0]).emojis.map(([e]) => e), [group])
  const groupLabel = (EMOJI_CATEGORIES.find((c) => c.id === group) || EMOJI_CATEGORIES[0]).label
  const note = searchNote(shown, found)
  const groupProps = useRovingRadio({
    count: EMOJI_CATEGORIES.length,
    selectedIndex: EMOJI_CATEGORIES.findIndex((c) => c.id === group),
    onSelect: (i) => setGroup(EMOJI_CATEGORIES[i].id),
  })

  // One list in reading order, so the arrows walk the suggestions into the group.
  const list = searching ? found.emojis : [...suggested, ...inGroup]
  const wornAt = list.indexOf(value)
  const tabStop = at !== null && at < list.length ? at : Math.max(0, wornAt)
  // Another grid is another place to start from.
  useEffect(() => setAt(null), [open, shown, group])

  // The cells in the row of `from`, to step a row up or down by.
  const columns = (from) => {
    const top = cells.current[from]?.offsetTop
    let n = 0
    for (let i = from; i >= 0 && cells.current[i]?.offsetTop === top; i--) n++
    for (let i = from + 1; i < list.length && cells.current[i]?.offsetTop === top; i++) n++
    return Math.max(1, n)
  }
  const onKeyDown = (e, i) => {
    const step = { ArrowRight: 1, ArrowLeft: -1, ArrowDown: columns(i), ArrowUp: -columns(i) }[e.key]
    let next = null
    if (step) next = i + step
    else if (e.key === 'Home') next = 0
    else if (e.key === 'End') next = list.length - 1
    if (next === null) return
    e.preventDefault()
    if (next < 0 || next >= list.length) return
    cells.current[next]?.focus()
  }

  const cell = (emoji, i) => (
    <Cell key={`${i}:${emoji}`} emoji={emoji} i={i} worn={i === wornAt} tabStop={i === tabStop} on={on} />
  )

  function use(emoji) {
    onPick?.(emoji)
    onClose?.()
  }

  // The cells' handlers, as of the grid that is on screen.
  useLayoutEffect(() => {
    drawn.current = { use, onKeyDown }
  })

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Pick an emoji"
      // On a touch device the keyboard would cover the grid before a look at it.
      initialFocus={isTouchDevice() ? undefined : searchRef}
      toolbar={
        <div className={s.tools}>
          <SearchField
            ref={searchRef}
            label="Search every emoji"
            placeholder="Search every emoji"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            onClear={() => setQuery('')}
            // Enter on a search takes its first answer.
            onKeyDown={(e) => {
              if (e.key !== 'Enter') return
              e.preventDefault()
              if (!query.trim()) return
              // The field's own text, which the grid may be a moment behind.
              const { emojis } = shown === query ? found : searchEmojis(query, SEARCH_LIMIT)
              if (emojis.length) use(emojis[0])
            }}
            autoComplete="off"
            enterKeyHint="search"
          />
          {!searching && (
            <div className={s.groups} role="radiogroup" aria-label="Group">
              {EMOJI_CATEGORIES.map((c, i) => (
                <button
                  key={c.id}
                  type="button"
                  role="radio"
                  aria-checked={c.id === group}
                  aria-label={c.label}
                  title={c.label}
                  className={s.group}
                  onClick={() => setGroup(c.id)}
                  {...groupProps(i)}
                >
                  <Emoji size={20}>{c.icon}</Emoji>
                </button>
              ))}
            </div>
          )}
        </div>
      }
    >
      <div className={s.body}>
        <p className={s.note} role="status">
          {note}
        </p>
        <div role="group" aria-label="Emoji" className={s.sections}>
          {!searching && suggested.length > 0 && (
            <section className={s.section}>
              <h3 className={s.heading}>{suggestedHeading(name)}</h3>
              <div className={s.grid}>{suggested.map((e, i) => cell(e, i))}</div>
            </section>
          )}
          {!searching && (
            <section className={s.section}>
              <h3 className={s.heading}>{groupLabel}</h3>
              <div className={s.grid}>{inGroup.map((e, i) => cell(e, suggested.length + i))}</div>
            </section>
          )}
          {searching && found.emojis.length > 0 && <div className={s.grid}>{found.emojis.map((e, i) => cell(e, i))}</div>}
        </div>
      </div>
    </ResponsiveSheet>
  )
}
