/**
 * Asking a host that an account names: its PDS, a space's host, its did:web.
 *
 * It is a stranger's word, and this server may stand where the internet
 * doesn't reach. So only https, only at an address the whole internet can
 * reach, no credentials in the address, no redirects, and an answer that never
 * ends is cut off. What a name resolves to is checked as it is connected to
 * (a lookup before that may have said something else).
 * jetstream-consumer/src/hosts.js is the same for the worker.
 *
 * PRIVATE_HOST_ORIGINS (off by default) names the origins asked whatever they
 * are, for a PDS on your own machine: exact, comma-separated, as
 * `http://localhost:2583`.
 */

const dns = require('dns');
const http = require('http');
const https = require('https');
const net = require('net');
const zlib = require('zlib');

const MAX_BYTES = 10_000_000; // more than a function may answer with
const CONNECT_MS = 10 * 1000; // fetch()'s own
const DID_MS = 5000;

/* ── Which addresses are public ──────────────────────────────────────────── */

const closed = new net.BlockList();
for (const range of [
  '0.0.0.0/8', '10.0.0.0/8', '100.64.0.0/10', '127.0.0.0/8', '169.254.0.0/16', '172.16.0.0/12', '192.0.0.0/24',
  '192.0.2.0/24', '192.88.99.0/24', '192.168.0.0/16', '198.18.0.0/15', '198.51.100.0/24', '203.0.113.0/24',
  '224.0.0.0/4', '240.0.0.0/4',
  '168.63.129.16/32', // Azure's own, to the machines it hosts
]) closed.addSubnet(range.split('/')[0], Number(range.split('/')[1]), 'ipv4');
// The only IPv6 there is on the internet, less what leads elsewhere. An IPv4
// address written as one (::ffff:127.0.0.1, 64:ff9b::7f00:1) is outside it.
const open6 = new net.BlockList();
open6.addSubnet('2000::', 3, 'ipv6');
const closed6 = new net.BlockList();
for (const [at, bits] of [['2001::', 23], ['2001:db8::', 32], ['2002::', 16], ['3fff::', 20]]) closed6.addSubnet(at, bits, 'ipv6');

function isPublicAddress(address) {
  const family = net.isIP(address);
  if (family === 4) return !closed.check(address, 'ipv4');
  return family === 6 && !address.includes('%') && open6.check(address, 'ipv6') && !closed6.check(address, 'ipv6');
}

/** The addresses of a name, as a connection asks for them, refused unless every one is public. */
function publicLookup(name, options, done) {
  dns.lookup(name, { ...options, all: true }, (err, found) => {
    if (err) return done(err);
    if (!found.length || found.some((a) => !isPublicAddress(a.address))) return done(new Error(`${name} is not at a public address`));
    return options.all ? done(null, found) : done(null, found[0].address, found[0].family);
  });
}

/* ── One request ─────────────────────────────────────────────────────────── */

const isExempt = (origin) => (process.env.PRIVATE_HOST_ORIGINS || '').split(',').some((o) => o.trim().replace(/\/+$/, '') === origin);

function mayAsk(url, anyPort) {
  if (isExempt(url.origin)) return true;
  const name = url.hostname.replace(/^\[|\]$/g, '');
  // An address in place of a name never goes through the lookup.
  return url.protocol === 'https:' && !url.username && !url.password && (anyPort || !url.port) && (!net.isIP(name) || isPublicAddress(name));
}

// Kept as long as fetch() keeps them, and an exempt origin's apart from the rest.
const kept = { keepAlive: true, timeout: 4000 };
const agents = { public: new https.Agent(kept), 'https:': new https.Agent(kept), 'http:': new http.Agent(kept) };

// As lenient about where a body ends as fetch(), and an empty one is empty.
const { Z_SYNC_FLUSH, BROTLI_OPERATION_FLUSH } = zlib.constants;
const gunzip = () => zlib.createGunzip({ flush: Z_SYNC_FLUSH, finishFlush: Z_SYNC_FLUSH });
const unbrotli = () => zlib.createBrotliDecompress({ flush: BROTLI_OPERATION_FLUSH, finishFlush: BROTLI_OPERATION_FLUSH });
const DECODERS = { gzip: gunzip, 'x-gzip': gunzip, br: unbrotli };
const REDIRECTS = [301, 302, 303, 307, 308];
const NO_BODY = [204, 205, 304];

