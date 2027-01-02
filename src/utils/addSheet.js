// The sheet behind the tab bar's plus (pure; D-76, spec §6 "The plus", §10.88;
// no artboard): your trackers as tiles, what a press on each does, the order
// they come in, the words a log is confirmed with, what its Undo takes back,
// and what can be started from it.
//
//   addTiles({ trackers, entriesByTracker, config, running, now, order })
//                            the tiles, in the order they are drawn
//   shownTiles(tiles, more)  the ones there is room for, before More
//   loggedWords(tile, ...)   "Added 1 to Water, 6 glasses today", "Stretch done"
//   undoFor(tile, ...)       what Undo writes
//   startItems({ groups, own })
//                            Tracker, Challenge, Group or Circle, Invite,
//                            Feedback: a word to draw and the whole name
//
// A press does what the tracker's own button does in a row (utils/oneTap.js),
// so the same tracker never does one thing on Home and another here: a count
// goes up by its step and a yes or no is done, at once; a clock starts or
// stops; anything that needs a figure or words opens its sheet; a game opens
// its page. One difference: a yes or no already done opens its sheet. In a row
// the button shows it is done and a press takes that back; here it would undo
// a log nobody was looking at.
import { substrateOf } from '../constants/kinds.js'
import { dayKey } from './dates.js'
import { formatNum } from './format.js'
import { newGroupLabel, newGroupWord } from './groupKind.js'
import { inCheckinOrder } from './homeModel.js'
import { yearlyLibraryOf } from './library.js'
import { oneTapFor, sheetWord } from './oneTap.js'
import { fromStored } from './scale.js'
import { numberSavedWords } from './trackerPageLog.js'

/** Two rows of four on a phone. */
export const TILE_ROOM = 8

export const ADD_WORDS = Object.freeze({
  // The button in the tab bar (app/Shell.jsx has its own copy, so the shell
  // doesn't load this).
  open: 'Log or start something',
  title: 'Log something',
  start: 'Start something',
  // The last tile: every tracker, and another day, through the log sheet.
  more: 'More',
  moreLabel: 'More trackers, or another day',
  undo: 'Undo',
})

/**
 * One tracker's tile, or null for one that takes nothing by hand here: a
 * project (its steps are ticked on its page), one another app fills in, an
 * archived one, one past the free limit.
 *
 *   press   'step' | 'done' (both log at once), 'start' | 'stop' (its clock),
 *           'sheet' (the log sheet), 'library' (a book, a film or a brew), 'open'
 *   mark    what the tile's corner says a press does at once: { text: '+1' },
 *           { icon: 'ring' | 'play' | 'stop' }, { icon: 'check' } for one
 *           logged today that a press only opens, or null
 *   label   the button's whole name; it always holds the tracker's name
 *   settled logged today and not the kind you press again: it comes last
 */
function tileFor(tracker, entries, running, key) {
  if (substrateOf(tracker) === 'project') return null
  const tap = oneTapFor(tracker, entries, running)
  if (!tap) return null
  const name = tracker.value?.name || 'Untitled'
  const logged = entries.some((e) => e?.value?.date === key)
  const tile = { uri: tracker.uri, name, press: tap.action, step: tap.step, mark: null, label: tap.ariaLabel, settled: false }
  switch (tap.action) {
    case 'step':
      return { ...tile, mark: { text: tap.label } }
    case 'start':
      return { ...tile, mark: { icon: 'play' } }
    case 'stop':
      return { ...tile, mark: { icon: 'stop' } }
    case 'toggle':
      return tap.done
        ? { ...tile, press: 'sheet', mark: { icon: 'check' }, label: `${name}, done today`, settled: true }
        : { ...tile, press: 'done', mark: { icon: 'ring' }, label: `Mark ${name} done` }
    case 'library':
      // Coffee is a count: you log another (D-82).
      if (!yearlyLibraryOf(tracker)) return tile
      break
    case 'sheet':
      tile.label = sheetWord(tracker).ariaLabel
  }
  return logged ? { ...tile, mark: { icon: 'check' }, label: `${tile.label}, logged today`, settled: true } : tile
}

