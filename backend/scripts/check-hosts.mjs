#!/usr/bin/env node
/**
 * check-hosts — lib/hosts.js, the one way the backend asks a host that an
 * account names: what it refuses before a byte is sent, that it connects only
 * to addresses it checked, and that it answers as fetch() does otherwise.
 * Every server here is on this machine; nothing leaves it, and no package is
 * needed.
 *
 *   node scripts/check-hosts.mjs     (npm run check runs it too)
 *   → exits 0 when every check passes
 */

import { createRequire } from 'node:module';
import http from 'node:http';
import net from 'node:net';
import { createHash } from 'node:crypto';
import { brotliCompressSync, Gunzip, gzipSync } from 'node:zlib';

const require = createRequire(import.meta.url);
const dns = require('dns');
const tls = require('tls');
delete process.env.PRIVATE_HOST_ORIGINS;
const H = require('../lib/hosts.js');

let failures = 0;
let checks = 0;
function ok(cond, what) {
  checks++;
  if (!cond) {
    failures++;
    console.error(`  ✗ ${what}`);
  }
}
const same = (a, b, what) => ok(JSON.stringify(a) === JSON.stringify(b), `${what}: ${JSON.stringify(a)}, not ${JSON.stringify(b)}`);
async function group(name, fn) {
  const before = failures;
  try {
    await fn();
  } catch (e) {
    failures++;
    console.error(`  ✗ ${name} threw: ${e.stack || e}${e?.cause ? `\n    ${e.cause.stack}` : ''}`);
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`);
}
const thrown = (work) => work().then(() => null, (e) => e);
const listening = (server) => new Promise((resolve) => { server.listen(0, '127.0.0.1', () => resolve(server.address().port)); });

/** `fn` with every name at `addresses`, and the lookups made. */
async function resolvingTo(addresses, fn) {
  const real = dns.lookup;
  const asked = [];
  dns.lookup = (name, options, done) => {
    asked.push(name);
    setImmediate(() => done(null, addresses.map((address) => ({ address, family: net.isIP(address) }))));
  };
  try {
    await fn(asked);
  } finally {
    dns.lookup = real;
  }
}

/** `fn` where a TLS connection goes to `port` here in the clear, and the addresses it would have gone to. */
async function connectingHere(port, fn) {
  const real = tls.connect;
  const to = [];
  tls.connect = (options) => {
    // As net.connect goes about it: a name through the lookup, an address straight.
    const at = options.host;
    const lookup = (name, how, done) => {
      const go = (err, found) => {
        if (err) return done(err);
        to.push(...found.map((a) => a.address));
        return how.all ? done(null, [{ address: '127.0.0.1', family: 4 }]) : done(null, '127.0.0.1', 4);
      };
      return net.isIP(at) ? go(null, [{ address: at }]) : options.lookup(at, { all: true }, go);
    };
    const socket = net.connect({ port, host: 'here', lookup });
    socket.on('connect', () => socket.emit('secureConnect'));
    return socket;
  };
  try {
    return await fn(to);
  } finally {
    tls.connect = real;
  }
}

await group('which addresses are public', () => {
  for (const a of ['8.8.8.8', '1.1.1.1', '93.184.216.34', '172.15.0.1', '172.32.0.1', '100.63.0.1', '100.128.0.1', '168.63.129.15', '2606:4700::1111', '2a00:1450:4001::200e']) {
    ok(H.isPublicAddress(a), `${a} is`);
  }
  for (const a of [
    '0.0.0.0', '10.1.2.3', '100.64.0.1', '100.100.100.200', '127.0.0.1', '127.9.9.9', '169.254.169.254', '172.16.0.1', '172.31.255.255',
    '192.0.0.192', '192.168.1.1', '198.18.0.1', '224.0.0.1', '255.255.255.255', '168.63.129.16', // metadata among them
    '::', '::1', '::ffff:127.0.0.1', '::ffff:8.8.8.8', '::127.0.0.1', '64:ff9b::7f00:1', 'fe80::1', 'fe80::1%en0', 'fc00::1', 'fd00:ec2::254',
    'fec0::1', 'ff02::1', '2001::1', '2001:db8::1', '2002:7f00:1::1', '3fff::1', '', 'localhost', '1.1', undefined,
  ]) ok(!H.isPublicAddress(a), `${a} is not`);
});

await group('what is refused is never asked, and says nothing of why', async () => {
  let met = 0;
  const server = net.createServer((s) => { met++; s.destroy(); });
  const port = await listening(server);
  const at = (host) => `https://${host}:${port}/xrpc/x`;
  for (const url of [
    at('127.0.0.1'), at('0x7f.1'), at('2130706433'), at('127.0.0.1.'), at('0.0.0.0'), at('localhost'), at('localhost.'), at('[::1]'), at('[::ffff:127.0.0.1]'),
    `http://127.0.0.1:${port}/`, `http://localhost:${port}/`, `https://a:b@localhost:${port}/`, `ftp://localhost:${port}/`, 'file:///etc/hosts', 'data:,x', 'nothing', '/x',
  ]) {
    for (const [name, ask] of Object.entries({ publicFetch: H.publicFetch, ownHostFetch: H.ownHostFetch })) {
      const e = await thrown(() => ask(url));
      ok(e instanceof TypeError && e.message === 'fetch failed' && e.status === 502, `${name} ${url}: ${e}`);
    }
  }
  same(met, 0, 'connections made');
  server.close();
});

