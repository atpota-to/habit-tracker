// Forget an account on this device (the Accounts sheet's and the sign-in
// page's Edit): everything it left here goes, its unsent changes too, so each
// thing that would be lost is asked for by a second press within a minute
// (utils/accountDeletion.js#forgetWarning; a clock only this device holds, as
// Sign out asks), and one the words were up for: a double press loses
// nothing. One still signed in is signed out first.
//
//   const forget = useForget(say)     say(words | null) shows the page's notice
//   await forget(account)             true once it is gone from the device
import { useRef } from 'react'
import { useAuth } from '../../hooks/useAuth.js'
import { accountLabel } from '../../utils/accounts.js'
import { DELETE_WORDS, forgetWarning, wasRead } from '../../utils/accountDeletion.js'

const AGAIN_MS = 60 * 1000

export function useForget(say) {
  const { signOutAccount, forgetAccount, forgetCosts } = useAuth()
  const asked = useRef(new Map()) // what and whose → when its words came up
  const at = useRef(new Set()) // the accounts whose press is still at work
  const goneAt = useRef(-Infinity) // when one was forgotten last
  const once = async (account) => {
    const who = accountLabel(account)
    const pressed = performance.now()
    const again = (what) => {
      const cameUp = asked.current.get(what + account.did) ?? -Infinity
      return pressed - cameUp < AGAIN_MS && wasRead(pressed, cameUp)
    }
    // Words that are up already, and not a minute old, stay as they are.
    const ask = (what, words) => {
      if (!(pressed - asked.current.get(what + account.did) < AGAIN_MS)) asked.current.set(what + account.did, performance.now())
      say(words)
      return false
    }
    const costs = forgetWarning(who, await forgetCosts(account.did))
    if (costs && !again('costs')) return ask('costs', costs)
    if (account.signedIn) {
      const r = await signOutAccount(account.did, { discardClock: again('clock') })
      if (!r.ok && r.reason === 'clock') return ask('clock', `${who} has a clock running only on this device. Forget it again to discard the clock.`)
    }
    asked.current.clear()
    const gone = await forgetAccount(account.did)
    if (gone) goneAt.current = performance.now()
    say(gone ? null : DELETE_WORDS.device)
    return gone
  }
  return async (account) => {
    // The next row comes up under the finger: the end of a double press is no
    // Forget of that one.
    if (at.current.has(account.did) || !wasRead(performance.now(), goneAt.current)) return false
    at.current.add(account.did)
    try {
      return await once(account)
    } finally {
      at.current.delete(account.did)
    }
  }
}
