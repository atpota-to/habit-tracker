/**
 * The gate: what stands in front of the group host for the calls that give a
 * group an address or a name (D-48; README.md, "Names nobody may take").
 *
 * group-host's own rule is a list of whole addresses nobody may take. This adds
 * the rest, in names.cjs, and who may start a group here, and how many (D-73;
 * README.md, "Who may start a group"). It has to be here, and not only in our
 * app's server, because anyone may ask this host for a group from any app or
 * from its console.
 *
 *   caddy   -> gate -> host     the calls names.cjs lists (Caddyfile, "gate")
 *   console -> gate -> host     everything the console asks the host
 *
 * It reads those calls and passes every other one on as it came. It knows none
 * of the host's secrets and opens no account's data: who someone is, is the
 * host's to check, and whether they may start a group our app's server's to say.
 * Where either doesn't answer, no group is started.
 *
 * It also answers one question of its own, GET /gate/census, for whoever holds
 * its key (our app's server): how many people are in each group here, as
 * census.sh last counted them into a file (README.md, "Counting the groups").
 *
 * Node alone, no packages: it runs in group-host's own image, which has one.
 *
 *   GROUP_HOST       where the host answers               http://host:2600
 *   PORT                                                   2602
 *   ASK_URL          where our app's server answers, https://<backend>/groups/gate,
 *                    or "off" to let anyone start as many as they like
 *   ASK_SECRET       the same words as GROUP_GATE_SECRET there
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
const { text } = require('node:stream/consumers');
const { setTimeout: wait } = require('node:timers/promises');
const { checkAddress, checkCall, CALLS, STARTS } = require('./names.cjs');

const CHECK_ADDRESS = 'org.atgrp.internal.checkAddress';
const GET_VIEWER = 'org.atgrp.internal.getViewer';
// Ours: is the gate up, and does our app's server answer it. Caddy sends neither here.
const HEALTH = '/gate/health';
const ASKS = '/gate/asks';
// And the count of the groups, which Caddy does send here.
const CENSUS = '/gate/census';
// A key shorter than this could be guessed at, so it opens nothing.
const KEY_LEAST = 32;
const DAY = 24 * 60 * 60 * 1000;
// The host takes a million bytes of records in one call; a group moving here
// brings a little more.
const BODY_MOST = 5 * 1024 * 1024;
// How long a call waits for the host to come back from a restart.
const PATIENCE = 20_000;
// How long our app's server has to answer, twice, and how often one that
// couldn't be told of a group is told again.
const ASK_MS = 8000;
const TELL_AGAIN = 60_000;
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

/** What goes on of a call's headers: all but what is between two machines, or its `but`. */
function headersOf(raw, but = []) {
  const all = [];
  for (let i = 0; i < raw.length; i += 2) all.push([raw[i], raw[i + 1]]);
  const named = all.filter(([k]) => k.toLowerCase() === 'connection').flatMap(([, v]) => v.toLowerCase().split(',').map((h) => h.trim()));
  return all.filter(([k]) => !HOP.has(k.toLowerCase()) && !named.includes(k.toLowerCase()) && !but.includes(k.toLowerCase()));
}

/**
 * Who a service token says is asking, null when there is none to read. Only the
 * host checks that it is true. One that says who twice, or in a way another
 * reader might read otherwise, says nobody.
 */
function claimed(authorization) {
  const token = /^Bearer\s+[^.\s]+\.([^.\s]+)\./i.exec(authorization ?? '')?.[1];
  try {
    const said = Buffer.from(token, 'base64url').toString();
    const { iss } = JSON.parse(said);
    if (said.includes('\\') || said.split('"iss"').length !== 2) return null;
    return typeof iss === 'string' && iss.startsWith('did:') ? iss.split('#')[0] : null;
  } catch {
    return null;
  }
}

/**
 * The account a call brings here from elsewhere, by the calls that say it: a
 * move begun again is the same group, not one more. Only these two, whose word
 * for it the host checks: a `did` beside any other call is a stranger's.
 */
const MOVING = {
  'org.atgrp.internal.importAccount': (b) => claimed(`Bearer ${b?.serviceJwt}`),
  'org.atgrp.internal.migrateReceive': (b) => (typeof b?.did === 'string' && b.did.startsWith('did:') ? b.did : null),
};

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
 * @param {{ host: string, ask?: { url: string, secret: string, ms?: number } | null, perDay?: number, operators?: string[], census?: { key?: string, file?: string }, patience?: number, now?: () => number, log?: (line: object) => void }} options
 *   `ask` is our app's server, which says who may start a group; null, anyone may.
 */