await group('a name is asked only at the addresses it was checked at', async () => {
  const server = http.createServer((req, res) => res.end(req.headers.host));
  const port = await listening(server);
  await connectingHere(port, async (to) => {
    for (const bad of [['10.0.0.7'], ['169.254.169.254'], ['93.184.216.34', '127.0.0.1'], ['93.184.216.34', '::1'], ['::ffff:10.0.0.7'], []]) {
      await resolvingTo(bad, async () => {
        const e = await thrown(() => H.publicFetch('https://pds.example/x'));
        ok(e?.message === 'fetch failed' && !/10\.0|public/.test(e.message), `${bad}: ${e}`);
      });
    }
    same(to, [], 'connected to none of them');
    await resolvingTo(['93.184.216.34', '2606:4700::1111'], async (asked) => {
      same(await (await H.publicFetch('https://pds.example/x')).text(), 'pds.example', 'a public one answers');
      same([asked, to], [['pds.example'], ['93.184.216.34', '2606:4700::1111']], 'looked up once, connected to what that said');
      to.length = 0;
      ok(await thrown(() => H.publicFetch('https://pds.example:8443/x')), 'at a port of its own');
      same(to, [], 'is not asked');
      same(await (await H.ownHostFetch('https://pds.example:8443/x')).text(), 'pds.example:8443', 'the account’s own host is');
    });
    to.length = 0;
    same(await (await H.publicFetch('https://93.184.216.35/x')).text(), '93.184.216.35', 'a public address in place of a name');
    ok(await thrown(() => H.publicFetch('https://93.184.216.35:8443/x')), 'and at a port, not');
    same(to, ['93.184.216.35'], 'connected to it');
  });
  server.closeAllConnections();
  server.close();
});

await group('PRIVATE_HOST_ORIGINS: those origins exactly, and only while it says so', async () => {
  let met = 0;
  const server = http.createServer((req, res) => { met++; res.end('here'); });
  const port = await listening(server);
  const url = `http://127.0.0.1:${port}/x`;
  for (const other of ['', `http://127.0.0.1:${port + 1}`, `https://127.0.0.1:${port}`, 'http://127.0.0.1', `http://localhost:${port}`, '*', 'true']) {
    process.env.PRIVATE_HOST_ORIGINS = other;
    ok(await thrown(() => H.publicFetch(url)), `“${other}”`);
  }
  same(met, 0, 'asked');
  process.env.PRIVATE_HOST_ORIGINS = `https://a.test, http://127.0.0.1:${port}/`;
  same(await (await H.publicFetch(url)).text(), 'here', 'named');
  delete process.env.PRIVATE_HOST_ORIGINS;
  ok(await thrown(() => H.publicFetch(url)), 'and no longer');
  server.closeAllConnections();
  server.close();
});

