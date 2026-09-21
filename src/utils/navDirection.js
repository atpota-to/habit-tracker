// Which way the next navigation moves — docs/multitrack.md §A.5.
//
// A page you open slides in from the right; leaving it slides it out again.
// The router only knows PUSH / POP / REPLACE, and a `‹ Back` link that
// navigates TO its parent is a push in history terms though it reads as a
// pop, so whoever starts the navigation may say which way it goes:
// `setNextNav('pop')` right before navigating. `RouterBridge` takes the hint
// on the next location change (a real POP always wins) and writes it on the
// document root as `data-nav`, which the view-transition rules key on.
//
// Pure module state, no store: the hint lives for exactly one navigation.

let next = null

export function setNextNav(dir) {
  next = dir === 'pop' ? 'pop' : 'push'
}

export function takeNextNav() {
  const d = next
  next = null
  return d
}
