// outbound.js
// The host rules for every request the consumer makes to a host a DID
// document names: a read-back and backfill.js (repo.js) and the sweep of the
// remembered accounts (accounts.js) call the DID's did:web host and the PDS
// its `#atproto_pds` entry names. Anyone can write those, so a request goes
// out only when:
//   * the URL is https on the default port, with no user or password;
//   * its host is a DNS name with a dot, not an IP literal in any spelling,
//     not localhost and not under a local suffix (.local, .internal, …);
//   * every address the name resolves to is public: no loopback, private,
//     link-local (169.254/16, fe80::/10), CGNAT, multicast or reserved
//     address, and no IPv6 form that carries one (mapped, NAT64, 6to4);
//   * a redirect is not followed, and a body over 5 MB is refused.
// These are the backend's rules (backend/lib/config.js#outboundUrl,
// lib/spaces.js#safeFetch). The request resolves the name again itself, so a
// name whose answer changes in between (DNS rebinding) still has to pass TLS
// for that name on port 443 to reach anything.
//
// ALLOW_INSECURE_REPO_HOSTS=true lifts them (http, a port, localhost,
// private addresses) for a local PDS in development only; it is ignored when
// NODE_ENV is production. resolver.js's handle checks (the DID document's
// claim, a handle's /.well-known/atproto-did) go through them too.

import dns from 'node:dns';
import net from 'node:net';
import { config } from './config.js';
import { logger } from './logger.js';

export const OUTBOUND_MAX_BYTES = 5 * 1024 * 1024;
const LOOKUP_TTL_MS = 5 * 60 * 1000;
const LOOKUP_MAX = 2000;

/** A request the consumer won't make, or one that didn't complete, as a code. */
export class OutboundError extends Error {
  constructor(code, message) {
    super(message || code);
    this.name = 'OutboundError';
    this.code = code; // 'blocked-host' | 'unreachable' | 'timeout' | 'too-large'
  }
}

// ---- the URL --------------------------------------------------------------------

const LOCAL_SUFFIXES = ['.localhost', '.local', '.internal', '.lan', '.home.arpa', '.localdomain', '.onion'];

function isIpLiteral(hostname) {
  const h = String(hostname || '').toLowerCase();
  if (h.startsWith('[') || h.includes(':')) return true; // IPv6
  // Dotted, short (127.1), hex (0x7f.1) and plain-integer IPv4 forms all
  // parse as an address in WHATWG URL; any name of only digits, dots and hex
  // marks is treated as one.
  if (/^[0-9.]+$/.test(h)) return true;
  if (/^(0x[0-9a-f]*\.?)+$/.test(h)) return true;
  return false;
}

/** Pure: the URL if a request may go to it, else null. */
export function outboundUrl(raw, { allowInsecure = config.allowInsecureRepoHosts } = {}) {
  let url;
  try {
    url = raw instanceof URL ? new URL(raw.href) : new URL(String(raw));
  } catch {
    return null;
  }
  if (url.username || url.password) return null;
  if (allowInsecure) return url.protocol === 'https:' || url.protocol === 'http:' ? url : null;
  if (url.protocol !== 'https:') return null;
  if (url.port !== '') return null;
  // A trailing dot names the same host ("localhost." is localhost).
  const host = url.hostname.toLowerCase().replace(/\.+$/, '');
  if (!host || isIpLiteral(host)) return null;
  if (!host.includes('.')) return null; // a single label is local
  if (host === 'localhost' || LOCAL_SUFFIXES.some((s) => host.endsWith(s))) return null;
  return url;
}

// ---- the addresses ----------------------------------------------------------------

