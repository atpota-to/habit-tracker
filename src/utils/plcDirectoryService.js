// PLC directory selection. Resolves did:plc identities into DID documents.
// Defaults to the canonical plc.directory; user-configurable via localStorage.
// Never hardcode plc.directory at call sites — go through getPlcDirectoryUrl().

import { earlyFetch } from './earlyFetch.js'

const DEFAULT_PLC_DIRECTORY_URL = 'https://plc.directory'
const PLC_KEY = 'tracker-plc-directory-url'

export function getPlcDirectoryUrl() {
  try {
    const v = localStorage.getItem(PLC_KEY)
    if (v) return v.replace(/\/+$/, '')
  } catch {}
  return DEFAULT_PLC_DIRECTORY_URL
}

export function setPlcDirectoryUrl(url) {
  try {
    if (url) localStorage.setItem(PLC_KEY, url.replace(/\/+$/, ''))
    else localStorage.removeItem(PLC_KEY)
  } catch {}
}

export function buildPlcDirectoryUrl(did, subPath = '') {
  const base = getPlcDirectoryUrl()
  const suffix = subPath ? `/${subPath.replace(/^\/+/, '')}` : ''
  return `${base}/${encodeURIComponent(did)}${suffix}`
}

export async function fetchFromPlcDirectory(did, { subPath = '', signal } = {}) {
  const url = buildPlcDirectoryUrl(did, subPath)
  const res = await (signal ? fetch(url, { signal }) : earlyFetch(url))
  if (!res.ok) throw new Error(`PLC directory lookup failed: HTTP ${res.status}`)
  return res.json()
}
