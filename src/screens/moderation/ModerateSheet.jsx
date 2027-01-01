// The sheet that asks before a moderator keeps an account off feeds or stops
// showing it (D-61; docs/MODERATION.md §4): what it does, what it leaves,
// and that they aren't told. Opened through app/overlays.js#openModerate by
// a More menu's item (screens/moderation/items.jsx#moderatorItems) and by
// the Moderation page. Hiding one record doesn't ask: its toast has Undo.
import { useState } from 'react'
import { Button, ResponsiveSheet } from '../../ui'
import { useModerator } from '../../hooks/useModerator.js'
import { confirmWords } from '../../utils/moderator.js'
import { runChoice } from './moderate.js'

export default function ModerateSheet({ open, target, choice, onClose }) {
  const mod = useModerator()
  const [busy, setBusy] = useState(false)
  const words = confirmWords(choice?.action, target)
  const confirm = async () => {
    if (busy) return
    setBusy(true)
    const done = await runChoice(mod, choice, target)
    setBusy(false)
    // A failure keeps the sheet, under the toast that says why.
    if (done) onClose()
  }
  return (
    <ResponsiveSheet
      open={open && mod.moderator}
      onClose={onClose}
      title={words.title}
      description={words.description}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full onClick={confirm} busy={busy}>
            {words.confirm}
          </Button>
        </>
      }
    />
  )
}
