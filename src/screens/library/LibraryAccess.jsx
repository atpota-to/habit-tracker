// Asking once for the other app's records (D-31, D-82): the line that says a
// save needs it, and the button that goes to the account's own page for it
// (hooks/useWriteAccess.js). Every library sheet's.
import { Button } from '../../ui'
import { APP_NAME } from '../../constants/app.js'
import c from './Library.module.css'

/** The line for a write this account hasn't granted yet, and why asking couldn't start. */
export function AccessLine({ words, access }) {
  return (
    <p className={c.status} role="status">
      {access.error || words}
    </p>
  )
}

/** The primary button while the grant is missing: "Let Ethogram save to Bookhive". */
export function AccessButton({ app, access, disabled }) {
  return (
    <Button full busy={access.asking} busyLabel="Opening your account" disabled={disabled} onClick={() => access.ask()}>
      {`Let ${APP_NAME} save to ${app}`}
    </Button>
  )
}
