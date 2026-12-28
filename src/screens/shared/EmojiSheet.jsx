// Pick an emoji (D-36; no artboard: built from ResponsiveSheet, SearchField,
// Emoji and Button). A tracker's emoji, from every emoji there is:
//
//   <EmojiSheet open={open} onClose={close} value={draft.icon} name={draft.name}
//     onPick={(emoji) => patch({ icon: emoji })} />
//
// The search and the nine groups (a radiogroup) stay put above the grid. With nothing
// typed, the grid is "Suggested for <name>" (the words of the tracker's name,
// utils/emojiSearch.js#suggestEmojis) and then the open group; typing
// searches every emoji by its name and keywords, whole words first
// (searchEmojis), and says so when there are none or more than fit.
//
// A press chooses; "Use 🎸" (or Enter, or a double click) takes it and
// closes. Enter in the search chooses its first answer first. The cells are
// one radiogroup: Tab reaches the chosen one, the arrows move through the
// rows and columns, Home and End go to the ends. Each cell is read by its
// emoji's own name.
//
// Props
//   open, onClose
//   value     the emoji now held ('' for none)
//   name      the tracker's name, for the suggestions
//   onPick    (emoji) => void
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Button, Emoji, ResponsiveSheet, SearchField, useRovingRadio } from '../../ui'
import { EMOJI_CATEGORIES } from '../../constants/emojis.js'
import { SEARCH_LIMIT, searchEmojis, suggestEmojis } from '../../utils/emojiSearch.js'
import { isTouchDevice } from '../../utils/device.js'
import s from './EmojiSheet.module.css'

const SUGGESTIONS = 8

/** The words under the search: none found, or more than the grid holds. */
export function searchNote(query, { emojis, total }) {
  const q = String(query || '').trim()
  if (!q) return ''
  if (!total) return `No emoji for “${q}”. Try another word.`
  if (total > emojis.length) return `The first ${emojis.length} of ${total}. Add a word to narrow it.`
  return ''
}

/** The group an emoji is in, or the first. */
const groupOf = (emoji) => (emoji && EMOJI_CATEGORIES.find((c) => c.emojis.some(([e]) => e === emoji))?.id) || EMOJI_CATEGORIES[0].id

export default function EmojiSheet({ open, onClose, value = '', name = '', onPick }) {
  const formId = useId()
  const searchRef = useRef(null)
  const cells = useRef([])
  const [query, setQuery] = useState('')
  const [group, setGroup] = useState(() => groupOf(value))
  const [picked, setPicked] = useState(value)

  // Each opening starts from what the tracker holds now.
  useEffect(() => {
    if (!open) return
    setQuery('')
    setPicked(value)
    setGroup(groupOf(value))
    // `value` is read as the sheet opens, not followed while it is up.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open])

  const searching = query.trim().length > 0
  const found = useMemo(() => searchEmojis(query, SEARCH_LIMIT), [query])
  const suggested = useMemo(() => (searching ? [] : suggestEmojis(name, SUGGESTIONS)), [searching, name])
  const inGroup = useMemo(() => (EMOJI_CATEGORIES.find((c) => c.id === group) || EMOJI_CATEGORIES[0]).emojis.map(([e]) => e), [group])
  const groupLabel = (EMOJI_CATEGORIES.find((c) => c.id === group) || EMOJI_CATEGORIES[0]).label
  const note = searchNote(query, found)
  const groupProps = useRovingRadio({
    count: EMOJI_CATEGORIES.length,
    selectedIndex: EMOJI_CATEGORIES.findIndex((c) => c.id === group),
    onSelect: (i) => setGroup(EMOJI_CATEGORIES[i].id),
  })

  // One list in reading order, so the arrows walk the suggestions into the group.
  const list = searching ? found.emojis : [...suggested, ...inGroup]
  const pickedAt = list.indexOf(picked)
  const tabStop = pickedAt >= 0 ? pickedAt : 0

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
    setPicked(list[next])
  }

  const cell = (emoji, i) => (
    <button
      key={`${i}:${emoji}`}
      ref={(el) => {
        cells.current[i] = el
      }}
      type="button"
      role="radio"
      aria-checked={emoji === picked && i === pickedAt}
      tabIndex={i === tabStop ? 0 : -1}
      className={s.cell}
      onClick={() => setPicked(emoji)}
      onDoubleClick={() => use(emoji)}
      onKeyDown={(e) => onKeyDown(e, i)}
    >
      <Emoji size={26} spoken>
        {emoji}
      </Emoji>
    </button>
  )

  function use(emoji = picked) {
    if (!emoji) return
    onPick?.(emoji)
    onClose?.()
  }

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
            // Enter on a search takes its first answer; Enter again uses it
            // (the field sits above the form, so it submits nothing itself).
            onKeyDown={(e) => {
              if (e.key !== 'Enter') return
              e.preventDefault()
              if (!searching) return
              if (found.emojis.includes(picked)) use()
              else if (found.emojis.length) setPicked(found.emojis[0])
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
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button type="submit" form={formId} full disabled={!picked}>
            {picked ? `Use ${picked}` : 'Pick an emoji'}
          </Button>
        </>
      }
    >
      <form
        id={formId}
        className={s.form}
        onSubmit={(e) => {
          e.preventDefault()
          use()
        }}
      >
        <p className={s.note} role="status">
          {note}
        </p>
        <div role="radiogroup" aria-label="Emoji" className={s.sections}>
          {!searching && suggested.length > 0 && (
            <section className={s.section}>
              <h3 className={s.heading}>{name.trim() ? `Suggested for ${name.trim()}` : 'Suggested'}</h3>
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
      </form>
    </ResponsiveSheet>
  )
}
