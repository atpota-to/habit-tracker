import { useState, useEffect } from 'react'
import { Copy, Check, Download } from 'lucide-react'
import Section from './grain/Section.jsx'
import Btn from './grain/Btn.jsx'
import Row, { Group } from './grain/Row.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { resolvePdsEndpoint } from '../utils/didResolver.js'
import { buildAgentInstructions, buildSkillFile, loggableTrackers } from '../utils/agentInstructions.js'
import { downloadFile } from '../utils/exportData.js'
import { pushToast } from '../state/toastStore.js'

// Settings section: hand a user's AI agent a guide to their tracker data — the
// data model, record schemas, and how to read/write it — so an agent can help
// them log and review. The doc is generated locally and describes the user's own
// AT Protocol repo, so this app isn't a dependency.
//
// GRAIN: no card. Two actions, and the document itself is one row away — the
// preview is long enough that it stays folded so it can't push the actions off
// the screen, but nothing about it is gated.
export default function AgentAccess() {
  const { session } = useAuth()
  const { trackers } = useTrackers()
  const [pdsEndpoint, setPdsEndpoint] = useState(null)
  const [copied, setCopied] = useState(false)
  const [open, setOpen] = useState(false)

  // Resolve the PDS host so the generated doc can name it (falls back to
  // "resolve it yourself" copy if resolution fails — never blocks the copy).
  useEffect(() => {
    let alive = true
    const did = session?.did
    if (!did) return
    resolvePdsEndpoint(did)
      .then((r) => alive && setPdsEndpoint(r.pdsEndpoint))
      .catch(() => {})
    return () => {
      alive = false
    }
  }, [session?.did])

  const ctx = {
    handle: session?.handle,
    did: session?.did,
    pdsEndpoint,
    trackers,
  }
  const count = loggableTrackers(trackers).length

  async function copyInstructions() {
    try {
      await navigator.clipboard.writeText(buildAgentInstructions(ctx))
      setCopied(true)
      pushToast('Agent instructions copied', 'success', 2500)
      setTimeout(() => setCopied(false), 2000)
    } catch {
      pushToast('Couldn’t copy. Long-press the preview to select instead', 'error')
      setOpen(true)
    }
  }

  function downloadSkill() {
    try {
      downloadFile('SKILL.md', 'text/markdown', buildSkillFile(ctx))
    } catch {
      pushToast('Download failed on this device', 'error')
    }
  }

  return (
    <Section label="Agent access">
      <div className="g-stack">
        <p className="g-lede">
          Give an AI agent (like Claude) a guide to your data so it can log and review for you. It explains how your AT
          Protocol repo is stored, lists your {count} tracker{count === 1 ? '' : 's'}, and shows how to read and write
          entries, so “log my run” just works.
        </p>

        <div className="g-inline">
          <Btn variant="primary" className="g-grow" icon={copied ? <Check size={16} /> : <Copy size={16} />} onClick={copyInstructions}>
            {copied ? 'Copied' : 'Copy'}
          </Btn>
          <Btn className="g-grow" icon={<Download size={16} />} onClick={downloadSkill}>
            Download
          </Btn>
        </div>

        <p className="g-lede">
          Paste the instructions into your agent, or download a <b>SKILL.md</b> for agents that support skills. Your
          agent signs in to write on your behalf; reading is public.
        </p>

        <Group>
          <Row
            units={2}
            label="The instructions"
            value={open ? 'Hide' : 'Read'}
            tone="quiet"
            onPress={() => setOpen((o) => !o)}
            aria-expanded={open}
          />
        </Group>
        {open && (
          <div
            className="g-lede"
            style={{ whiteSpace: 'pre-wrap', overflowWrap: 'anywhere', maxHeight: 'calc(var(--u) * 12)', overflowY: 'auto' }}
          >
            {buildAgentInstructions(ctx)}
          </div>
        )}
      </div>
    </Section>
  )
}
