// useChrome(spec) — a SCREEN declares the app chrome.
//
//   function TracksView() {
//     const chrome = useMemo(() => ({
//       title: `Week ${week}`,
//       right: <Btn variant="line" size="s" to="/trackers/new">+ Track</Btn>,
//       act: <TracksAct/>,
//       zoom: <Words value={zoom} onChange={setZoom} options={ZOOM_WORDS} ariaLabel="Zoom"/>,
//     }), [week, zoom])
//     useChrome(chrome)
//     …
//   }
//
// The shell renders the chrome once (docs/multitrack.md §C.1); this registers
// the screen's spec on mount, re-registers when the spec changes and clears it
// on unmount. An unmounting screen only clears if it is still the owner, so
// the one commit where the outgoing and incoming screens overlap cannot wipe
// the chrome the new screen just set.
//
// PASS A STABLE SPEC. The effect's dependency is the object itself, so an
// inline literal re-registers on every render (and every registration is a
// store emit → a shell re-render). Build it with `useMemo`.
//
// A page that used to be a sheet calls it through `components/PageFrame.jsx`.

import { useEffect } from 'react'
import { setChrome, clearChrome } from '../state/chromeStore.js'

/**
 * @param {{title?, left?, centre?, right?, act?, zoom?, page?, clockStrip?, tabs?}|null} spec
 */
export function useChrome(spec) {
  useEffect(() => {
    const owned = setChrome(spec)
    return () => clearChrome(owned)
  }, [spec])
}

export default useChrome