/** An IPv6 address as its eight 16-bit groups (a dotted IPv4 tail folded in), or null. */
function ipv6Groups(ip) {
  let h = String(ip).toLowerCase().split('%')[0];
  const tail = h.match(/^(.*:)(\d+\.\d+\.\d+\.\d+)$/);
  if (tail) {
    if (net.isIP(tail[2]) !== 4) return null;
    const [a, b, c, d] = tail[2].split('.').map(Number);
    h = `${tail[1]}${((a << 8) | b).toString(16)}:${((c << 8) | d).toString(16)}`;
  }
  const halves = h.split('::');
  if (halves.length > 2) return null;
  const part = (s) => (s ? s.split(':') : []);
  const head = part(halves[0]);
  const rest = halves.length === 2 ? part(halves[1]) : [];
  const fill = halves.length === 2 ? 8 - head.length - rest.length : 0;
  if (fill < 0 || (halves.length === 1 && head.length !== 8)) return null;
  const groups = [...head, ...Array(fill).fill('0'), ...rest].map((g) => (/^[0-9a-f]{1,4}$/.test(g) ? parseInt(g, 16) : NaN));
  return groups.length === 8 && groups.every(Number.isInteger) ? groups : null;
}

const v4Of = (hi, lo) => `${hi >> 8}.${hi & 0xff}.${lo >> 8}.${lo & 0xff}`;

/** An address no request may reach: loopback, private, link-local, CGNAT, multicast, reserved. */
export function isPrivateAddress(ip) {
  const v = net.isIP(ip);
  if (v === 4) {
    const [a, b, c] = ip.split('.').map(Number);
    if (a === 0 || a === 10 || a === 127) return true;
    if (a === 100 && b >= 64 && b <= 127) return true;
    if (a === 169 && b === 254) return true;
    if (a === 172 && b >= 16 && b <= 31) return true;
    if (a === 192 && b === 168) return true;
    if (a === 192 && b === 0 && (c === 0 || c === 2)) return true;
    if (a === 198 && (b === 18 || b === 19)) return true;
    if (a === 198 && b === 51 && c === 100) return true;
    if (a === 203 && b === 0 && c === 113) return true;
    if (a >= 224) return true;
    return false;
  }
  if (v === 6) {
    const g = ipv6Groups(ip);
    if (!g) return true;
    const zeros = (from, to) => g.slice(from, to).every((x) => x === 0);
    if (zeros(0, 5)) {
      // ::/96 (unspecified, loopback, IPv4-compatible) and ::ffff:0:0/96 (IPv4-mapped)
      if (g[5] === 0) return true;
      if (g[5] === 0xffff) return isPrivateAddress(v4Of(g[6], g[7]));
    }
    if (zeros(0, 4) && g[4] === 0xffff && g[5] === 0) return true; // ::ffff:0:a.b.c.d (SIIT)
    if (g[0] === 0x64 && g[1] === 0xff9b) return zeros(2, 6) ? isPrivateAddress(v4Of(g[6], g[7])) : true; // NAT64
    if (g[0] === 0x2002) return isPrivateAddress(v4Of(g[1], g[2])); // 6to4
    if (g[0] === 0x2001 && g[1] === 0) return true; // Teredo
    if (g[0] === 0x2001 && g[1] === 0xdb8) return true; // documentation
    if (g[0] === 0x100 && zeros(1, 4)) return true; // discard
    if ((g[0] & 0xfe00) === 0xfc00) return true; // fc00::/7 unique local
    if ((g[0] & 0xffc0) === 0xfe80) return true; // fe80::/10 link-local
    if ((g[0] & 0xffc0) === 0xfec0) return true; // fec0::/10 site-local
    if ((g[0] & 0xff00) === 0xff00) return true; // multicast
    return false;
  }
  return true; // not an address at all: refuse
}

async function systemLookup(hostname) {
  const out = await dns.promises.lookup(hostname, { all: true, verbatim: true });
  return out.map((r) => r.address);
}
let lookup = systemLookup;
const lookups = new Map(); // hostname -> { addresses, at }

/** For tests: answer address lookups with `fn(hostname)` (null: the system's). */
export function _setAddressLookup(fn) {
  lookup = fn || systemLookup;
  lookups.clear();
}

function untilAborted(promise, signal) {
  if (signal.aborted) return Promise.reject(new OutboundError('timeout'));
  return new Promise((resolve, reject) => {
    const onAbort = () => reject(new OutboundError('timeout'));
    signal.addEventListener('abort', onAbort, { once: true });
    promise.then(
      (v) => (signal.removeEventListener('abort', onAbort), resolve(v)),
      (e) => (signal.removeEventListener('abort', onAbort), reject(e)),
    );
  });
}

