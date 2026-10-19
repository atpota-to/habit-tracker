// WCAG contrast for the gallery's readouts, from computed CSS colours (the
// browser reports them as rgb or rgba functions). The asserted check is
// scripts/design/check-tokens.mjs; this only shows the numbers on the page.

export function parseRgb(str) {
  const m = String(str).match(/rgba?\(([^)]+)\)/)
  if (!m) return null
  const [r, g, b, a = 1] = m[1].split(/[\s,/]+/).filter(Boolean).map(Number)
  return { r, g, b, a }
}

function over(top, bottom) {
  const a = top.a + bottom.a * (1 - top.a)
  const ch = (k) => (a ? (top[k] * top.a + bottom[k] * bottom.a * (1 - top.a)) / a : 0)
  return { r: ch('r'), g: ch('g'), b: ch('b'), a }
}

function luminance({ r, g, b }) {
  const f = (c) => {
    c /= 255
    return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4
  }
  return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)
}

/** Contrast of a foreground over a background (both computed colour strings). */
export function contrast(fgStr, bgStr) {
  const bg = parseRgb(bgStr)
  const top = parseRgb(fgStr)
  if (!bg || !top) return null
  const fg = top.a < 1 ? over(top, bg) : top
  const [x, y] = [luminance(fg), luminance(bg)].sort((p, q) => q - p)
  return (x + 0.05) / (y + 0.05)
}

/** The resolved value of a custom property as seen by `el`. */
export function tokenAt(el, name) {
  return getComputedStyle(el).getPropertyValue(name).trim()
}
