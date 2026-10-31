#!/usr/bin/env node
// Hosted (HTTP) entrypoint — run this on a server so anyone can connect their
// agent by URL. It's multi-tenant: each MCP session authenticates with the
// connecting user's OWN app-password credentials, passed as headers on the
// initialize request, and gets its own repo. The host never stores credentials.
//
//   Streamable HTTP endpoint:  POST/GET/DELETE  /mcp
//   Auth headers (on initialize):
//     x-atproto-identifier    handle or DID
//     x-atproto-app-password  an app password (NOT the main password)
//     x-atproto-service       optional PDS/entryway URL (default https://bsky.social);
//                             https on a public host only (netguard.js)
//     x-atproto-timezone      optional IANA tz for "today" (default TRACKER_TIMEZONE or UTC)
//
// A session idle for MCP_SESSION_IDLE_MINUTES (default 30) with no request
// open is closed; its id then answers 404, which tells the client to
// initialize again.
//
// TRUST MODEL: a hosted server sees the app passwords clients send it. Only host
// this for people who trust the operator, or have each user self-host. App
// passwords are revocable and scoped — treat the URL + credentials as secrets.

import express from 'express'
import { randomUUID } from 'node:crypto'
import { StreamableHTTPServerTransport } from '@modelcontextprotocol/sdk/server/streamableHttp.js'
import { isInitializeRequest } from '@modelcontextprotocol/sdk/types.js'
import { buildServer } from './server.js'
import { TrackerRepo } from './atproto.js'
import { ServiceNotAllowed, assertServiceAllowed, guardedFetch } from './netguard.js'

const PORT = Number(process.env.PORT) || 8787
const DEFAULT_TZ = process.env.TRACKER_TIMEZONE || 'UTC'
const idleMinutes = Number(process.env.MCP_SESSION_IDLE_MINUTES)
const IDLE_MS = (Number.isFinite(idleMinutes) && idleMinutes > 0 ? idleMinutes : 30) * 60_000

const rpcError = (code, message) => ({ jsonrpc: '2.0', error: { code, message }, id: null })
const header = (req, name) => {
  const v = req.headers[name]
  return Array.isArray(v) ? v[0] : v
}

const app = express()
app.use(express.json({ limit: '1mb' }))

// sessionId -> { transport, lastSeen, open }. `open` counts requests in
// flight (a GET event stream stays open), so a session in use never expires.
const sessions = new Map()

// Route a request to its session, keeping the session's idle clock.
function handle(session, req, res, body) {
  session.open++
  session.lastSeen = Date.now()
  res.on('close', () => {
    session.open--
    session.lastSeen = Date.now()
  })
  return session.transport.handleRequest(req, res, body)
}

const sessionGone = (res) => res.status(404).json(rpcError(-32001, 'Session not found: initialize a new session.'))

// Close sessions left idle, such as a client that went away without DELETE.
setInterval(() => {
  const cutoff = Date.now() - IDLE_MS
  for (const [sid, s] of sessions) {
    if (s.open > 0 || s.lastSeen > cutoff) continue
    sessions.delete(sid)
    s.transport.close().catch(() => {})
  }
}, Math.min(IDLE_MS, 60_000)).unref()

app.post('/mcp', async (req, res) => {
  const sessionId = header(req, 'mcp-session-id')

  if (sessionId) {
    const session = sessions.get(sessionId)
    return session ? handle(session, req, res, req.body) : sessionGone(res)
  }

  if (!isInitializeRequest(req.body)) {
    return res.status(400).json(rpcError(-32000, 'Bad Request: no valid session ID, or not an initialize request'))
  }

  // New session: authenticate from the initialize request's headers.
  const identifier = header(req, 'x-atproto-identifier')
  const password = header(req, 'x-atproto-app-password')
  const service = header(req, 'x-atproto-service')
  const timezone = header(req, 'x-atproto-timezone') || DEFAULT_TZ

  if (!identifier || !password) {
    return res
      .status(401)
      .json(rpcError(-32001, 'Missing credentials: send x-atproto-identifier and x-atproto-app-password headers.'))
  }

  let repo
  try {
    if (service) await assertServiceAllowed(service)
    repo = await TrackerRepo.login({ identifier, password, service, timezone, fetch: guardedFetch })
  } catch (e) {
    if (e instanceof ServiceNotAllowed) return res.status(400).json(rpcError(-32000, `x-atproto-service: ${e.message}`))
    return res.status(401).json(rpcError(-32001, `Authentication failed: ${e?.message || e}`))
  }

  const transport = new StreamableHTTPServerTransport({
    sessionIdGenerator: () => randomUUID(),
    onsessioninitialized: (sid) => {
      sessions.set(sid, { transport, lastSeen: Date.now(), open: 0 })
    },
  })
  transport.onclose = () => {
    if (transport.sessionId) sessions.delete(transport.sessionId)
  }

  const server = buildServer(async () => repo)
  await server.connect(transport)
  await transport.handleRequest(req, res, req.body)
})

// GET (SSE stream) and DELETE (terminate) route by existing session id.
const bySession = async (req, res) => {
  const sessionId = header(req, 'mcp-session-id')
  if (!sessionId) return res.status(400).send('Missing session ID')
  const session = sessions.get(sessionId)
  return session ? handle(session, req, res) : sessionGone(res)
}
app.get('/mcp', bySession)
app.delete('/mcp', bySession)

app.get('/', (_req, res) => {
  res.json({ name: 'tracker-mcp', transport: 'streamable-http', endpoint: '/mcp', ok: true })
})

app.listen(PORT, () => {
  console.error(`tracker-mcp: HTTP server listening on :${PORT} (POST /mcp)`)
})
