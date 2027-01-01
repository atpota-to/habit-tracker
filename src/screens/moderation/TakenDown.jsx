// What a page shows where a moderator took its subject down (D-65;
// docs/MODERATION.md §4): that it isn't available, and why in one line. It
// is what everyone but its owner sees, a moderator too, who also gets the
// button that undoes it.
//
//   <TakenDown noun="tracker" target={{ type: 'tracker', did, uri }} stopped={by.stopped} />
//
// `stopped` says the whole account isn't shown (else one record is hidden).
// `extra` is the page's own way on, for anyone (a challenge you joined:
// Remove it from your list).
import { useState } from 'react'
import { Button, Empty, Icons } from '../../ui'
import { useModerator } from '../../hooks/useModerator.js'
import { MOD_WORDS, targetState } from '../../utils/moderator.js'
import { runChoice } from './moderate.js'

export const TAKEN_DOWN_LINE = {
  record: 'It was hidden by a moderator.',
  account: 'This account was hidden by a moderator.',
}

export function TakenDown({ noun = 'page', target = null, stopped = false, extra = null }) {
  const mod = useModerator()
  const [busy, setBusy] = useState(false)
  const { hidden, level } = targetState(mod.index, target)
  // What to undo: the stop on the account, else the hide on this record.
  const standing = stopped ? (level?.action === 'stop' ? level : null) : hidden
  const undo = async () => {
    if (busy || !standing) return
    setBusy(true)
    await runChoice(mod, { key: stopped ? 'unstop' : 'show', lift: standing.id }, stopped ? { ...target, type: 'account', uri: null } : target)
    setBusy(false)
  }
  return (
    <Empty
      icon={<Icons.eyeOff size={22} />}
      title={`This ${noun} isn’t available`}
      live
      action={
        mod.moderator && standing ? (
          <>
            <Button variant="secondary" size="sm" onClick={undo} busy={busy}>
              {stopped ? MOD_WORDS.unstop : MOD_WORDS.show}
            </Button>
            {extra}
          </>
        ) : (
          extra
        )
      }
    >
      {stopped ? TAKEN_DOWN_LINE.account : TAKEN_DOWN_LINE.record}
    </Empty>
  )
}

export default TakenDown
