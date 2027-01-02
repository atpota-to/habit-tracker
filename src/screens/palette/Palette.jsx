// Search and commands (D-49, P24; no artboard: built from ResponsiveSheet,
// SearchField, RowIcon and Kbd; spec §6 "Search and commands", §8 "Keys").
// One field over one list: your trackers and what logging each is, your
// areas, boards, check-ins, challenges and groups, the places, what can be
// made, and a few actions. Opened with ⌘K or Ctrl K from anywhere in the
// signed-in app, with / on a page that has no search of its own, and from
// the sidebar's Search (app/Shell.jsx, app/overlays.js#openPalette).
//
// A combobox that owns a listbox (the field keeps focus; ↑ and ↓ move the
// active option, Enter runs it, Esc and the same chord close). What it
// lists and how a search ranks it is utils/palette.js (pure); what an item
// does is app/commands.js#runCommand. A dialog from 1000px, pinned near the
// top so the field never moves as the list changes; a bottom sheet under it.
//
// People are searched only when asked (a search that begins with @, or the
// "Find … on Bluesky" row that makes it one): nothing typed to find a
// tracker leaves the device.
import { useEffect, useId, useRef, useState } from 'react'
import { Avatar, IconButton, Icons, Kbd, NAV_ICONS, ResponsiveSheet, RowIcon, SearchField } from '../../ui'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { usePalette } from '../../hooks/usePalette.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useCheckinDevice } from '../../state/checkinDevice.js'
import { chordName } from '../../app/keyboard.js'
import { runCommand } from '../../app/commands.js'
import { PALETTE_WORDS, emptyWords, moveIndex, onlyTheOffer } from '../../utils/palette.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { isApplePlatform, paletteKeys } from '../../utils/shortcuts.js'
import s from './Palette.module.css'

/** An item's mark: a tracker's emoji on its colour, a place's icon, a line icon, or a face. */
function Glyph({ glyph }) {
  if (glyph?.tracker) return <RowIcon size={32} color={colorIdOf(glyph.tracker)} icon={<TrackerGlyph tracker={glyph.tracker} size={18} />} />
  if (glyph?.person) return <Avatar name={glyph.person.displayName || glyph.person.handle} src={glyph.person.avatar || undefined} size={32} />
  const Nav = glyph?.nav ? NAV_ICONS[glyph.nav] : null
  const Icon = Nav ? null : Icons[glyph?.icon] || Icons.arrowRight
  return <RowIcon size={32} tone="neutral" icon={Nav ? <Nav size={18} /> : <Icon size={18} />} />
}