function send(request, url, body) {
  return new Promise((resolve, reject) => {
    const headers = { accept: '*/*', 'user-agent': 'node', ...Object.fromEntries(request.headers), 'accept-encoding': 'gzip, br' };
    if (body) headers['content-length'] = String(body.length);
    const req = (url.protocol === 'http:' ? http : https).request(url, {
      method: request.method,
      headers,
      ...(isExempt(url.origin) ? { agent: agents[url.protocol] } : { agent: agents.public, lookup: publicLookup }),
    });
    const connecting = setTimeout(() => fail(new Error('No connection in time')), CONNECT_MS);
    let isOver = false;
    let isAnswered = false;
    let unpacking = null;
    const { signal } = request;
    const stop = () => fail(signal.reason);
    function over() {
      isOver = true;
      clearTimeout(connecting);
      signal.removeEventListener('abort', stop);
    }
    function fail(error) {
      if (isOver) return;
      over();
      req.destroy();
      unpacking?.destroy(); // or it goes on with what it has: a little can be gigabytes
      if (req.reusedSocket && error?.code === 'ECONNRESET') error.stale = true;
      reject(error);
    }
    signal.addEventListener('abort', stop);
    req.on('error', fail);
    req.on('close', () => { if (!isAnswered) fail(new Error('The connection closed')); });
    req.on('socket', (socket) => {
      if (req.reusedSocket) clearTimeout(connecting);
      else socket.once(url.protocol === 'https:' ? 'secureConnect' : 'connect', () => clearTimeout(connecting));
    });
    req.on('response', (res) => {
      isAnswered = true;
      if (REDIRECTS.includes(res.statusCode) && request.redirect !== 'manual') return fail(new Error('A redirect'));
      const bare = request.method === 'HEAD' || NO_BODY.includes(res.statusCode);
      const decode = bare ? null : DECODERS[(res.headers['content-encoding'] || '').trim().toLowerCase()];
      if (decode) unpacking = res.pipe(decode());
      const stream = unpacking || res;
      const parts = [];
      let size = 0;
      res.on('error', fail);
      if (decode) stream.on('error', fail);
      stream.on('data', (part) => {
        size += part.length;
        if (size > MAX_BYTES) fail(new Error('An answer too large'));
        else parts.push(part);
      });
      stream.on('end', () => {
        try {
          const given = new Headers();
          for (let i = 0; i < res.rawHeaders.length; i += 2) given.append(res.rawHeaders[i], res.rawHeaders[i + 1]);
          resolve(new Response(bare ? null : Buffer.concat(parts), { status: res.statusCode, statusText: res.statusMessage, headers: given }));
          over();
        } catch (e) {
          fail(e);
        }
      });
    });
    req.end(body || undefined);
  });
}

async function ask(input, init, anyPort) {
  const failed = (cause) => Object.assign(new TypeError('fetch failed', { cause }), { status: 502 });
  let request;
  try {
    request = new Request(input, init); // refuses credentials, and what is no address
  } catch (e) {
    throw failed(e);
  }
  const url = new URL(request.url);
  // The same words whatever it was: what a name leads to in here is nobody's to learn.
  if (!mayAsk(url, anyPort)) throw failed(new Error('Not a public https host'));
  const body = request.body ? Buffer.from(await request.arrayBuffer()) : null;
  for (let again = request.method === 'GET' || request.method === 'HEAD'; ; again = false) {
    request.signal.throwIfAborted();
    try {
      return await send(request, url, body);
    } catch (e) {
      if (request.signal.aborted) throw request.signal.reason;
      // A kept connection the host had just closed.
      if (!e?.stale || !again) throw failed(e);
    }
  }
}

/** fetch(), to a host that somebody names. */
const publicFetch = (input, init) => ask(input, init, false);

/** The same at any port: the host of the account asking, which it may run at one. */
const ownHostFetch = (input, init) => ask(input, init, true);

/* ── DID documents ───────────────────────────────────────────────────────── */

const isObject = (v) => typeof v === 'object' && v !== null && !Array.isArray(v);

/**
 * An account's DID document as it is now, null when there is none. The
 * directory's 410, for a DID that was ended, is thrown with its `status`.
 */
async function didDocument(did, { signal = AbortSignal.timeout(DID_MS) } = {}) {
  const init = { signal, redirect: 'error', headers: { accept: 'application/did+ld+json,application/json' } };
  let res;
  if (did.startsWith('did:web:')) {
    const at = decodeURIComponent(did.slice('did:web:'.length));
    if (!/^[a-z0-9.-]+(:\d+)?$/i.test(at)) throw new Error(`Not a DID this app can read: ${did}`);
    res = await publicFetch(`${isExempt(`http://${at}`) ? 'http' : 'https'}://${at}/.well-known/did.json`, init);
    if (!res.ok) return null;
  } else if (did.startsWith('did:plc:')) {
    const directory = (process.env.PLC_URL || 'https://plc.directory').replace(/\/+$/, '');
    res = await fetch(`${directory}/${encodeURIComponent(did)}`, init);
    if (res.status === 404) return null;
    if (!res.ok) throw Object.assign(new Error(`The DID directory answered ${res.status}`), { status: res.status === 410 ? 410 : 502 });
  } else {
    throw new Error(`Not a DID this app can read: ${did}`);
  }
  const doc = await res.json();
  if (!isObject(doc) || doc.id !== did) throw new Error(`Not the document of ${did}`);
  return doc;
}

/** Where a service of a DID document is, by its id or its type: an origin, or null. */
function serviceOrigin(doc, id, type) {
  const services = Array.isArray(doc?.service) ? doc.service : [];
  const endpoint = services.find((s) => s?.id === id || s?.id === `${doc.id}${id}` || s?.type === type)?.serviceEndpoint;
  if (typeof endpoint !== 'string') return null;
  try {
    const url = new URL(endpoint);
    return /^https?:$/.test(url.protocol) && !url.username && !url.password ? url.origin : null;
  } catch {
    return null;
  }
}

/** An account's host, from its DID document, or null. */
const pdsIn = (doc) => serviceOrigin(doc, '#atproto_pds', 'AtprotoPersonalDataServer');

module.exports = { isPublicAddress, publicFetch, ownHostFetch, didDocument, serviceOrigin, pdsIn };
