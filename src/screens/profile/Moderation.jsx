// Block and report, for any screen that shows someone else's things (D15,
// DD5; data-map §2.15, §3.10, §6.10, §6.15): a profile's More menu, a feed
// card's, a reply's, a tracker's and a challenge's.
//
//   const mod = useModeration()
//   items: [{ label: 'Block', onSelect: () => mod.block(person) }, …]
//   {mod.dialogs}
//
// - Block asks first, saying what it does (it also unfollows when you
//   follow them; they aren't told, but a block is a public record), writes
//   through the offline-first store (`blockUser`) and offers Undo, which
//   puts the follow back too when there was one (screens/moderation/block.js).
//   A person is named the one moderation way (utils/moderation.js#personWords).
// - Report opens the one report sheet (screens/moderation/ReportSheet.jsx,
//   through app/overlays.js#openReport), for an account, a tracker, a
//   check-in, a reply or a challenge. A report is private: it goes to the
//   app's backend, never to a public record. Without a backend the menus
//   leave it out (`canReport`; screens/moderation/items.jsx#reportItem also
//   leaves out your own things).
import { useState } from 'react'
import { Button, ResponsiveSheet } from '../../ui'
import { openReport } from '../../app/overlays.js'
import { personWords, whoWords } from '../../utils/moderation.js'
import { blockLine, blockWithUndo } from '../moderation/block.js'
import { canReport } from '../moderation/items.jsx'

export { personWords, whoWords, blockWithUndo, canReport }

function BlockDialog({ open, person, onClose }) {
  const who = personWords(person)
  const confirm = () => {
    onClose()
    blockWithUndo(person)
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={`Block ${who}?`}
      description={blockLine(person?.did)}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full onClick={confirm}>
            Block
          </Button>
        </>
      }
    />
  )
}

/** Block and report for any screen that shows a person. */
export function useModeration() {
  // The last block asked for stays mounted after it closes, so the sheet can
  // play its exit and hand focus back to the menu that opened it.
  const [state, setState] = useState({ person: null, open: false, n: 0 })
  const close = () => setState((x) => ({ ...x, open: false }))
  return {
    block: (person) => person?.did && setState((x) => ({ person, open: true, n: x.n + 1 })),
    report: (target) => target?.did && openReport(target),
    dialogs: state.person ? <BlockDialog key={state.n} open={state.open} person={state.person} onClose={close} /> : null,
  }
}

export default useModeration