/** Refuse a name that resolves to no address or to any private one (answers cached a few minutes). */
async function assertPublicHost(hostname, signal) {
  const hit = lookups.get(hostname);
  let addresses = hit && Date.now() - hit.at < LOOKUP_TTL_MS ? hit.addresses : null;
  if (!addresses) {
    try {
      addresses = await untilAborted(Promise.resolve().then(() => lookup(hostname)), signal);
    } catch (err) {
      if (err instanceof OutboundError) throw err;
      throw new OutboundError('unreachable', `could not resolve ${hostname}`);
    }
    if (lookups.size >= LOOKUP_MAX) lookups.clear();
    lookups.set(hostname, { addresses, at: Date.now() });
  }
  if (!addresses?.length || addresses.some(isPrivateAddress)) {
    throw new OutboundError('blocked-host', `${hostname} resolves to an address the consumer won't call`);
  }
}

// ---- the request ------------------------------------------------------------------

async function readCapped(res, max) {
  const declared = Number(res.headers?.get?.('content-length'));
  if (Number.isFinite(declared) && declared > max) throw new OutboundError('too-large');
  if (!res.body || typeof res.body.getReader !== 'function') {
    const text = await res.text();
    if (Buffer.byteLength(text) > max) throw new OutboundError('too-large');
    return text;
  }
  const reader = res.body.getReader();
  const chunks = [];
  let total = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.byteLength;
    if (total > max) {
      try {
        await reader.cancel();
      } catch {
        /* the body is dropped either way */
      }
      throw new OutboundError('too-large');
    }
    chunks.push(Buffer.from(value));
  }
  return Buffer.concat(chunks).toString('utf8');
}

/**
 * GET `rawUrl` under the host rules. Resolves `{ status, ok, json, text }`
 * (json null when the body isn't JSON; a redirect is an answer that isn't ok, not
 * followed); throws OutboundError when the request may not be made
 * ('blocked-host') or doesn't complete ('unreachable', 'timeout',
 * 'too-large'). The timeout bounds the lookup, the request and the body together.
 */
export async function getGuarded(rawUrl, { timeoutMs, headers = {}, maxBytes = OUTBOUND_MAX_BYTES } = {}) {
  const allowInsecure = config.allowInsecureRepoHosts;
  const url = outboundUrl(rawUrl, { allowInsecure });
  // Quoted: a DID document's text reaches the log, and must not start a line of its own.
  if (!url) throw new OutboundError('blocked-host', `the consumer won't call ${JSON.stringify(String(rawUrl).slice(0, 200))}`);
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  const { signal } = controller;
  try {
    if (!allowInsecure) await assertPublicHost(url.hostname.toLowerCase().replace(/\.+$/, ''), signal);
    let res;
    try {
      res = await untilAborted(fetch(url.href, { signal, redirect: 'manual', headers }), signal);
    } catch (err) {
      throw err instanceof OutboundError ? err : new OutboundError(signal.aborted ? 'timeout' : 'unreachable', String(err?.message || err));
    }
    let text;
    try {
      text = await untilAborted(readCapped(res, maxBytes), signal);
    } catch (err) {
      throw err instanceof OutboundError ? err : new OutboundError(signal.aborted ? 'timeout' : 'unreachable', String(err?.message || err));
    }
    let json = null;
    if (text) {
      try {
        json = JSON.parse(text);
      } catch {
        json = null;
      }
    }
    return { status: res.status, ok: res.ok, json, text };
  } finally {
    clearTimeout(timer);
  }
}

if (config.allowInsecureRepoHosts) {
  logger.warn('ALLOW_INSECURE_REPO_HOSTS is on: read-backs may call http, ports, localhost and private addresses (development only)');
}
if (config.insecureRepoHostsIgnored) {
  logger.warn('ALLOW_INSECURE_REPO_HOSTS is ignored in production: the host rules stay on');
}
