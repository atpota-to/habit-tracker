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
// GRAIN: no card, and no inline dump of the document. The instructions run to
// ~15,000 characters of raw Markdown; pouring them into a 336px scroller inside
// the page scroller showed 3.4% of the file at a time, with '##' and backticks
// on display, and nobody reads a file that way. The row states its size, the two
// buttons deliver it, and nothing is gated.
export default function AgentAccess() {
  const { session } = useAuth()
  const { trackers } = useTrackers()
  const [pdsEndpoint, setPdsEndpoint] = useState(null)
  const [copied, setCopied] = useState(false)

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
  const doc = buildAgentInstructions(ctx)
  const size = doc.length.toLocaleString()

  async function copyInstructions() {
    try {
      await navigator.clipboard.writeText(doc)
      setCopied(true)
      pushToast('Agent instructions copied', 'success', 2500)
      setTimeout(() => setCopied(false), 2000)
    } catch {
      pushToast('Couldn’t copy here. Download the file instead', 'error')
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
      {/* No wrapping `.g-stack`: the stylesheet opens a full 1u under a section
          head before a stack (right for a form, 28px of dead paper before a
          sentence), and every other section here starts its lede on the hairline. */}
      <p className="g-lede">
        Give an AI agent (like Claude) a guide to your data so it can log and review for you. It explains how your AT
        Protocol repo is stored, lists the {count} tracker{count === 1 ? '' : 's'} an agent can log to, and shows how to
        read and write entries, so “log my run” just works.
      </p>

      <div className="g-cols g-mt-4">
        <Btn variant="primary" block icon={copied ? <Check size={16} /> : <Copy size={16} />} onClick={copyInstructions}>
          {copied ? 'Copied' : 'Copy'}
        </Btn>
        <Btn block icon={<Download size={16} />} onClick={downloadSkill}>
          Download
        </Btn>
      </div>

      <p className="g-lede g-mt-4">
        Paste the instructions into your agent, or download a <b>SKILL.md</b> for agents that support skills. Your agent
        signs in to write on your behalf; reading is public.
      </p>

      <Group className="g-mt-4">
        <Row units={1} label="The instructions" value={`${size} characters`} tone="quiet" />
      </Group>
    </Section>
  )
}
