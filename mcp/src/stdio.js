#!/usr/bin/env node
// Local (stdio) entrypoint — the mode you configure in Claude Desktop / Claude
// Code. Authenticates once from environment variables and serves over stdio.
//
//   ATPROTO_IDENTIFIER   your handle or DID (e.g. alice.bsky.social)
//   ATPROTO_APP_PASSWORD an app password (NOT your main password)
//   ATPROTO_SERVICE      optional PDS/entryway URL (default https://bsky.social)
//   TRACKER_TIMEZONE     optional IANA tz for "today" (default UTC)

import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js'
import { buildServer } from './server.js'
import { TrackerRepo } from './atproto.js'

async function main() {
  const identifier = process.env.ATPROTO_IDENTIFIER
  const password = process.env.ATPROTO_APP_PASSWORD
  const service = process.env.ATPROTO_SERVICE
  const timezone = process.env.TRACKER_TIMEZONE || 'UTC'

  if (!identifier || !password) {
    console.error(
      'tracker-mcp: set ATPROTO_IDENTIFIER and ATPROTO_APP_PASSWORD (create an app password in your account settings).',
    )
    process.exit(1)
  }

  // Log in lazily on first tool call, then reuse the session for the process.
  let repoPromise = null
  const getRepo = () => {
    if (!repoPromise) {
      repoPromise = TrackerRepo.login({ service, identifier, password, timezone }).catch((e) => {
        repoPromise = null // allow a retry on the next call
        throw e
      })
    }
    return repoPromise
  }

  const server = buildServer(getRepo)
  const transport = new StdioServerTransport()
  await server.connect(transport)
  console.error('tracker-mcp: ready (stdio)')
}

main().catch((e) => {
  console.error('tracker-mcp: fatal', e)
  process.exit(1)
})
