// The words and small rules of a tracker's two pickers (D-37): Pick an emoji
// and Pick a colour (screens/shared/EmojiSheet.jsx and ColourSheet.jsx draw
// them). Pure, so check-glyphs asserts them and the iOS exporter reads them.

import { EMOJI_CATEGORIES } from '../constants/emojis.js'
import { customRoles } from './customColor.js'
import { LABEL_IDS } from './labels.js'

/* ---- Pick an emoji ---- */

/** The suggestions the sheet offers before a word is typed. */
export const EMOJI_SUGGESTIONS = 8

/** The words under the search: none found, or more than the grid holds. */
export function searchNote(query, { emojis, total }) {
  const q = String(query || '').trim()
  if (!q) return ''
  if (!total) return `No emoji for “${q}”. Try another word.`
  if (total > emojis.length) return `The first ${emojis.length} of ${total}. Add a word to narrow it.`
  return ''
}

/** The group an emoji is in, or the first. */
export function emojiGroupOf(emoji) {
  return (emoji && EMOJI_CATEGORIES.find((c) => c.emojis.some(([e]) => e === emoji))?.id) || EMOJI_CATEGORIES[0].id
}

/** The heading over the suggestions: "Suggested for Guitar", or "Suggested" with no name. */
export function suggestedHeading(name) {
  const said = String(name || '').trim()
  return said ? `Suggested for ${said}` : 'Suggested'
}

/** The sheet's primary button: "Use 🎸", or "Pick an emoji" while none is chosen. */
export function useEmojiWords(picked) {
  return picked ? `Use ${picked}` : 'Pick an emoji'
}

/* ---- Pick a colour ---- */

/** The seven the app always had, grey last. */
export const PRESET_COLOURS = [...LABEL_IDS.filter((id) => id !== 'grey'), 'grey']

/** What a colour drawn lighter or darker than picked says ('' when it is drawn as picked). */
export function adjustedNote(color) {
  const roles = customRoles(color)
  if (!roles?.nudged) return ''
  return `Drawn a little ${roles.onDark ? 'darker' : 'lighter'}, so the words on it stay readable.`
}

/** What a hex field holding something that isn't one says. */
export const HEX_ERROR = 'Use six letters or digits: 0 to 9 and A to F.'
