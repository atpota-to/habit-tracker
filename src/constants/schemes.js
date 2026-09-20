// The twelve colour-scheme ids, PRESERVED (docs/multitrack.md §L) because they
// are in the `preferences` lexicon and in the premium-unlock ladder. Multitrack
// has one paper and one ink, so a scheme no longer changes anything visible:
// `data-color-scheme` is still written to the root for the enum's sake, but no
// stylesheet keys off it and the Settings row says as much. Do not delete an id.
//
// A scheme with an `unlockLevel` is a PROGRESSION reward: it only appears in the
// picker once the user reaches that level (see utils/leveling.js). The free
// schemes (no unlockLevel) are always available — leveling only ever ADDS
// options, it never takes away a scheme someone was already using.

// The labels are history — each once named an Observatory atmosphere. They are
// kept so a stored preference still reads back with the name it was chosen by.
export const COLOR_SCHEMES = [
  { id: 'sky', label: 'Sky' },
  { id: 'indigo', label: 'Starlight' },
  { id: 'violet', label: 'Twilight' },
  { id: 'ocean', label: 'Moontide' },
  { id: 'emerald', label: 'Verdant' },
  { id: 'rose', label: 'Afterglow' },
  { id: 'amber', label: 'Ember' },
  { id: 'slate', label: 'Mist' },
  // Unlockable atmospheres (earned by leveling up).
  { id: 'sunset', label: 'Horizon', unlockLevel: 3 },
  { id: 'nebula', label: 'Nebula', unlockLevel: 6 },
  { id: 'aurora', label: 'Aurora', unlockLevel: 10 },
  { id: 'gold', label: 'Solstice', unlockLevel: 16 },
]

export const DEFAULT_SCHEME = 'sky'
export const SCHEME_IDS = COLOR_SCHEMES.map((s) => s.id)

// The premium (unlockable) schemes, in unlock order.
export const UNLOCKABLE_SCHEMES = COLOR_SCHEMES.filter((s) => s.unlockLevel)

// A scheme is available if it's free, the user's level meets its unlockLevel, or
// `referralPremium` is set (referring enough friends unlocks ALL premium schemes
// for free — see referralService.referralPerks).
export function isSchemeUnlocked(scheme, level = 1, referralPremium = false) {
  const s = COLOR_SCHEMES.find((x) => x.id === scheme)
  if (!s) return false
  return !s.unlockLevel || level >= s.unlockLevel || !!referralPremium
}
