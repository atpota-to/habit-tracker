/**
 * The gate: what stands in front of the group host for the calls that give a
 * group an address or a name (D-48; README.md, "Names nobody may take").
 *
 * group-host's own rule is a list of whole addresses nobody may take. This adds
 * the rest, in names.cjs, and how many groups one person may start in a day. It
 * has to be here, and not only in our app's server, because anyone may start a
 * group on this host from any app or from its console.
 *
 *   caddy   -> gate -> host     the calls names.cjs lists (Caddyfile, "gate")
 *   console -> gate -> host     everything the console asks the host
 *
 * It reads those calls and passes every other one on as it came. It knows none
 * of the host's secrets and opens no account's data: who someone is, is the
 * host's to check.
 *
 * It also answers one question of its own, GET /gate/census, for whoever holds
 * its key (our app's server): how many people are in each group here, as
 * census.sh last counted them into a file (README.md, "Counting the groups").
 *
 * Node alone, no packages: it runs in group-host's own image, which has one.
 *
 *   GROUP_HOST       where the host answers               http://host:2600
 *   PORT                                                   2602
 *   NEW_GROUPS_PER_DAY   0: no limit                       5
 *   OPERATORS        DIDs the rules don't hold, comma-separated
 *   CENSUS_KEY       who may read the count; empty: nobody
 *   CENSUS_FILE      the count                            /census/census.json
 */

'use strict';

const { createHash, timingSafeEqual } = require('node:crypto');
const { readFile } = require('node:fs/promises');
const http = require('node:http');
const net = require('node:net');
const { setTimeout: wait } = require('node:timers/promises');
const { checkAddress, checkCall, CALLS, STARTS } = require('./names.cjs');

const CHECK_ADDRESS = 'org.atgrp.internal.checkAddress';
const HEALTH = '/gate/health';
const CENSUS = '/gate/census';
// A key shorter than this could be guessed at, so it opens nothing.
const KEY_LEAST = 32;
const DAY = 24 * 60 * 60 * 1000;
// The host takes a million bytes of records in one call; a group moving here
// brings a little more.
const BODY_MOST = 5 * 1024 * 1024;
// How long a call waits for the host to come back from a restart.
const PATIENCE = 20_000;
// What is between two machines, and not part of what is asked.
const HOP = new Set(['connection', 'keep-alive', 'proxy-connection', 'te', 'trailer', 'transfer-encoding', 'upgrade', 'expect']);

class Refusal extends Error {
  constructor(status, error, message, headers = {}) {
    super(message);
    Object.assign(this, { status, error, headers });
  }
}

// By its name in lower case: every method the gate has something to say about.
const METHODS = new Map([...Object.keys(CALLS), CHECK_ADDRESS].map((m) => [m.toLowerCase(), m]));

/**
 * Which of those a URL asks for, or null. Read as loosely as any server might
 * (escapes, another case, doubled slashes), since one this missed would go by
 * unread: the host is stricter, and says so itself.
 */