/**
 * Every tracker's tile. They come in your check-ins' order, then the order you
 * made them, as Home lists them, and the ones that are settled for today go
 * last. A count and a clock are never settled: you press them again, so they
 * stay where your thumb knows them.
 *
 * `order` (the uris as first drawn) keeps the tiles where they are while the
 * sheet is up, so a log never moves one under a finger; a tracker that came
 * since goes after them.
 */
export function addTiles({ trackers = [], entriesByTracker = {}, config = null, running = null, now = new Date(), order = null } = {}) {
  const key = dayKey(now)
  const tiles = inCheckinOrder(trackers, config)
    .map((t) => tileFor(t, entriesByTracker?.[t.uri] || [], running, key))
    .filter(Boolean)
  if (order?.length) {
    const at = new Map(order.map((uri, i) => [uri, i]))
    const place = (t) => at.get(t.uri) ?? order.length
    return tiles.sort((a, b) => place(a) - place(b))
  }
  return [...tiles.filter((t) => !t.settled), ...tiles.filter((t) => t.settled)]
}

/** The tiles drawn: two rows, the last place More's where there is a More. */
export const shownTiles = (tiles, more) => tiles.slice(0, more ? TILE_ROOM - 1 : TILE_ROOM)

/** Does a press on the tile log something there and then? */
export const logsAtOnce = (tile) => tile?.press === 'step' || tile?.press === 'done'

/** Does a press on the tile open a sheet over the page? */
export const opensSheet = (tile) => tile?.press === 'sheet' || tile?.press === 'library'

/**
 * What a log at once says: "Stretch done", and for a count what it added and
 * where the day stands, since the page behind may not show it: "Added 1 to
 * Water, 6 glasses today". A unit is its owner's word, kept as they typed it,
 * so beside a 1 it is left out rather than read "1 glasses". `total` is the
 * day's figure as stored; null where the page shows it beside the button that
 * was pressed (a count's own plus): "Added 1 to Water".
 */
export function loggedWords(tile, tracker, total) {
  const name = tile.name
  if (tile.press === 'done') return numberSavedWords('yesno', '', name, { yes: true })
  const scale = tracker?.value?.scale || 0
  const added = `Added ${formatNum(fromStored(tile.step || 1, scale))} to ${name}`
  if (total == null) return added
  const day = fromStored(Number(total) || 0, scale)
  const unit = day === 1 ? '' : tracker?.value?.unit
  return `${added}, ${formatNum(day)}${unit ? ` ${unit}` : ''} today`
}

/**
 * What Undo writes, so the day reads as it did: { action: 'clear' } where
 * nothing had been logged, { action: 'set', value } for a yes or no that said
 * no, { action: 'step', step } for a count, which takes back its own step and
 * leaves whatever was added since. null when there is nothing left to take
 * back. `before` is the day's stored figure before the press (null for none),
 * `now` the one it has at the Undo.
 */
export function undoFor(tile, { before = null, now = null } = {}) {
  if (now == null) return null
  if (tile.press === 'done') return before == null ? { action: 'clear' } : { action: 'set', value: before }
  if (tile.press !== 'step') return null
  const left = now - (tile.step || 1)
  return before == null && left <= 0 ? { action: 'clear' } : { action: 'step', step: -(tile.step || 1) }
}

/**
 * What can be started from the sheet. A circle only where this account's host
 * can hold one (`groups`), a group beside it where one can be started (`own`),
 * as Groups and Search and commands offer them. A tracker is first and drawn
 * across the whole row; the rest share the one under it.
 *
 *   word    what the button shows, one word under "Start something"
 *   label   its whole name, as it is called everywhere else; it always holds
 *           the word (WCAG 2.5.3)
 */
export function startItems({ groups = false, own = false } = {}) {
  return [
    { id: 'tracker', word: 'Tracker', label: 'New tracker', icon: 'plus' },
    { id: 'challenge', word: 'Challenge', label: 'New challenge', icon: 'flag' },
    groups && { id: 'group', word: newGroupWord(own), label: newGroupLabel(own), icon: 'people' },
    { id: 'invite', word: 'Invite', label: 'Invite friends', icon: 'invite' },
    { id: 'feedback', word: 'Feedback', label: 'Send feedback', icon: 'bubble' },
  ].filter(Boolean)
}
