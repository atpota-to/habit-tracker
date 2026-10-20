// The seven label ids a tracker's `color` field holds (spec 3.3) and their
// names, plus `labelAttr`, which every primitive uses to put a colour prop on
// `data-label`.
//
// Naming rule across src/ui: `color` is always a label id ("brick"), on the
// component and on data items; `label` is always words a reader hears (an
// accessible name, a legend). In dev, labelAttr warns when a colour is not one
// of the seven, so a name passed as a colour (or the other way round) shows up
// in the console instead of failing silently as grey.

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

const warned = new Set()

/** The value for data-label: the id, or undefined to inherit an ancestor's. */
export function labelAttr(color, where = 'A component') {
  if (color == null || color === '') return undefined
  if (import.meta.env?.DEV && !LABEL_IDS.includes(color) && !warned.has(color)) {
    warned.add(color)
    console.warn(`${where}: "${color}" is not a label id (${LABEL_IDS.join(', ')}); it draws as grey. Pass a label id as \`color\`.`)
  }
  return color
}
