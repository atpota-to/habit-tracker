// Before the page goes to another site and comes back (signing in again,
// asking for write access, Stripe) while a change only this page has can't be
// sent: the trip loses it, so it asks first, in the words Sign out has. Asked
// by hooks/useAuth.js#mayLeave, which `answer` answers.
import { Button, ResponsiveSheet } from '../../ui'
import { pendingWords } from '../../utils/accounts.js'

export default function LeaveSheet({ open, unkept, answer, onClose }) {
  const say = (yes) => {
    onClose()
    answer(yes)
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={() => say(false)}
      title="Leave the app?"
      description={pendingWords(unkept, unkept, { back: 'coming back' })}
      footer={
        <>
          <Button variant="secondary" onClick={() => say(false)}>
            Stay
          </Button>
          <Button full data-final="" onClick={() => say(true)}>
            Leave
          </Button>
        </>
      }
    />
  )
}
