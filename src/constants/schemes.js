// Available color schemes. A scheme is a hue identity that works in BOTH light
// and dark mode — the palette derivation lives in public/theme.css keyed off
// [data-color-scheme]; here we just list the choices and a representative accent
// swatch for the Settings picker. `id` is what gets written to data-color-scheme
// and the synced preferences record, so keep it in sync with theme.css.
//
// A scheme with an `unlockLevel` is a PROGRESSION reward: it only appears in the
// picker once the user reaches that level (see utils/leveling.js). The free
// schemes (no unlockLevel) are always available — leveling only ever ADDS
// options, it never takes away a scheme someone was already using.

export const COLOR_SCHEMES = [
  // The Observatory default: indigo sky seeds with the starlight-gold accent.
  // The id stays 'indigo' for preferences-lexicon/record compatibility.
  { id: 'indigo', label: 'Starlight', swatch: '#f5d9a0' },
  { id: 'violet', label: 'Violet', swatch: '#b39dfb' },
  { id: 'ocean', label: 'Ocean', swatch: '#4cb8f0' },
  { id: 'emerald', label: 'Emerald', swatch: '#34d399' },
  { id: 'rose', label: 'Rose', swatch: '#fb7185' },
  { id: 'amber', label: 'Amber', swatch: '#fbbf24' },
  { id: 'slate', label: 'Slate', swatch: '#94a0b8' },
  // Unlockable premium schemes (earned by leveling up).
  { id: 'sunset', label: 'Sunset', swatch: '#ff8a5c', unlockLevel: 3 },
  { id: 'nebula', label: 'Nebula', swatch: '#d16bf0', unlockLevel: 6 },
  { id: 'aurora', label: 'Aurora', swatch: '#3dd7c0', unlockLevel: 10 },
  { id: 'gold', label: 'Gold', swatch: '#f5c542', unlockLevel: 16 },
]

export const DEFAULT_SCHEME = 'indigo'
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
