// Scaled-integer conversion. ATProto records have no float type, so decimal
// values are stored as round(realValue * 10^scale) with `scale` on the tracker.

function clampScale(scale) {
  const s = Number.isFinite(scale) ? Math.trunc(scale) : 0
  return Math.max(0, Math.min(6, s))
}

/**
 * A figure as someone typed it, as Number() reads it but for a decimal comma:
 * "7,5" is 7.5, as the steppers and the big figures have it. A phone whose
 * language writes it so has no point on its number pad.
 */
export const typedNumber = (typed) => Number(typeof typed === 'string' ? typed.replace(',', '.') : typed)

export function toStored(value, scale = 0) {
  const s = clampScale(scale)
  return Math.round(Number(value) * 10 ** s)
}

export function fromStored(stored, scale = 0) {
  const s = clampScale(scale)
  return Number(stored) / 10 ** s
}

export function formatStored(stored, scale = 0) {
  const s = clampScale(scale)
  return fromStored(stored, s).toFixed(s)
}
