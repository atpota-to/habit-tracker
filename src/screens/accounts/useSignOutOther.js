// Sign out of another account signed in on this device (the Accounts sheet's
// Edit). A clock running only on this device would go with it, so that is
// asked for by a second press, one the words were up for
// (utils/readFirst.js): the end of a double press discards nothing.
//
//   const signOutOther = useSignOutOther(say)   say(words | null) shows the sheet's notice
//   await signOutOther(account)
import { useRef } from 'react'
import { useAuth } from '../../hooks/useAuth.js'
import { accountLabel } from '../../utils/accounts.js'
import { pressOnNotice } from '../../utils/readFirst.js'
import { rowMoved, rowWasRead } from './rowMoved.js'

export function useSignOutOther(say) {
  const { signOutAccount } = useAuth()
  const warned = useRef({ did: null, at: -Infinity })
  return async (account) => {
    const pressed = performance.now()
    // Another row came up under the finger: the end of a double press is no
    // sign-out of that one.
    if (!rowWasRead(pressed)) return
    const press = () => pressOnNotice(pressed, warned.current.did === account.did ? warned.current.at : -Infinity)
    const r = await signOutAccount(account.did, { discardClock: press() === 'answer' })
    if (!r.ok && r.reason === 'clock') {
      if (press() !== 'ask') return
      warned.current = { did: account.did, at: performance.now() }
      say(`${accountLabel(account)} has a clock running only on this device. Sign out again to discard it.`)
      return
    }
    if (r.ok) rowMoved()
    warned.current = { did: null, at: -Infinity }
    say(null)
  }
}