export default function Palette({ open, onClose, initialQuery = '' }) {
  const [query, setQuery] = useState(initialQuery)
  const { groups, options, status, retry } = usePalette(query)
  const { keyboardShortcuts } = useCheckinDevice()
  const isMobile = useIsMobile()
  const [active, setActive] = useState(0)
  const field = useRef(null)
  const uid = useId()
  const titleId = `${uid}-title`
  const listId = `${uid}-list`
  const optId = (i) => `${uid}-opt-${i}`
  const [apple] = useState(() => isApplePlatform())
  // The foot says what the keys do, so a touch-only device has none: the
  // same test base.css hides key hints by, asked here so the sheet draws no
  // empty foot (a tablet held wide).
  const [touchOnly] = useState(() => {
    try {
      return typeof window !== 'undefined' && !!window.matchMedia?.('(hover: none) and (pointer: coarse)').matches
    } catch {
      return false
    }
  })

  // The first option is the one Enter runs, whenever the list is another list.
  const key = options.map((o) => o.id).join('\n')
  const [seen, setSeen] = useState(key)
  if (seen !== key) {
    setSeen(key)
    setActive(0)
  }
  const at = options.length ? Math.min(active, options.length - 1) : -1

  useEffect(() => {
    if (at < 0) return
    document.getElementById(optId(at))?.scrollIntoView({ block: 'nearest' })
    // optId only reads the stable id.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [at, key])

  function run(item) {
    if (!item) return
    // "Find … on Bluesky": the same words become a search for people, here.
    if (item.run?.people) {
      setQuery(`@${item.run.people}`)
      field.current?.focus()
      return
    }
    onClose?.()
    runCommand(item.run)
  }

  function onKeyDown(e) {
    if (e.nativeEvent?.isComposing) return
    // The chord that opened it closes it.
    if (chordName(e.nativeEvent) === 'Mod+k') {
      e.preventDefault()
      onClose?.()
      return
    }
    if (e.altKey || e.ctrlKey || e.metaKey) return
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault()
      setActive(moveIndex(at, e.key === 'ArrowDown' ? 1 : -1, options.length))
    } else if (e.key === 'PageDown' || e.key === 'PageUp') {
      e.preventDefault()
      setActive(moveIndex(at, e.key === 'PageDown' ? 'last' : 'first', options.length))
    } else if (e.key === 'Enter') {
      e.preventDefault()
      run(options[at])
    }
  }

  const listed = groups.filter((g) => g.items?.length)
  const notes = groups.filter((g) => !g.items?.length && g.note)
  // Nothing of yours: said in the list's place, or above the offer to look for people.
  const nothing = (!!query.trim() && !listed.length && !notes.length) || onlyTheOffer(groups, query)
  let index = -1

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      showClose={false}
      labelledBy={titleId}
      initialFocus={field}
      className={s.palette}
      toolbar={
        <div className={s.top}>
          <h2 id={titleId} className="sr">
            {PALETTE_WORDS.title}
          </h2>
          <SearchField
            ref={field}
            className={s.field}
            label={PALETTE_WORDS.title}
            placeholder={PALETTE_WORDS.placeholder}
            // The one sheet that opens on its field on a touch device too
            // (utils/mobileAutofocus.js): it is pinned to the top from
            // 1000px, clear of the keyboard, and under that a key opens it.
            data-tap-focus=""
            role="combobox"
            aria-autocomplete="list"
            aria-expanded={options.length > 0}
            aria-controls={listId}
            aria-activedescendant={at >= 0 ? optId(at) : undefined}
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            onClear={() => setQuery('')}
            onKeyDown={onKeyDown}
          />
          <IconButton className={s.close} label={PALETTE_WORDS.close} icon={<Icons.close size={18} />} onClick={() => onClose?.()} />
        </div>
      }
      // What the keys do: a desktop's foot (a sheet on a phone has none).
      footer={
        isMobile || touchOnly ? undefined : (
        <div className={s.hints} data-kbd="">
          <span className={s.hint}>
            <Kbd>↑</Kbd>
            <Kbd>↓</Kbd>
            {PALETTE_WORDS.hints.move}
          </span>
          <span className={s.hint}>
            <Kbd>Enter</Kbd>
            {PALETTE_WORDS.hints.open}
          </span>
          <span className={s.hint}>
            <Kbd>Esc</Kbd>
            {PALETTE_WORDS.hints.close}
          </span>
          <span className={s.hint} data-end="">
            {paletteKeys(apple).map((k) => (
              <Kbd key={k}>{k}</Kbd>
            ))}
          </span>
        </div>
        )
      }
    >
      <div className={s.results}>
        {nothing && <p className={s.note}>{emptyWords(query)}</p>}
        {listed.length > 0 && (
          <div id={listId} role="listbox" aria-labelledby={titleId} className={s.list}>
            {listed.map((g) => {
              const headId = `${uid}-g-${g.id}`
              return (
                <div key={g.id} role="group" aria-labelledby={headId} className={s.group}>
                  <div id={headId} className={s.heading}>
                    {g.label}
                  </div>
                  {g.items.map((item) => {
                    index += 1
                    const i = index
                    const on = i === at
                    return (
                      <div
                        key={item.id}
                        id={optId(i)}
                        role="option"
                        aria-selected={on}
                        className={s.option}
                        data-active={on || undefined}
                        // Keep focus in the field; the press runs the item.
                        onMouseDown={(e) => e.preventDefault()}
                        onMouseMove={() => i !== at && setActive(i)}
                        onClick={() => run(item)}
                      >
                        <Glyph glyph={item.glyph} />
                        <span className={s.words}>
                          <span className={s.title}>{item.title}</span>
                          {item.subtitle && <span className={s.sub}>{item.subtitle}</span>}
                        </span>
                        {item.keys && keyboardShortcuts && (
                          <span className={s.keys}>
                            {item.keys.map((k, n) => (
                              // By place: G then G is the same key twice.
                              <Kbd key={n}>{k}</Kbd>
                            ))}
                          </span>
                        )}
                      </div>
                    )
                  })}
                </div>
              )
            })}
          </div>
        )}
        {notes.map((g) => (
          <div key={g.id} className={s.group}>
            <div className={s.heading}>{g.label}</div>
            <p className={s.note}>
              {g.note}
              {g.retry && (
                <>
                  {' '}
                  <button type="button" className={s.retry} onClick={() => retry()}>
                    {PALETTE_WORDS.retry}
                  </button>
                </>
              )}
            </p>
          </div>
        ))}
      </div>
      <span role="status" className="sr">
        {status}
      </span>
    </ResponsiveSheet>
  )
}
