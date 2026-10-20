// useLayoutEffect in the browser, useEffect where there is no DOM (a server
// render), so a primitive that measures or moves focus before paint does not
// warn there. The app is client-only today; this keeps the primitives safe to
// render on a server later.
import { useEffect, useLayoutEffect } from 'react'

const useIsoLayoutEffect = typeof window !== 'undefined' ? useLayoutEffect : useEffect

export default useIsoLayoutEffect
