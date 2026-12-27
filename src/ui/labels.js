// The label ids a tracker's `color` field holds (spec 3.3) and their names,
// plus `labelAttr`, which every primitive uses to put a colour prop on
// `data-label`.
//
// Naming rule across src/ui: `color` is always a colour id, on the component
// and on data items: a label id ("brick") or, for a colour of the owner's
// own (D-35), a hex as utils/labels.js#labelOf answers it ("#RRGGBB");
// `label` is always words a reader hears (an accessible name, a legend). In
// dev, labelAttr warns when a colour is neither, so a name passed as a
// colour (or the other way round) shows up in the console instead of
// failing silently as grey.
import { ensureLabelStyle } from '../utils/labelStyles.js'

export const LABEL_IDS = ['brick', 'slate', 'mustard', 'moss', 'plum', 'kraft', 'grey']

export const LABEL_NAMES = {
  brick: 'Brick',
  slate: 'Slate',
  mustard: 'Mustard',
  moss: 'Moss',
  plum: 'Plum',
  kraft: 'Kraft',
  grey: 'Grey',
}

/** True for a hex colour as labelOf answers one: "#" and six upper-case hex digits. */
export const isHexColor = (color) => typeof color === 'string' && /^#[0-9A-F]{6}$/.test(color)

const warned = new Set()

/** The value for data-label: the id or hex, or undefined to inherit an ancestor's. */
export function labelAttr(color, where = 'A component') {
  if (color == null || color === '') return undefined
  if (isHexColor(color)) {
    // A custom colour's roles are a rule written on first use (utils/labelStyles.js).
    ensureLabelStyle(color)
    return color
  }
  if (import.meta.env?.DEV && !LABEL_IDS.includes(color) && !warned.has(color)) {
    warned.add(color)
    console.warn(`${where}: "${color}" is not a colour id (${LABEL_IDS.join(', ')}, or a hex as "#RRGGBB"); it draws as grey. Pass a label id or a hex as \`color\`.`)
  }
  return color
}
