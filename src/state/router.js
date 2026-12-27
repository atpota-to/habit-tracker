// Bridge between plain functions and react-router. Code that is not a
// component (app/nav.js's open* movers, a toast's action, a store callback)
// can't call useNavigate(), so app/effects/RouterBridge.jsx, mounted once at
// the root, registers the live navigate() and location here and the movers
// read them back. The URL stays the source of truth for what is open.

let _navigate = null
let _location = null
// The address of each entry of the browser's history this page has been at, by
// its place in it (React Router keeps the place in `history.state.idx`).
const _trail = []
let _place = 0

export function setNavigator(fn) {
  _navigate = fn
}
export function getNavigator() {
  return _navigate
}
export function setLocation(loc) {
  _location = loc
  const { idx, key = 'default' } = globalThis.window?.history?.state || {}
  if (!loc || !Number.isInteger(idx) || key !== loc.key) return
  _trail[idx] = loc.pathname
  _place = idx
}
export function getLocation() {
  return _location
}
/** The addresses behind this page, its own first, as far as they are known; `whole` when that is all there are. */
export function getTrail() {
  const paths = []
  for (let i = _place; i >= 0 && _trail[i] != null; i--) paths.push(_trail[i])
  return { paths, whole: paths.length > _place }
}
