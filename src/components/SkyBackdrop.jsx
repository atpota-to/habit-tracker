// RETIRED. The Observatory's living time-of-day sky is gone: GRAIN's ground is
// PAPER — a flat `--pa` page with nothing animating behind the content.
//
// The file is kept (nothing is deleted during the conversion) but it is now
// inert: no imports, no timers, no DOM writes, nothing rendered — so removing
// `utils/sky.js` can never break the build through this module. `applySkyFrame`
// stays as a no-op export for the same reason. Do not mount this.
export function applySkyFrame() {}

export default function SkyBackdrop() {
  return null
}
