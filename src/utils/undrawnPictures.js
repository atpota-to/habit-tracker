// The addresses of pictures that didn't draw since this page opened, at any size
// they were asked for, so that whoever holds another address of the same picture
// gives that one instead (hooks/useAvatarUrl.js: Bluesky's picture host, then the
// account's own). Kept in memory only; `ui/usePicture.js` says which failed.

const undrawn = new Set()
const listeners = new Set()

export function noteUndrawn(url) {
  if (!url || undrawn.has(url)) return
  undrawn.add(url)
  listeners.forEach((l) => l())
}

export const isUndrawn = (url) => undrawn.has(url)

export function onUndrawn(listener) {
  listeners.add(listener)
  return () => listeners.delete(listener)
}
