import { useState, useEffect } from 'react'
import { Bot, Copy, Check, Download, ChevronDown, ChevronRight } from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { resolvePdsEndpoint } from '../utils/didResolver.js'
import { buildAgentInstructions, buildSkillFile, loggableTrackers } from '../utils/agentInstructions.js'
import { pushToast } from '../state/toastStore.js'

// Settings section: hand a user's AI agent a guide to their tracker data — the
// data model, record schemas, and how to read/write it — so an agent can help
// them log and review. The doc is generated locally and describes the user's own
// AT Protocol repo, so this app isn't a dependency.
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
      pushToast('Couldn’t copy — long-press the preview to select instead')
      setOpen(true)
    }
  }

  function downloadSkill() {
    try {
      const blob = new Blob([buildSkillFile(ctx)], { type: 'text/markdown' })
      const url = URL.createObjectURL(blob)
      const a = document.createElement('a')
      a.href = url
      a.download = 'SKILL.md'
      document.body.appendChild(a)
      a.click()
      a.remove()
      URL.revokeObjectURL(url)
    } catch {
      pushToast('Download failed on this device')
    }
  }

  return (
    <div className="card stack">
      <div className="row" style={{ gap: 8 }}>
        <Bot size={16} className="muted" />
        <div className="small strong secondary">Agent access</div>
      </div>

      <p className="tiny muted" style={{ marginTop: -4 }}>
        Give an AI agent (like Claude) a guide to your tracker data so it can help you log and review. The instructions
        explain how your data is stored in your own AT Protocol repo, list your {count} tracker{count === 1 ? '' : 's'},
        and show how to read and write entries — so you can just say “log my run” and it knows what to do.
      </p>

      <div className="row" style={{ gap: 8 }}>
        <button className="btn btn-primary grow" onClick={copyInstructions}>
          {copied ? <Check size={16} /> : <Copy size={16} />} {copied ? 'Copied' : 'Copy instructions'}
        </button>
        <button className="btn grow" onClick={downloadSkill}>
          <Download size={16} /> Download skill
        </button>
      </div>

      <p className="tiny muted">
        Paste the instructions into your agent, or “Download skill” to save a <code>SKILL.md</code> for an agent that
        supports skills. Your agent will need to sign in to your account to write on your behalf; reading your data is
        public.
      </p>

      <button type="button" className="adv-toggle" onClick={() => setOpen((o) => !o)} aria-expanded={open}>
        {open ? <ChevronDown size={16} /> : <ChevronRight size={16} />}
        <span className="grow" style={{ textAlign: 'left' }}>Preview instructions</span>
      </button>
      {open && (
        <pre
          className="tiny"
          style={{
            whiteSpace: 'pre-wrap',
            wordBreak: 'break-word',
            maxHeight: 320,
            overflow: 'auto',
            background: 'var(--color-surface-2, var(--color-surface))',
            padding: 12,
            borderRadius: 8,
            margin: 0,
            userSelect: 'text',
          }}
        >
          {buildAgentInstructions(ctx)}
        </pre>
      )}
    </div>
  )
}