await group('it answers as fetch() does', async () => {
  const sockets = new Set();
  let requests = 0;
  const big = Buffer.alloc(1_500_000, 'ab');
  const server = http.createServer(async (req, res) => {
    requests++;
    sockets.add(req.socket);
    const parts = [];
    for await (const p of req) parts.push(p);
    const body = Buffer.concat(parts);
    const said = JSON.stringify({ method: req.method, path: req.url, type: req.headers['content-type'], length: req.headers['content-length'], dpop: req.headers.dpop, accept: req.headers.accept, body: createHash('sha1').update(body).digest('hex') });
    const [, what] = req.url.split('/');
    if (what === 'gzip') return res.writeHead(200, { 'content-encoding': 'gzip', 'content-type': 'application/json' }).end(gzipSync(said));
    if (what === 'br') return res.writeHead(200, { 'content-encoding': 'br' }).end(brotliCompressSync(said));
    if (what === 'emptygzip') return res.writeHead(200, { 'content-encoding': 'gzip' }).end();
    if (what === '204') return res.writeHead(204).end();
    if (what === '304') return res.writeHead(304).end();
    if (what === '401') return res.writeHead(401, 'Nope', [['www-authenticate', 'DPoP error="use_dpop_nonce"'], ['DPoP-Nonce', 'n'], ['set-cookie', 'a=1'], ['set-cookie', 'b=2']].flat()).end(said);
    if (what === 'big') return res.end(big);
    if (what === 'endless') {
      const more = setInterval(() => res.write(Buffer.alloc(1_000_000)), 1);
      return res.on('close', () => clearInterval(more));
    }
    if (what === 'bomb') return res.writeHead(200, { 'content-encoding': 'gzip' }).end(gzipSync(Buffer.alloc(40_000_000)));
    if (what === 'badgzip') return res.writeHead(200, { 'content-encoding': 'gzip' }).end('not gzip');
    if (what === 'cut') { res.writeHead(200, { 'content-length': '100' }); res.write('half'); return setTimeout(() => res.destroy(), 20); }
    if (what === 'hang') return undefined;
    if (what === 'stall') return res.write('some');
    if (what === 'redirect') return res.writeHead(302, { location: '/elsewhere' }).end('moved');
    if (what === 'slow') return setTimeout(() => res.end(said), 4500);
    return res.writeHead(200, { 'content-type': 'application/json; charset=utf-8' }).end(said);
  });
  const port = await listening(server);
  const at = (p) => `http://127.0.0.1:${port}/${p}`;
  process.env.PRIVATE_HOST_ORIGINS = `http://127.0.0.1:${port}`;
  const both = async (what, input, init, but = {}) => {
    const read = async (ask) => {
      const r = await ask(typeof input === 'function' ? input() : input, init);
      return { status: r.status, ok: r.ok, text: r.statusText, type: r.headers.get('content-type'), nonce: r.headers.get('dpop-nonce'), auth: r.headers.get('www-authenticate'), cookies: r.headers.getSetCookie(), length: r.headers.get('content-length'), body: createHash('sha1').update(Buffer.from(await r.arrayBuffer())).digest('hex') };
    };
    same({ ...(await read(H.publicFetch)), ...but }, { ...(await read(fetch)), ...but }, what);
  };
  const sent = JSON.stringify({ words: 'día 日' });
  const post = { method: 'POST', headers: { 'content-type': 'application/json', dpop: 'proof' }, body: sent };
  await both('a GET', at('x?a=1&b=%20'), { headers: { accept: 'application/json' } });
  await both('a GET with no headers', at('x'));
  await both('a URL', () => new URL(at('x')));
  await both('a POST', at('x'), post);
  await both('a Request', () => new Request(at('x'), post));
  await both('a Request with more', () => new Request(at('x')), { method: 'POST', body: 'y' });
  await both('bytes', at('x'), { method: 'POST', headers: { 'content-type': 'image/jpeg' }, body: big });
  await both('a stream', () => new Request(at('x'), { method: 'POST', body: new Blob(['a', 'b']).stream(), duplex: 'half' }), undefined, { body: 'with its length, where fetch() sends it in chunks' });
  await both('a POST with nothing', at('x'), { method: 'POST' });
  await both('a HEAD', at('gzip'), { method: 'HEAD' });
  for (const p of ['gzip', 'br', 'emptygzip', '204', '304', '401', 'big']) await both(p, at(p));
  same((await H.publicFetch(at('redirect'), { redirect: 'manual' })).status, 302, 'a redirect, for who asks to see it');
  same((await (await H.publicFetch(at('401'))).clone().json()).method, 'GET', 'an answer read twice');

  for (const p of ['redirect', 'endless', 'bomb', 'badgzip', 'cut']) {
    const e = await thrown(async () => (await H.publicFetch(at(p))).text());
    ok(e?.message === 'fetch failed' && e.status === 502, `${p}: ${e}`);
  }
  // A few kilobytes can hold gigabytes: once refused, no more of them is unpacked.
  let unpacked = 0;
  const { push } = Gunzip.prototype;
  Gunzip.prototype.push = function (part, ...rest) {
    unpacked += part?.length || 0;
    return push.call(this, part, ...rest);
  };
  await thrown(() => H.publicFetch(at('bomb')));
  const untilRefused = unpacked;
  await new Promise((r) => setTimeout(r, 300));
  delete Gunzip.prototype.push;
  ok(untilRefused > 0 && unpacked - untilRefused < 1_000_000, `unpacked after the refusal: ${unpacked - untilRefused} bytes`);

  for (const p of ['redirect']) ok(await thrown(() => H.publicFetch(at(p), { redirect: 'error' })), 'nor one it was told to refuse');
  for (const p of ['hang', 'stall']) {
    const e = await thrown(() => H.publicFetch(at(p), { signal: AbortSignal.timeout(60) }));
    same(e?.name, 'TimeoutError', `${p}, until it is told to stop`);
  }
  const before = requests;
  same((await thrown(() => H.publicFetch(at('x'), { signal: AbortSignal.abort(new Error('stop')) })))?.message, 'stop', 'stopped before it began');
  same(requests, before, 'and never sent');
  ok(await thrown(() => H.publicFetch('http://127.0.0.1:1/')), 'an exempt origin is exact');

  sockets.clear();
  for (let i = 0; i < 5; i++) await (await H.publicFetch(at('x'))).text();
  same(sockets.size, 1, 'connections for five requests one after another');
  for (const s of sockets) s.destroy();
  same((await H.publicFetch(at('x'))).status, 200, 'a read over a connection the host closed');
  same((await (await H.publicFetch(at('slow'))).json()).path, '/slow', 'an answer longer than a connection is kept');
  delete process.env.PRIVATE_HOST_ORIGINS;
  server.closeAllConnections();
  server.close();
});

