import { useState, useEffect } from 'react'
import Row, { Group, Section } from './mt/Row.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { resolvePdsEndpoint } from '../utils/didResolver.js'
import { buildAgentInstructions, buildSkillFile, loggableTrackers } from '../utils/agentInstructions.js'
import { downloadFile } from '../utils/exportData.js'
import { pushToast } from '../state/toastStore.js'

// Hand an AI agent a guide to the user's tracker data — the data model, the
// record schemas, and how to read and write them — so it can log and review on
// their behalf. The document is generated locally and describes the user's own
// AT Protocol repository, so this app is not a dependency.
//
// MULTITRACK: rows. The document is ~15,000 characters of Markdown and nobody
// reads that in a scroller, so the rows deliver it: one copies it, one
// downloads a SKILL.md.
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

  const ctx = { handle: session?.handle, did: session?.did, pdsEndpoint, trackers }
  const count = loggableTrackers(trackers).length
  const doc = buildAgentInstructions(ctx)
  // A human number, not a machine's reading — the exact count answers nothing.
  const approxSize = (Math.round(doc.length / 1000) * 1000).toLocaleString()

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
    <Section label="Agent access" note={`about ${approxSize} characters`}>
      <Group>
        <Row k="Tracks it can log" v={count === 1 ? '1 track' : `${count} tracks`} />
        <Row
          k="Instructions"
          v={copied ? 'Copied to your clipboard' : 'Copy the whole guide'}
          t="›"
          onClick={copyInstructions}
        />
        <Row k="Skill file" v="Download SKILL.md" t="›" onClick={downloadSkill} />
      </Group>
      <div className="mt-note">
        Give an agent such as Claude a guide to your data so it can log and review for you. It explains how your
        AT Protocol repository is stored and how to read and write entries, so “log my run” just works; your
        agent signs in to write on your behalf.
      </div>
    </Section>
  )
}
