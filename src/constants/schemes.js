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

// OBSERVATORY ATMOSPHERES — themes redesigned from scratch for the living-sky
// system (the old flat-design hue swaps ported badly). Each is a full kit in
// public/theme.css: a night/day accent pair, glass tint, kind family, and a
// sky condition (--sky-filter). IDs are STABLE for the preferences lexicon;
// only the design (and label) behind each id changed. Swatches show the
// NIGHT accent.
export const COLOR_SCHEMES = [
  { id: 'sky', label: 'Sky', swatch: '#f5cf82' },
  { id: 'indigo', label: 'Starlight', swatch: '#f5d9a0' },
  { id: 'violet', label: 'Twilight', swatch: '#dcc6f5' },
  { id: 'ocean', label: 'Moontide', swatch: '#a8dbe8' },
  { id: 'emerald', label: 'Verdant', swatch: '#c0e8a0' },
  { id: 'rose', label: 'Afterglow', swatch: '#f4bfd4' },
  { id: 'amber', label: 'Ember', swatch: '#f5b45c' },
  { id: 'slate', label: 'Mist', swatch: '#cfd6e2' },
  // Unlockable atmospheres (earned by leveling up).
  { id: 'sunset', label: 'Horizon', swatch: '#f9a58a', unlockLevel: 3 },
  { id: 'nebula', label: 'Nebula', swatch: '#efb3ef', unlockLevel: 6 },
  { id: 'aurora', label: 'Aurora', swatch: '#96ecc8', unlockLevel: 10 },
  { id: 'gold', label: 'Solstice', swatch: '#f7d060', unlockLevel: 16 },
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
