// Bridge between plain functions and react-router. Code that is not a
// component (app/nav.js's open* movers, a toast's action, a store callback)
// can't call useNavigate(), so app/effects/RouterBridge.jsx, mounted once at
// the root, registers the live navigate() and location here and the movers
// read them back. The URL stays the source of truth for what is open.

let _navigate = null
let _location = null

export function setNavigator(fn) {
  _navigate = fn
}
export function getNavigator() {
  return _navigate
}
export function setLocation(loc) {
  _location = loc
}
export function getLocation() {
  return _location
}
