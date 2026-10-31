// Where the hosted (HTTP) server may send requests. A client names its PDS in
// the x-atproto-service header, and the session it gets back names a PDS of
// its own (the didDoc's #atproto_pds), so both come from whoever connects.
// Without a guard the host would POST to any address it can reach, including
// its own network, and relay the error text back. So every request the
// server's AtpAgent makes goes through guardedFetch: https only, on the
// default port, to a host name (not an IP) that resolves only to public
// addresses, with redirects refused.
//
// The DNS check runs before fetch makes its own lookup, so a host that
// answers differently the second time (DNS rebinding) gets past it. https is
// what holds then: a server on an inner address can't show a certificate for
// the public name, so the TLS handshake fails before any request is sent.
// Stdio mode does not use this: there the person sets ATPROTO_SERVICE
// themselves.

import dns from 'node:dns'
import { BlockList, isIP } from 'node:net'

// Addresses that are not on the public internet.
const V4_PRIVATE = [
  ['0.0.0.0', 8], // "this network"
  ['10.0.0.0', 8],
  ['100.64.0.0', 10], // carrier-grade NAT
  ['127.0.0.0', 8],
  ['169.254.0.0', 16], // link-local, cloud metadata
  ['172.16.0.0', 12],
  ['192.0.0.0', 24],
  ['192.0.2.0', 24], // documentation
  ['192.88.99.0', 24],
  ['192.168.0.0', 16],
  ['198.18.0.0', 15], // benchmarking
  ['198.51.100.0', 24],
  ['203.0.113.0', 24],
  ['224.0.0.0', 4], // multicast
  ['240.0.0.0', 4], // reserved and broadcast
]
const V6_PRIVATE = [
  ['::', 128],
  ['::1', 128],
  ['100::', 64], // discard
  ['2001:db8::', 32], // documentation
  ['64:ff9b:1::', 48], // local-use NAT64
  ['fc00::', 7], // unique local
  ['fe80::', 10], // link-local
  ['ff00::', 8], // multicast
]

const PRIVATE = new BlockList()
for (const [net, bits] of V4_PRIVATE) {
  PRIVATE.addSubnet(net, bits, 'ipv4')
  // The same range reached through well-known NAT64 (64:ff9b::/96). IPv4-mapped
  // IPv6 (::ffff:a.b.c.d) is already matched against the IPv4 rules.
  const [a, b, c, d] = net.split('.').map(Number)
  const hex = `${((a << 8) | b).toString(16)}:${((c << 8) | d).toString(16)}`
  PRIVATE.addSubnet(`64:ff9b::${hex}`, 96 + bits, 'ipv6')
}
for (const [net, bits] of V6_PRIVATE) PRIVATE.addSubnet(net, bits, 'ipv6')

export function isPublicAddress(address) {
  const family = isIP(address)
  if (family === 4) return !PRIVATE.check(address, 'ipv4')
  if (family === 6) return !PRIVATE.check(address, 'ipv6')
  return false
}

export class ServiceNotAllowed extends Error {}

const POLICY = 'must be an https URL on a public host, like https://bsky.social'

// The URL checks that need no network: https, no credentials, the default
// port, and a dotted host name that isn't an IP address or a local name.
export function checkServiceUrl(raw) {
  let url
  try {
    url = new URL(String(raw))
  } catch {
    throw new ServiceNotAllowed(`The PDS address ${POLICY}.`)
  }
  const host = url.hostname.toLowerCase().replace(/\.$/, '')
  const bare = host.replace(/^\[|\]$/g, '')
  if (
    url.protocol !== 'https:' ||
    url.username ||
    url.password ||
    url.port !== '' ||
    isIP(bare) ||
    !host.includes('.') ||
    host === 'localhost' ||
    /\.(localhost|local|internal|home\.arpa)$/.test(host)
  ) {
    throw new ServiceNotAllowed(`The PDS address ${POLICY}.`)
  }
  return url
}

// A host is allowed when every address it resolves to is public. Answers are
// kept for a minute so a tool call's several requests share one lookup.
const verdicts = new Map()
const VERDICT_MS = 60_000

export async function assertPublicHost(hostname) {
  const now = Date.now()
  const hit = verdicts.get(hostname)
  if (hit && now - hit < VERDICT_MS) return
  let addrs
  try {
    addrs = await dns.promises.lookup(hostname, { all: true, verbatim: true })
  } catch {
    throw new ServiceNotAllowed(`The PDS host ${hostname} could not be found.`)
  }
  if (!addrs.length || !addrs.every((a) => isPublicAddress(a.address))) {
    throw new ServiceNotAllowed(`The PDS address ${POLICY}.`)
  }
  if (verdicts.size > 1000) verdicts.clear()
  verdicts.set(hostname, now)
}

// Both checks, for the address a client sends.
export async function assertServiceAllowed(raw) {
  const url = checkServiceUrl(raw)
  await assertPublicHost(url.hostname)
  return url
}

// A fetch for AtpAgent that applies the checks to every request it makes and
// refuses redirects (a public host could otherwise bounce a request inward).
export async function guardedFetch(input, init) {
  const req = new Request(input, init)
  await assertServiceAllowed(req.url)
  return globalThis.fetch(new Request(req, { redirect: 'error' }))
}