function methodOf(url) {
  let path = url.split(/[?#]/)[0];
  try {
    path = decodeURIComponent(path);
  } catch {
    // Left as it is.
  }
  const name = /^\/xrpc\/([^/]+)$/.exec(path.toLowerCase().replace(/\/+/g, '/').replace(/(.)\/$/, '$1'))?.[1];
  return METHODS.get(name) ?? null;
}

/** The whole body, as the JSON it must be. */
async function bodyOf(req) {
  if ((req.headers['content-encoding'] ?? 'identity') !== 'identity') throw new Refusal(415, 'InvalidRequest', 'Send the body uncompressed.');
  const parts = [];
  let size = 0;
  for await (const part of req.iterator({ destroyOnReturn: false })) {
    if ((size += part.length) > BODY_MOST) throw new Refusal(413, 'PayloadTooLarge', 'That is too much at once.', { connection: 'close' });
    parts.push(part);
  }
  try {
    return JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(Buffer.concat(parts)));
  } catch {
    throw new Refusal(400, 'InvalidRequest', 'The body isn’t JSON.');
  }
}

/** Who a service token says is asking. Only the host checks that it is true. */
function claimed(req) {
  const token = /^Bearer\s+[^.\s]+\.([^.\s]+)\./i.exec(req.headers.authorization ?? '')?.[1];
  try {
    const { iss } = JSON.parse(Buffer.from(token, 'base64url').toString());
    return typeof iss === 'string' && iss.startsWith('did:') ? iss.split('#')[0] : null;
  } catch {
    return null;
  }
}

/** Where a call came from: the last address the proxy wrote, a network's worth of it for IPv6. */
function addressOf(req) {
  const last = String(req.headers['x-forwarded-for'] ?? '').split(',').at(-1).trim() || req.socket.remoteAddress || '';
  const ip = last.replace(/^::ffff:(?=\d+\.)/i, '');
  if (!net.isIPv6(ip)) return ip;
  const [head, tail] = ip.split('::');
  const left = head.split(':').filter(Boolean);
  const right = (tail ?? '').split(':').filter(Boolean);
  const all = tail === undefined ? left : [...left, ...Array(Math.max(0, 8 - left.length - right.length)).fill('0'), ...right];
  return `${all.slice(0, 4).map((h) => h.toLowerCase().replace(/^0+(?=.)/, '')).join(':')}::/64`;
}

/** Whether a call carries `key`, compared so that how long it takes says nothing. */
function holds(req, key) {
  const given = /^Bearer\s+(\S+)\s*$/i.exec(req.headers.authorization ?? '')?.[1];
  const digest = (text) => createHash('sha256').update(text).digest();
  return Boolean(given) && timingSafeEqual(digest(given), digest(key));
}

/** How many groups each person has started in the last day. In memory: a restart begins it again. */
class Started {
  constructor(most, now) {
    Object.assign(this, { most, now, times: new Map() });
  }
  /** A place for one more, as what gives it back, or a refusal. */
  take(who) {
    if (!this.most) return () => {};
    const now = this.now();
    for (const [k, at] of this.times) {
      const kept = at.filter((t) => t > now - DAY);
      if (kept.length) this.times.set(k, kept);
      else this.times.delete(k);
    }
    const mine = this.times.get(who) ?? [];
    if (mine.length >= this.most) {
      const seconds = Math.ceil((mine[0] + DAY - now) / 1000);
      throw new Refusal(429, 'RateLimitExceeded', `You’ve started ${this.most === 1 ? 'a group' : `${this.most} groups`} in the last day. Try again tomorrow.`, {
        'retry-after': String(seconds),
      });
    }
    this.times.set(who, [...mine, now]);
    return () => {
      const held = this.times.get(who) ?? [];
      const i = held.indexOf(now);
      if (i >= 0) this.times.set(who, held.toSpliced(i, 1));
    };
  }
}

/**
 * The gate, as a server to listen with.
 *
 * @param {{ host: string, perDay?: number, operators?: string[], census?: { key?: string, file?: string }, patience?: number, now?: () => number, log?: (line: object) => void }} options
 */
function createGate({ host, perDay = 5, operators = [], census = {}, patience = PATIENCE, now = Date.now, log = () => {} }) {
  const to = new URL(host);
  const started = new Started(perDay, now);

  /** A connection to the host, waited for through a restart. */
  async function connected(gone) {
    const until = Date.now() + patience;
    for (;;) {
      const socket = net.connect({ host: to.hostname, port: Number(to.port || 80) });
      try {
        await new Promise((done, failed) => socket.once('connect', done).once('error', failed));
        return socket;
      } catch {
        socket.destroy();
        if (gone() || Date.now() >= until) throw new Refusal(502, 'UpstreamFailure', 'The host isn’t answering. Try again in a minute.');
        await wait(250);
      }
    }
  }

  /** Passes a call on, with `body` in place of its own when there is one, and answers the host's status. */
  async function pass(req, res, body) {
    const socket = await connected(() => res.destroyed);
    const headers = [];
    const named = new Set(String(req.headers.connection ?? '').toLowerCase().split(',').map((h) => h.trim()));
    for (let i = 0; i < req.rawHeaders.length; i += 2) {
      const name = req.rawHeaders[i].toLowerCase();
      if (HOP.has(name) || named.has(name) || (body && name === 'content-length')) continue;
      headers.push(req.rawHeaders[i], req.rawHeaders[i + 1]);
    }
    if (body) headers.push('Content-Length', String(body.length));
    else if (req.headers['transfer-encoding']) headers.push('Transfer-Encoding', 'chunked');
    headers.push('Connection', 'close');
    return new Promise((done, failed) => {
      const ask = http.request({ createConnection: () => socket, method: req.method, path: req.url, headers, setHost: false });
      ask.on('error', () => {
        if (!res.headersSent) return failed(new Refusal(502, 'UpstreamFailure', 'The host stopped answering. Try again in a minute.'));
        res.destroy();
        done(0);
      });
      ask.on('response', (said) => {
        const kept = [];
        for (let i = 0; i < said.rawHeaders.length; i += 2) {
          if (!HOP.has(said.rawHeaders[i].toLowerCase())) kept.push(said.rawHeaders[i], said.rawHeaders[i + 1]);
        }
        res.writeHead(said.statusCode, said.statusMessage, kept);
        said.pipe(res);
        said.on('error', () => res.destroy());
        said.on('end', () => done(said.statusCode));
      });
      res.on('close', () => {
        if (!res.writableFinished) ask.destroy();
      });
      if (body) ask.end(body);
      else req.pipe(ask);
    });
  }

  /** The last count, whole, to whoever holds the key. Without one set there is nothing here to ask. */
  async function count(req, res) {
    if (!census.file || (census.key ?? '').length < KEY_LEAST) throw new Refusal(404, 'NotFound', 'Nothing is counted here.');
    if (!holds(req, census.key)) throw new Refusal(401, 'AuthRequired', 'That isn’t the key.');
    if (req.method !== 'GET') throw new Refusal(405, 'InvalidRequest', 'This is only read.', { allow: 'GET' });
    let counted;
    try {
      counted = JSON.parse(await readFile(census.file, 'utf8'));
    } catch {
      throw new Refusal(503, 'NotCounted', 'The groups haven’t been counted yet.');
    }
    json(res, 200, counted);
  }

  async function answer(req, res) {
    if (req.url === HEALTH) return json(res, 200, { ok: true });
    if (req.url.split('?')[0] === CENSUS) return count(req, res);
    const method = methodOf(req.url);

    // What New group and the console ask as an address is typed.
    if (method === CHECK_ADDRESS && req.method === 'GET') {
      const address = (new URL(req.url, 'http://gate').searchParams.get('address') ?? '').toLowerCase();
      const why = checkAddress(address.split('.')[0]);
      // One that is no address at all is the host's to answer.
      if (why && why.reason !== 'shape') return json(res, 200, { address, available: false });
    }

    if (!method || method === CHECK_ADDRESS || req.method !== 'POST') return pass(req, res);

    const input = await bodyOf(req);
    const who = claimed(req);
    const operator = operators.includes(who);
    const why = operator ? null : checkCall(method, input);
    if (why) {
      // What was refused is kept only for an address, which would have been public.
      log({ gate: 'refused', method, field: why.field, reason: why.reason, ...(why.field === 'address' && { address: addressIn(method, input) }) });
      // The console says InvalidHandle's and InvalidRequest's message as it is.
      throw new Refusal(400, why.field === 'address' ? 'InvalidHandle' : 'InvalidRequest', why.message);
    }

    // What was read is what goes on, written again: a body can say a thing
    // twice, and the host may take the one this didn't read.
    const body = Buffer.from(JSON.stringify(input));
    if (!STARTS.includes(method)) return pass(req, res, body);
    const giveBack = operator ? () => {} : started.take(who ?? addressOf(req));
    let status = 0;
    try {
      status = await pass(req, res, body);
    } finally {
      if (status !== 200) giveBack();
    }
    if (status === 200) log({ gate: 'started', address: addressIn(method, input) });
  }

  return http.createServer((req, res) => {
    answer(req, res).catch((e) => {
      if (res.destroyed) return;
      const said = e instanceof Refusal ? e : new Refusal(500, 'InternalServerError', 'Something went wrong here.');
      if (said !== e) log({ gate: 'failed', error: String(e?.message ?? e) });
      if (said.error === 'RateLimitExceeded') log({ gate: 'limited', method: methodOf(req.url) });
      if (res.headersSent) return res.destroy();
      json(res, said.status, { error: said.error, message: said.message }, said.headers);
    });
  });
}

/** The address a call asks for, for the log. */
function addressIn(method, input) {
  return String(CALLS[method](input ?? {}).addresses?.[0] ?? '').slice(0, 63);
}

/** An answer of the gate's own, open to a page anywhere as the host's are. */
function json(res, status, said, headers = {}) {
  const body = JSON.stringify(said);
  res.writeHead(status, {
    'content-type': 'application/json',
    'content-length': Buffer.byteLength(body),
    'cache-control': 'no-store',
    'access-control-allow-origin': '*',
    'access-control-expose-headers': 'retry-after',
    ...headers,
  });
  res.end(body);
}

module.exports = { createGate };

if (require.main === module) {
  const key = process.env.CENSUS_KEY ?? '';
  const perDay = Number(process.env.NEW_GROUPS_PER_DAY || 5);
  if (!Number.isInteger(perDay) || perDay < 0) throw new Error(`NEW_GROUPS_PER_DAY isn't a whole number: ${process.env.NEW_GROUPS_PER_DAY}`);
  const port = Number(process.env.PORT || 2602);
  const server = createGate({
    host: process.env.GROUP_HOST || 'http://host:2600',
    perDay,
    operators: (process.env.OPERATORS ?? '').split(',').map((d) => d.trim()).filter(Boolean),
    census: { key, file: process.env.CENSUS_FILE || '/census/census.json' },
    log: (line) => console.log(JSON.stringify(line)),
  });
  // A key too short is said, and stops nothing: the names are what the gate is for.
  if (key && key.length < KEY_LEAST) console.log(JSON.stringify({ gate: 'census-off', reason: `CENSUS_KEY is under ${KEY_LEAST} characters` }));
  server.listen(port, () => console.log(JSON.stringify({ gate: 'listening', port, perDay, census: key.length >= KEY_LEAST })));
  for (const signal of ['SIGTERM', 'SIGINT']) process.on(signal, () => server.close(() => process.exit(0)));
}
