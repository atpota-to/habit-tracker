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
//     x-atproto-service       optional PDS/entryway URL (default https://bsky.social)
//     x-atproto-timezone      optional IANA tz for "today" (default TRACKER_TIMEZONE or UTC)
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

const PORT = Number(process.env.PORT) || 8787
const DEFAULT_TZ = process.env.TRACKER_TIMEZONE || 'UTC'

const rpcError = (code, message) => ({ jsonrpc: '2.0', error: { code, message }, id: null })
const header = (req, name) => {
  const v = req.headers[name]
  return Array.isArray(v) ? v[0] : v
}

const app = express()
app.use(express.json({ limit: '1mb' }))

// sessionId -> transport
const transports = Object.create(null)

app.post('/mcp', async (req, res) => {
  const sessionId = header(req, 'mcp-session-id')

  if (sessionId && transports[sessionId]) {
    return transports[sessionId].handleRequest(req, res, req.body)
  }

  if (sessionId || !isInitializeRequest(req.body)) {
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
    repo = await TrackerRepo.login({ identifier, password, service, timezone })
  } catch (e) {
    return res.status(401).json(rpcError(-32001, `Authentication failed: ${e?.message || e}`))
  }

  const transport = new StreamableHTTPServerTransport({
    sessionIdGenerator: () => randomUUID(),
    onsessioninitialized: (sid) => {
      transports[sid] = transport
    },
  })
  transport.onclose = () => {
    if (transport.sessionId) delete transports[transport.sessionId]
  }

  const server = buildServer(async () => repo)
  await server.connect(transport)
  await transport.handleRequest(req, res, req.body)
})

// GET (SSE stream) and DELETE (terminate) route by existing session id.
const bySession = async (req, res) => {
  const sessionId = header(req, 'mcp-session-id')
  if (!sessionId || !transports[sessionId]) {
    return res.status(400).send('Invalid or missing session ID')
  }
  return transports[sessionId].handleRequest(req, res)
}
app.get('/mcp', bySession)
app.delete('/mcp', bySession)

app.get('/', (_req, res) => {
  res.json({ name: 'tracker-mcp', transport: 'streamable-http', endpoint: '/mcp', ok: true })
})

app.listen(PORT, () => {
  console.error(`tracker-mcp: HTTP server listening on :${PORT} (POST /mcp)`)
})
