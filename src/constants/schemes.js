// The twelve colour-scheme ids, kept because they are in the `preferences`
// lexicon. The app has only System, Light and Dark (app/theme.js), so a scheme
// changes nothing: nothing reads or sets `preferences.scheme`, and the referral
// ladder leaves the scheme rung out (D-23). Do not delete an id.
//
// `unlockLevel` is the level a scheme was once a reward at. utils/leveling.js
// still reads it (schemesUnlockedBetween, nextSchemeUnlock); nothing shows it.

// The labels are history: each named a colour scheme of an earlier design.
// They are kept so a stored preference still reads back with the name it was
// chosen by.
export const COLOR_SCHEMES = [
  { id: 'sky', label: 'Sky' },
  { id: 'indigo', label: 'Starlight' },
  { id: 'violet', label: 'Twilight' },
  { id: 'ocean', label: 'Moontide' },
  { id: 'emerald', label: 'Verdant' },
  { id: 'rose', label: 'Afterglow' },
  { id: 'amber', label: 'Ember' },
  { id: 'slate', label: 'Mist' },
  // The four that were leveling rewards.
  { id: 'sunset', label: 'Horizon', unlockLevel: 3 },
  { id: 'nebula', label: 'Nebula', unlockLevel: 6 },
  { id: 'aurora', label: 'Aurora', unlockLevel: 10 },
  { id: 'gold', label: 'Solstice', unlockLevel: 16 },
]

export const DEFAULT_SCHEME = 'sky'
export const SCHEME_IDS = COLOR_SCHEMES.map((s) => s.id)

// The premium (unlockable) schemes, in unlock order.
export const UNLOCKABLE_SCHEMES = COLOR_SCHEMES.filter((s) => s.unlockLevel)

// Whether a scheme would be unlocked: it is free, the user's level meets its
// unlockLevel, or `referralPremium` is set (referralService.referralPerks). It
// has no caller now that no screen offers a scheme.
export function isSchemeUnlocked(scheme, level = 1, referralPremium = false) {
  const s = COLOR_SCHEMES.find((x) => x.id === scheme)
  if (!s) return false
  return !s.unlockLevel || level >= s.unlockLevel || !!referralPremium
}