function createGate({ host, ask = null, perDay = 5, operators = [], census = {}, patience = PATIENCE, now = Date.now, log = () => {} }) {
  const to = new URL(host);
  const started = new Started(perDay, now);
  // What each person is starting now: their next waits for it.
  const turns = new Map();
  // Groups made here that our app's server hasn't been told of: who started each.
  const untold = new Map();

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
    const headers = headersOf(req.rawHeaders, body ? ['content-length'] : []).flat();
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
        res.writeHead(said.statusCode, said.statusMessage, headersOf(said.rawHeaders).flat());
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

  /**
   * Asks the host something with a call's own headers, and waits for the whole
   * answer whoever hangs up meanwhile: a group is made, and counted, either way.
   */
  async function asked(req, { method = req.method, path = req.url, body = null, type = null } = {}) {
    const socket = await connected(() => false);
    const headers = headersOf(req.rawHeaders, ['content-length', 'accept-encoding', ...(body && !type ? [] : ['content-type'])]).flat();
    if (type) headers.push('Content-Type', type);
    if (body) headers.push('Content-Length', String(body.length));
    headers.push('Connection', 'close');
    try {
      const said = await new Promise((done, failed) => {
        http.request({ createConnection: () => socket, method, path, headers, setHost: false }).on('error', failed).on('response', done).end(body ?? undefined);
      });
      return { status: said.statusCode, headers: headersOf(said.rawHeaders, ['content-length']), body: await text(said) };
    } catch {
      throw new Refusal(502, 'UpstreamFailure', 'The host stopped answering. Try again in a minute.');
    }
  }

  /** Gives a caller the host's own answer. */
  function hand(res, said) {
    if (res.destroyed) return;
    res.writeHead(said.status, [...said.headers, ['Content-Length', String(Buffer.byteLength(said.body))]].flat());
    res.end(said.body);
  }

  /**
   * Who is asking, as the host says, or null when it says nobody: it has been
   * answered then. A token is the host's to check, which it does before it
   * reads what was sent, so it is shown the call with nothing it could do. The
   * console's cookie only the host can read.
   */
  async function whoIs(req, res) {
    // What goes on, and no other: a header left behind here is one the host never sees.
    const tokens = headersOf(req.rawHeaders).filter(([k]) => k.toLowerCase() === 'authorization');
    if (tokens.length) {
      const who = tokens.length === 1 ? claimed(tokens[0][1]) : null;
      const said = await asked(req, { body: Buffer.from('?'), type: 'application/json' });
      if (said.status === 401 || said.status === 403) return hand(res, said), null;
      if (who && said.status === 400) return who;
      if (said.status >= 500) throw new Refusal(502, 'UpstreamFailure', 'The host isn’t answering. Try again in a minute.');
    } else {
      const said = await asked(req, { method: 'GET', path: `/xrpc/${GET_VIEWER}` });
      if (said.status !== 200) throw new Refusal(502, 'UpstreamFailure', 'The host isn’t answering. Try again in a minute.');
      const did = jsonIn(said.body)?.actor?.did;
      if (typeof did === 'string' && did.startsWith('did:')) return did;
    }
    throw new Refusal(401, 'AuthMissing', 'Sign in first.');
  }

  /** Our app's server's answer, asked twice. */
  async function server(body) {
    for (let again = true; ; again = false) {
      try {
        const res = await fetch(ask.url, {
          method: 'POST',
          headers: { 'content-type': 'application/json', authorization: `Bearer ${ask.secret}` },
          body: JSON.stringify(body),
          redirect: 'error',
          signal: AbortSignal.timeout(ask.ms ?? ASK_MS),
        });
        const said = await res.json();
        if (res.ok && said?.success === true && said.data) return said.data;
        throw new Error(`it answered ${res.status} ${said?.code ?? ''}`.trim());
      } catch (e) {
        if (again) continue;
        log({ gate: 'unasked', error: String(e?.cause?.code ?? e?.message ?? e) });
        throw new Refusal(502, 'UpstreamFailure', 'Couldn’t check whether you can start a group. Try again in a minute.');
      }
    }
  }

  /** Tells our app's server of the groups it hasn't heard of. */
  async function tell() {
    for (const [group, did] of [...untold]) {
      await server({ did, group });
      untold.delete(group);
    }
  }

  /** Runs `fn` once everything `who` began before it is over. */
  async function inTurn(who, fn) {
    const before = turns.get(who);
    const mine = Promise.resolve(before).then(fn);
    const over = mine.catch(() => {});
    turns.set(who, over);
    try {
      return await mine;
    } finally {
      if (turns.get(who) === over) turns.delete(who);
    }
  }

  /** Starts a group for `who`, or says why not. */
  async function start(req, res, { who, method, input, body }) {
    if (res.destroyed) return;
    const held = !operators.includes(who);
    const giveBack = held ? started.take(who) : () => {};
    let made = false;
    try {
      if (ask && held) {
        // One of theirs that isn't counted yet would be one too many.
        if ([...untold.values()].includes(who)) await tell();
        const moving = MOVING[method]?.(input);
        const room = await server({ did: who, ...(moving && { moving }) });
        if (room.may !== true) {
          log({ gate: 'refused', method, field: 'who', reason: String(room.reason ?? 'unknown') });
          // The console says InvalidRequest's message as it is.
          throw new Refusal(400, 'InvalidRequest', String(room.message ?? 'You can’t start a group here.'));
        }
      }
      const said = await asked(req, { body });
      made = said.status === 200;
      hand(res, said);
      if (!made) return;
      log({ gate: 'started', address: addressIn(method, input) });
      if (!ask || !held) return;
      const group = jsonIn(said.body)?.did ?? MOVING[method]?.(input);
      if (typeof group !== 'string') return log({ gate: 'uncounted', method });
      untold.set(group, who);
      // Kept to be told again when it couldn't be.
      await tell().catch(() => {});
    } finally {
      if (!made) giveBack();
    }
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
    if (req.url === ASKS) {
      // Asked about nobody, which is enough to know the address and the secret are right.
      if (ask) await server({ did: 'did:web:nobody.invalid' });
      return json(res, 200, { asks: !!ask });
    }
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
    const starts = STARTS.includes(method);
    const who = starts ? await whoIs(req, res) : claimed(req.headers.authorization);
    if (starts && !who) return;
    const why = operators.includes(who) ? null : checkCall(method, input);
    if (why) {
      // What was refused is kept only for an address, which would have been public.
      log({ gate: 'refused', method, field: why.field, reason: why.reason, ...(why.field === 'address' && { address: addressIn(method, input) }) });
      // The console says InvalidHandle's and InvalidRequest's message as it is.
      throw new Refusal(400, why.field === 'address' ? 'InvalidHandle' : 'InvalidRequest', why.message);
    }

    // What was read is what goes on, written again: a body can say a thing
    // twice, and the host may take the one this didn't read.
    const body = Buffer.from(JSON.stringify(input));
    if (!starts) return pass(req, res, body);
    await inTurn(who, () => start(req, res, { who, method, input, body }));
  }

  const again = setInterval(() => untold.size && tell().catch(() => {}), TELL_AGAIN);
  again.unref();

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

/** What a body says, null when it isn't JSON. */
function jsonIn(body) {
  try {
    return JSON.parse(body);
  } catch {
    return null;
  }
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
  // Said and not guessed: a gate that lets anyone by because a line is missing is no gate.
  const { ASK_URL: url, ASK_SECRET: secret } = process.env;
  if (url !== 'off' && !(url && secret)) throw new Error('ASK_URL and ASK_SECRET say who may start a group: set both, or ASK_URL=off to let anyone');
  const server = createGate({
    host: process.env.GROUP_HOST || 'http://host:2600',
    ask: url === 'off' ? null : { url: new URL(url).href, secret },
    perDay,
    operators: (process.env.OPERATORS ?? '').split(',').map((d) => d.trim()).filter(Boolean),
    census: { key, file: process.env.CENSUS_FILE || '/census/census.json' },
    log: (line) => console.log(JSON.stringify(line)),
  });
  // A key too short is said, and stops nothing: the names are what the gate is for.
  if (key && key.length < KEY_LEAST) console.log(JSON.stringify({ gate: 'census-off', reason: `CENSUS_KEY is under ${KEY_LEAST} characters` }));
  server.listen(port, () => console.log(JSON.stringify({ gate: 'listening', port, perDay, asks: url === 'off' ? null : new URL(url).host, census: key.length >= KEY_LEAST })));
  for (const signal of ['SIGTERM', 'SIGINT']) process.on(signal, () => server.close(() => process.exit(0)));
}
