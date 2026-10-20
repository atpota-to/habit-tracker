// useOnline(): the browser's own online flag, live. The signed-out pages
// can't lean on state/syncStore.js, whose listeners only start with the
// tracker store after sign-in.
import { useSyncExternalStore } from 'react'

function subscribe(fn) {
  window.addEventListener('online', fn)
  window.addEventListener('offline', fn)
  return () => {
    window.removeEventListener('online', fn)
    window.removeEventListener('offline', fn)
  }
}
const read = () => (typeof navigator === 'undefined' ? true : navigator.onLine !== false)

export function useOnline() {
  return useSyncExternalStore(subscribe, read, () => true)
}

export default useOnline
