// The keyboard shortcuts as data (pure; spec §8 "Keys", D-49, P24): which
// key goes where, the key that opens Search and commands on this device, and
// the list the shortcuts sheet draws. app/keyboard.js fires the keys,
// app/commands.js binds them; this file only names them, so the sheet, the
// palette's hints and the bindings can't drift apart
// (scripts/check-palette.mjs holds them together).
//
//   isApplePlatform(navigator)   ⌘ on a Mac, an iPhone or an iPad; Ctrl elsewhere
//   paletteKeys(apple)           ['⌘', 'K'] | ['Ctrl', 'K']
//   GO_KEYS                      G then a letter: the places
//   TRACKER_KEYS                 on a tracker's page
//   shortcutGroups({ apple })    the sheet: groups of { keys, then?, label }
//   keysSpoken(row)              "G then H", "Command K": what a reader hears
//   SHORTCUT_WORDS               the sheet's words

/** How long the second key of a sequence (G then H) may take, in ms. */
export const SEQUENCE_MS = 1500

/** Is this an Apple device, where the modifier is ⌘ rather than Ctrl? */
export function isApplePlatform(nav = typeof navigator !== 'undefined' ? navigator : null) {
  const platform = String(nav?.userAgentData?.platform || nav?.platform || '')
  if (platform) return /mac|iphone|ipad|ipod/i.test(platform)
  return /macintosh|mac os x|iphone|ipad/i.test(String(nav?.userAgent || ''))
}

/** The keys that open Search and commands, as the hint draws them. */
export function paletteKeys(apple) {
  return apple ? ['⌘', 'K'] : ['Ctrl', 'K']
}

/** G then one of these goes to a place (`place` is a key of the app's place paths). */
export const GO_KEYS = Object.freeze([
  { key: 'h', place: 'home', label: 'Home' },
  { key: 't', place: 'trackers', label: 'Trackers' },
  { key: 'f', place: 'friends', label: 'Friends' },
  { key: 'y', place: 'you', label: 'You' },
  { key: 'c', place: 'checkins', label: 'Check-ins' },
  { key: 'g', place: 'groups', label: 'Groups and challenges' },
  { key: 'n', place: 'notifications', label: 'Notifications' },
  { key: 's', place: 'settings', label: 'Settings' },
])

/** The hint beside a place in the palette: ['G', 'H'], or null for a place with no key. */
export function goKeysFor(place) {
  const k = GO_KEYS.find((g) => g.place === place)
  return k ? ['G', k.key.toUpperCase()] : null
}

/** On a tracker's own page. */
export const TRACKER_KEYS = Object.freeze([
  { key: 'l', id: 'log', label: 'Log it' },
  { key: 'e', id: 'edit', label: 'Its settings' },
  { key: 'h', id: 'history', label: 'Its history' },
])

/**
 * The palette's name and its button's word. Here, with the keys, rather than
 * in utils/palette.js: the shell draws the button, and must not carry the
 * palette's whole model in the app's first file to say one word.
 */
export const PALETTE_NAME = 'Search and commands'
export const PALETTE_BUTTON = 'Search'

export const SHORTCUT_WORDS = Object.freeze({
  title: 'Keyboard shortcuts',
  then: 'then',
  to: 'to',
  off: 'Single-key shortcuts are off on this device. Search and commands still opens.',
  turnOn: 'Turn them on',
  seeAll: 'See every shortcut',
})

const single = (keys, label, extra = {}) => ({ keys, label, single: true, ...extra })

/**
 * The shortcuts sheet: groups in order, each `{ id, label, rows }`, a row
 * `{ keys: ['G', 'H'], then?: true, label, single: boolean }`. `then` marks a
 * sequence (one key, then the next) rather than keys held together; `single`
 * marks the keys the Keyboard shortcuts setting turns off (WCAG 2.1.4).
 */
export function shortcutGroups({ apple = false } = {}) {
  return [
    {
      id: 'anywhere',
      label: 'Anywhere',
      rows: [
        { keys: paletteKeys(apple), label: 'Search and commands', single: false },
        single(['/'], 'Search this page, or everything'),
        single(['N'], 'New tracker'),
        single(['L'], 'Log something'),
        single(['?'], 'Show these shortcuts'),
      ],
    },
    {
      id: 'go',
      label: 'Go to',
      rows: GO_KEYS.map((g) => single(['G', g.key.toUpperCase()], g.label, { then: true })),
    },
    {
      id: 'tracker',
      label: 'On a tracker’s page',
      rows: TRACKER_KEYS.map((t) => single([t.key.toUpperCase()], t.label)),
    },
    {
      id: 'home',
      label: 'On Home',
      rows: [single(['Space'], 'Start the next check-in')],
    },
    {
      id: 'checkin',
      label: 'In a check-in',
      rows: [
        single(['1', '5'], 'Answer a rating', { range: true }),
        { keys: ['←'], label: 'Go back', single: false },
        single(['N'], 'Add a note'),
        single(['L'], 'Save it for later'),
        { keys: ['Esc'], label: 'Leave, keeping your answers', single: false },
      ],
    },
  ]
}

const SPOKEN = { '⌘': 'Command', Ctrl: 'Control', Esc: 'Escape', '←': 'Left arrow', '↑': 'Up arrow', '↓': 'Down arrow', '/': 'Slash', '?': 'Question mark' }

/** A row's keys in words, for a reader (the keys themselves are drawn aria-hidden): "G then H", "Command K", "1 to 5". */
export function keysSpoken(row) {
  const names = (row?.keys || []).map((k) => SPOKEN[k] || k)
  if (row?.range) return names.join(' to ')
  return names.join(row?.then ? ` ${SHORTCUT_WORDS.then} ` : ' ')
}
