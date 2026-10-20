// Agent access (Settings; data-map §6.12, utils/agentInstructions.js): what
// an AI agent needs to read your trackers and log to them in your own repo,
// with this app not in between. Copy puts the instructions on the clipboard;
// Download saves the same as a Claude Code skill file (SKILL.md). Both name
// your handle, DID, the host your account lives on (resolved from the DID
// when the sheet opens, best effort: without it the file says how to find
// it, so both work offline) and the trackers you log by hand
// (loggableTrackers: never one in a space, and the sheet says so when some
// are left out for it). The file is made on this device; nothing is sent. Without the trackers (a first load that failed,
// nothing on this device) both wait, and the sheet says why (NotLoadedNote).
import { useEffect, useRef, useState } from 'react'
import { Button, ResponsiveSheet } from '../../ui'
import { useAuth } from '../../hooks/useAuth.js'
import { useLoadRetry } from '../../hooks/useLoadRetry.js'
import { useTrackers } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { buildAgentInstructions, buildSkillFile, loggableTrackers, spaceTrackersLeftOut } from '../../utils/agentInstructions.js'
import { resolvePdsEndpoint } from '../../utils/didResolver.js'
import { downloadFile } from '../../utils/exportData.js'
import { AGENT_ACCESS_WORDS, agentSpaceWords, agentTrackersWords } from '../../utils/youSettings.js'
import NotLoadedNote from './NotLoadedNote.jsx'
import s from './Settings.module.css'

// The host lookup never holds a press for long: past this the file says how to find it.
const PDS_WAIT_MS = 4000

export default function AgentSheet({ open, onClose }) {
  const { session } = useAuth()
  const { trackers, status } = useTrackers()
  const did = session?.did || null
  const ready = status === 'ready'
  const [busy, setBusy] = useState(null)
  // Try again (NotLoadedNote): once the trackers land, focus goes to Download.
  const fileRef = useRef(null)
  const again = useLoadRetry('agent', open && !ready, { target: () => fileRef.current })
  // The account's host, looked up once per visit (null when it can't be).
  const pds = useRef(null)
  const endpoint = () => {
    if (!did) return Promise.resolve(null)
    if (!pds.current) {
      const wait = new Promise((resolve) => setTimeout(() => resolve(null), PDS_WAIT_MS))
      const ask = resolvePdsEndpoint(did)
        .then((r) => r?.pdsEndpoint || null)
        .catch(() => null)
      pds.current = Promise.race([ask, wait]).then((url) => {
        if (!url) pds.current = null
        return url
      })
    }
    return pds.current
  }
  useEffect(() => {
    if (open) endpoint()
  }, [open, did]) // eslint-disable-line react-hooks/exhaustive-deps

  const run = async (which) => {
    if (!ready || busy) return
    setBusy(which)
    try {
      const ctx = { handle: session?.handle, did, pdsEndpoint: await endpoint(), trackers }
      if (which === 'copy') {
        await navigator.clipboard.writeText(buildAgentInstructions(ctx))
        pushToast('Copied the instructions.')
      } else {
        downloadFile('SKILL.md', 'text/markdown', buildSkillFile(ctx))
        pushToast('Saved SKILL.md to this device.')
      }
      onClose()
    } catch {
      pushToast(which === 'copy' ? 'Couldn’t copy them. Download the file instead.' : 'Couldn’t make the file. Try again.', 'error')
    } finally {
      setBusy(null)
    }
  }

  const count = ready ? [agentTrackersWords(loggableTrackers(trackers).length), agentSpaceWords(spaceTrackersLeftOut(trackers).length)].filter(Boolean).join(' ') : ''
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Agent access"
      description={AGENT_ACCESS_WORDS}
      footer={
        <>
          <Button variant="secondary" onClick={() => run('copy')} busy={busy === 'copy'} busyLabel="Copying" disabled={!ready || (!!busy && busy !== 'copy')}>
            Copy
          </Button>
          <Button ref={fileRef} full onClick={() => run('file')} busy={busy === 'file'} busyLabel="Making the file" disabled={!ready || (!!busy && busy !== 'file')}>
            Download SKILL.md
          </Button>
        </>
      }
    >
      {(count || !ready) && <div className={s.sheetExtra}>{!ready ? <NotLoadedNote what="the instructions" again={again} /> : <p className={s.sheetNote}>{count}</p>}</div>}
    </ResponsiveSheet>
  )
}
