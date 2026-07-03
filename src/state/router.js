// Bridge between the plain-function uiStore API and react-router. Sheets are
// opened from ~95 imperative call sites (`openDetail(uri)`, …) that aren't React
// components, so they can't call the `useNavigate()` hook. Instead a single
// <RouterBridge> component registers the live navigate() + location here at the
// shell level, and the uiStore open functions read them back to drive navigation.
// This keeps the flat function API while making the URL the source of truth for
// which sheet/record is open.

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
