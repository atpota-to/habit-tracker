// Whether a new group could have the address being typed (D-83): asked of the
// server a moment after the last key, each address once it is whole
// (state/groupStore.js#askAddress). What the field shows, and every word, is
// utils/atgroups.js#addressView.
import { useEffect, useState } from 'react'
import { askAddress } from '../state/groupStore.js'
import { addressAnswerOf, addressProblem, addressView } from '../utils/atgroups.js'

const PAUSE_MS = 400

/**
 * `{ status, words, refused(code) }`. `refused` takes the code a start was
 * refused with, and is true where it was about the address, which then shows it.
 */
export function useAddressCheck(address, domain, { online = true } = {}) {
  const label = String(address || '').trim()
  // The last answer and the address it is about: one about another says nothing.
  const [heard, setHeard] = useState(null)

  useEffect(() => {
    if (!label || !domain || !online) return undefined
    let live = true
    const timer = setTimeout(async () => {
      const answer = addressProblem(label) ? null : await askAddress(`${label}.${domain}`)
      if (live) setHeard({ label, answer })
    }, PAUSE_MS)
    return () => {
      live = false
      clearTimeout(timer)
    }
  }, [label, domain, online])

  const refused = (code) => {
    const answer = addressAnswerOf(code)
    if (answer) setHeard({ label, answer })
    return !!answer
  }
  return { ...addressView(label, domain, heard?.label === label ? heard.answer : undefined, { online }), refused }
}
