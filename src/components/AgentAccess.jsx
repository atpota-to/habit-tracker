import { useState, useEffect } from 'react'
import { Bot, Copy, Check, Download, KeyRound, ExternalLink, ChevronDown, ChevronRight } from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { resolvePdsEndpoint } from '../utils/didResolver.js'
import { buildAgentInstructions, buildSkillFile, loggableTrackers } from '../utils/agentInstructions.js'
import { pushToast } from '../state/toastStore.js'

// Bluesky's hosted PDSes surface app passwords in the bsky.app client; any other
// PDS manages them in its own account settings.
function appPasswordUrl(pdsEndpoint) {
  if (!pdsEndpoint) return 'https://bsky.app/settings/app-passwords'
  try {
    const host = new URL(pdsEndpoint).host
    if (host.endsWith('bsky.network') || host.endsWith('bsky.social')) {
      return 'https://bsky.app/settings/app-passwords'
    }
    return pdsEndpoint.replace(/\/$/, '')
  } catch {
    return 'https://bsky.app/settings/app-passwords'
  }
}

// Settings section: hand a user's AI agent everything it needs to read and log
// their tracker data on their behalf. The doc is generated locally and points
// the agent straight at the user's AT Protocol repo (app-password auth) — this
// app isn't a dependency, so it keeps working even if the app is offline.
export default function AgentAccess() {
  const { session } = useAuth()
  const { trackers } = useTrackers()
  const [pdsEndpoint, setPdsEndpoint] = useState(null)
  const [copied, setCopied] = useState(false)
  const [open, setOpen] = useState(false)

  // Resolve the PDS host so the generated doc can hard-code it (falls back to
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
        Let an AI agent (like Claude) log and read your data for you. Copy the instructions below and paste them into
        your agent — it talks straight to your AT Protocol repo, so you can just say “log my run” and it handles the
        rest. The instructions include your {count} tracker{count === 1 ? '' : 's'} and how your data is stored.
      </p>

      <button className="btn btn-primary" onClick={copyInstructions}>
        {copied ? <Check size={16} /> : <Copy size={16} />} {copied ? 'Copied' : 'Copy agent instructions'}
      </button>

      <div className="row" style={{ gap: 8 }}>
        <button className="btn grow" onClick={downloadSkill}>
          <Download size={16} /> Download skill
        </button>
        <a className="btn grow" href={appPasswordUrl(pdsEndpoint)} target="_blank" rel="noreferrer">
          <KeyRound size={16} /> App password <ExternalLink size={13} className="muted" />
        </a>
      </div>

      <p className="tiny muted">
        Your agent signs in with an <strong>app password</strong> — revocable any time from your account, and never your
        main password. Give it to your agent as a stored secret (an environment variable or its secret store), not
        pasted into a chat that might be saved. Heads up: an app password still grants broad access to your repo, so only
        share it with an agent you trust. “Download skill” saves a <code>SKILL.md</code> you can drop into an agent that
        supports skills.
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
