// Available color schemes. A scheme is a hue identity that works in BOTH light
// and dark mode — the palette derivation lives in public/theme.css keyed off
// [data-color-scheme]; here we just list the choices and a representative accent
// swatch for the Settings picker. `id` is what gets written to data-color-scheme
// and the synced preferences record, so keep it in sync with theme.css.

export const COLOR_SCHEMES = [
  { id: 'indigo', label: 'Indigo', swatch: '#7c8cff' },
  { id: 'violet', label: 'Violet', swatch: '#b39dfb' },
  { id: 'ocean', label: 'Ocean', swatch: '#4cb8f0' },
  { id: 'emerald', label: 'Emerald', swatch: '#34d399' },
  { id: 'rose', label: 'Rose', swatch: '#fb7185' },
  { id: 'amber', label: 'Amber', swatch: '#fbbf24' },
  { id: 'slate', label: 'Slate', swatch: '#94a0b8' },
]

export const DEFAULT_SCHEME = 'indigo'
export const SCHEME_IDS = COLOR_SCHEMES.map((s) => s.id)