await group('a connection the host closed as it was used', async () => {
  let n = 0;
  const seen = [];
  // It answers the first request on a connection and resets it on the second.
  const server = net.createServer((s) => {
    let on = 0;
    s.on('error', () => {});
    s.on('data', (d) => {
      seen.push(String(d).split(' ')[0]);
      if (++on === 1) s.write('HTTP/1.1 200 OK\r\ncontent-length: 2\r\n\r\nok');
      else s.resetAndDestroy();
      n++;
    });
  });
  const port = await listening(server);
  process.env.PRIVATE_HOST_ORIGINS = `http://127.0.0.1:${port}`;
  const url = `http://127.0.0.1:${port}/`;
  await (await H.publicFetch(url)).text();
  same(await (await H.publicFetch(url)).text(), 'ok', 'a read is asked again');
  same([n, seen], [3, ['GET', 'GET', 'GET']], 'once');
  ok(await thrown(() => H.publicFetch(url, { method: 'POST', body: 'x' })), 'a write is not: it may have been made');
  same(n, 4, 'sent once');
  const rude = net.createServer((s) => { s.on('error', () => {}); s.on('data', () => s.write('HTTP/1.1 101 Switching\r\nupgrade: x\r\nconnection: upgrade\r\n\r\n')); });
  const other = await listening(rude);
  process.env.PRIVATE_HOST_ORIGINS = `http://127.0.0.1:${other}`;
  ok(await thrown(() => H.publicFetch(`http://127.0.0.1:${other}/`, { signal: AbortSignal.timeout(2000) })).then((e) => e && e.name !== 'TimeoutError'), 'one that answers with another protocol is no answer');
  delete process.env.PRIVATE_HOST_ORIGINS;
  server.close();
  rude.close();
});

