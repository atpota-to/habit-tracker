// The style rule a custom colour draws with (D-37).
//
// A tracker's colour reaches the page as `data-label`. For the six labels
// src/ui/tokens.css holds the rule; for a hex there is none until this file
// writes it: `[data-label="<the hex>"] { --l-solid: …; … }` for light and
// for dark (utils/customColor.js#customCss), appended once per colour to one
// <style> element in <head>. Asked for from utils/labels.js#labelOf, where
// every colour is read, and from ui/labels.js#labelAttr, where a primitive
// puts one on an element, so the rule is there before the element paints.
//
// Outside a browser (the check scripts, the share card) it does nothing.
import { customCss, normalizeHex } from './customColor.js'

const rules = new Map() // hex → its CSS
let sheet = null

/** Make sure `[data-label="<hex>"]` has its roles. Safe to call on every render. */
export function ensureLabelStyle(color) {
  if (typeof document === 'undefined') return
  if (rules.has(color) && sheet?.isConnected) return
  const hex = normalizeHex(color)
  if (!hex) return
  const fresh = !rules.has(hex)
  if (fresh) rules.set(hex, customCss(hex))
  if (!sheet?.isConnected) {
    // The first colour, or a <head> something emptied: start again with all of them.
    sheet = document.createElement('style')
    sheet.setAttribute('data-custom-labels', '')
    sheet.textContent = [...rules.values()].join('\n')
    document.head.appendChild(sheet)
  } else if (fresh) {
    sheet.appendChild(document.createTextNode(`\n${rules.get(hex)}`))
  }
}

/** The `data-label` value the colour being picked draws under (the colour sheet's preview). */
export const PREVIEW_LABEL = 'preview'
let preview = null

/**
 * Give `[data-label="preview"]` the roles of `color`, replacing the last
 * preview's: one rule however far a drag goes, where ensureLabelStyle would
 * keep one for every colour passed over. Anything but a hex clears it.
 */
export function setPreviewLabelStyle(color) {
  if (typeof document === 'undefined') return
  const css = customCss(color, { as: PREVIEW_LABEL })
  if (!css) {
    preview?.remove()
    preview = null
    return
  }
  if (!preview?.isConnected) {
    preview = document.createElement('style')
    preview.setAttribute('data-custom-labels', 'preview')
    document.head.appendChild(preview)
  }
  if (preview.textContent !== css) preview.textContent = css
}

export default ensureLabelStyle
