// Forget an account on this device (the Accounts sheet's and the sign-in
// page's Edit). One still signed in is signed out first; a clock only this
// device holds would go with it, so that is asked for by a second press, one
// the words were up for (utils/readFirst.js), as Sign out asks.
//
//   const forget = useForget(say)     say(words | null) shows the page's notice
//   await forget(account)             true once it is gone from the device
import { useRef } from 'react'
import { useAuth } from '../../hooks/useAuth.js'
import { accountLabel } from '../../utils/accounts.js'
import { pressOnNotice } from '../../utils/readFirst.js'
import { rowMoved, rowWasRead } from './rowMoved.js'

export function useForget(say) {
  const { signOutAccount, forgetAccount } = useAuth()
  const warned = useRef({ did: null, at: -Infinity })
  return async (account) => {
    const pressed = performance.now()
    // Another row came up under the finger, or this one's button was Sign out:
    // the end of a double press is no Forget of it.
    if (!rowWasRead(pressed)) return false
    if (account.signedIn) {
      const press = () => pressOnNotice(pressed, warned.current.did === account.did ? warned.current.at : -Infinity)
      const r = await signOutAccount(account.did, { discardClock: press() === 'answer' })
      if (!r.ok && r.reason === 'clock') {
        if (press() !== 'ask') return false
        warned.current = { did: account.did, at: performance.now() }
        say(`${accountLabel(account)} has a clock running only on this device. Forget it again to discard the clock.`)
        return false
      }
    }
    warned.current = { did: null, at: -Infinity }
    await forgetAccount(account.did)
    rowMoved()
    say(null)
    return true
  }
}
