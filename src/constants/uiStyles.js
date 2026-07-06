// Available UI styles. A "style" is an AESTHETIC identity — the shape language
// (corner radii) and type face — kept deliberately ORTHOGONAL to the color
// scheme (hue) and the light/dark mode. So a user picks colors and a look
// independently: any scheme works in any style.
//
// The look is realized in public/theme.css keyed off [data-ui-style]; here we
// only list the choices for the Settings picker. `id` is what gets written to
// data-ui-style and the synced preferences record, so keep it in sync with
// theme.css and the preferences lexicon enum.
//
// 'default' is the app's own look — the Observatory: glass panels over the
// living sky, mono data voice, one warm signal color (the no-attribute
// baseline). 'anisota' borrows the sibling app's aesthetic: square edges
// (no border-radius anywhere) and a serif type face.
export const UI_STYLES = [
  {
    id: 'default',
    label: 'Observatory',
    description: 'Square-edged glass over the living sky — the app’s own look.',
  },
  {
    id: 'anisota',
    label: 'Anisota',
    description: 'Serif type, and even the round dials go square — the sibling app’s absolutist edge.',
  },
]

export const DEFAULT_UI_STYLE = 'default'
export const UI_STYLE_IDS = UI_STYLES.map((s) => s.id)
