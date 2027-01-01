// The first of these addresses that draws: each is tried once the one before it
// has failed, and `src` is null when none is left (the caller draws its
// initials or its glyph). New addresses start again from the first.
//
//   const { src, onError } = usePicture(small, whole)
//   {src ? <img src={src} alt="" onError={onError} /> : <Glyph />}
import { useState } from 'react'
import { noteUndrawn } from '../utils/undrawnPictures.js'

export function usePicture(...addresses) {
  const tries = [...new Set(addresses.filter(Boolean))]
  const key = tries.join(' ')
  const [failed, setFailed] = useState({ key: '', n: 0 })
  const n = failed.key === key ? failed.n : 0
  const onError = () => {
    setFailed({ key, n: n + 1 })
    // Not while one is left to try: the same picture, drawn elsewhere on the page, would be taken away for another address.
    if (n + 1 === tries.length) tries.forEach(noteUndrawn)
  }
  return { src: tries[n] || null, onError }
}