await group('DID documents', async () => {
  const PLC = 'did:plc:ann';
  const saved = { fetch: globalThis.fetch, env: process.env.PLC_URL };
  const asked = [];
  let answer;
  globalThis.fetch = async (url, init) => { asked.push([String(url), init.redirect]); return answer(); };
  const json = (body, status = 200) => () => new Response(JSON.stringify(body), { status });
  try {
    answer = json({ id: PLC });
    same(await H.didDocument(PLC), { id: PLC }, 'the directory’s');
    process.env.PLC_URL = 'http://localhost:2582/';
    await H.didDocument(PLC);
    same(asked, [['https://plc.directory/did%3Aplc%3Aann', 'error'], ['http://localhost:2582/did%3Aplc%3Aann', 'error']], 'asked for there, or where the setting says');
    answer = json({}, 404);
    same(await H.didDocument(PLC), null, 'none');
    for (const [status, given] of [[410, 410], [500, 502], [401, 502]]) {
      answer = json({}, status);
      same((await thrown(() => H.didDocument(PLC)))?.status, given, `the directory’s ${status}`);
    }
    for (const doc of [{ id: 'did:plc:eve' }, [], null, 'x']) {
      answer = json(doc);
      ok(await thrown(() => H.didDocument(PLC)), `${JSON.stringify(doc)} is not theirs`);
    }
    const before = asked.length;
    for (const did of ['did:key:z', 'did:web:', 'did:web:a.test:users:x', 'did:web:a.test%2Fx', 'did:web:u%40a.test', 'did:web:%zz', 'did:web:a.test%3A8443', 'did:web:127.0.0.1', 'did:web:localhost%3A2583', 'did:web:[::1]']) {
      ok(await thrown(() => H.didDocument(did)), did);
    }
    same(asked.length, before, 'asked about none of those');
  } finally {
    globalThis.fetch = saved.fetch;
    if (saved.env === undefined) delete process.env.PLC_URL;
    else process.env.PLC_URL = saved.env;
  }

  const server = http.createServer((req, res) => {
    const did = `did:web:127.0.0.1%3A${server.address().port}`;
    if (req.url !== '/.well-known/did.json') return res.writeHead(500).end();
    return res.end(JSON.stringify({ id: did, service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: `http://127.0.0.1:${server.address().port}` }] }));
  });
  const port = await listening(server);
  process.env.PRIVATE_HOST_ORIGINS = `http://127.0.0.1:${port}`;
  same(H.pdsIn(await H.didDocument(`did:web:127.0.0.1%3A${port}`)), `http://127.0.0.1:${port}`, 'a did:web on this machine, named in the setting');
  delete process.env.PRIVATE_HOST_ORIGINS;
  server.closeAllConnections();
  server.close();

  const doc = (serviceEndpoint, more = {}) => ({ id: PLC, service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint, ...more }] });
  same(H.pdsIn(doc('https://pds.example/')), 'https://pds.example', 'its host');
  same(H.pdsIn(doc('https://pds.example:8443', { id: `${PLC}#atproto_pds` })), 'https://pds.example:8443', 'with its port');
  same(H.pdsIn(doc('https://pds.example', { id: '#other' })), 'https://pds.example', 'by its type');
  for (const endpoint of ['https://u:p@pds.example', 'https://u@pds.example', 'ftp://pds.example', 'pds.example', '', null, { uri: 'https://pds.example' }]) {
    same(H.pdsIn(doc(endpoint)), null, JSON.stringify(endpoint));
  }
  same([H.pdsIn(null), H.pdsIn({ id: PLC }), H.pdsIn({ id: PLC, service: [null, 'x'] })], [null, null, null], 'none');
});

console.log(`${checks} checks, ${failures} failed`);
process.exit(failures ? 1 : 0);
