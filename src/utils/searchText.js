// What a search over your own lists compares (pure): Search and commands
// (utils/palette.js) and a group's members (utils/groupMembers.js).

/** Lower case, accents folded: "cafe" finds "Café". */
export const fold = (s) =>
  String(s || '')
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')

/** A search's words. */
export function tokensOf(query) {
  return fold(query).trim().split(/\s+/).filter(Boolean)
}

/** The words of a folded text. */
export const wordsOf = (text) => text.split(/[^\p{L}\p{N}]+/u).filter(Boolean)
