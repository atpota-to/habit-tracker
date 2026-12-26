// Forget an account on this device (the Accounts sheet's and the sign-in
// page's Edit): everything it left here goes, its unsent changes too, so each
// thing that would be lost is asked for by a second press within a minute
// (utils/accountDeletion.js#forgetWarning; a clock only this device holds, as
// Sign out asks). One still signed in is signed out first.
//
//   const forget = useForget(say)     say(words | null) shows the page's notice
//   await forget(account)             true once it is gone from the device
import { useRef } from 'react'
import { useAuth } from '../../hooks/useAuth.js'
import { accountLabel } from '../../utils/accounts.js'
import { DELETE_WORDS, forgetWarning } from '../../utils/accountDeletion.js'

const AGAIN_MS = 60 * 1000

export function useForget(say) {
  const { signOutAccount, forgetAccount, forgetCosts } = useAuth()
  const asked = useRef(new Map())
  return async (account) => {
    const who = accountLabel(account)
    const pressed = Date.now()
    const again = (what) => pressed - (asked.current.get(what + account.did) ?? -Infinity) < AGAIN_MS
    const ask = (what, words) => {
      asked.current.set(what + account.did, pressed)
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
    say(gone ? null : DELETE_WORDS.device)
    return gone
  }
}
