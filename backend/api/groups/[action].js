/**
 * Atmosphere Groups (atmospheregroups.org, the org.atgrp.* lexicons), one
 * function for every route under /groups/:
 *
 *   GET  /groups/resolve?group=<handle|did>   who a group is and where it lives
 *   GET  /groups/login?group=&redirect_uri=   start signing the app in AS the group:
 *                                             { authUrl, group, redirect_uri }, the last
 *                                             where it will end, a page of the frontend
 *                                             or the native app's address
 *   GET  /groups/callback                     the group host sends the browser back here,
 *                                             and it goes on there with `group-signin`
 *                                             and `group` or `error`, never a session
 *   GET  /groups/session?group=               { signedIn, scope } for this person
 *   POST /groups/logout   { group }           give this person's group session back
 *   POST /groups/act      { group, method, http, params, input }
 *                                             one XRPC call AS the group (per-person session)
 *   POST /groups/upload   { group, blob, encoding }
 *                                             an image for the group's picture, AS the group
 *   POST /groups/rpc      { method, group, input, params }
 *                                             one of the person's own calls to a group's
 *                                             host, through their PDS (service auth)
 *   GET  /groups/host                         the group host New group uses: its
 *                                             address and the domain handles go under
 *   GET  /groups/room                         may this person start a group there, and
 *                                             how far along they are (lib/group-room.js)
 *   GET  /groups/address?handle=              could a new group there have this address:
 *                                             { state: 'free' | 'taken' | 'refused', kept },
 *                                             `kept` where only an admin of ours could
 *   POST /groups/gate     { did, moving } or { did, group }
 *                                             the same, asked by the gate in front of that
 *                                             host (group-host/gate.cjs), and a group it
 *                                             let through, to be counted. Its own secret
 *                                             (GROUP_GATE_SECRET), no session.
 *   GET  /groups/blob?space=&repo=&cid=       an image in a group's space (its
 *                                             picture), as the bytes, read as the
 *                                             person (lib/space-blob.js)
 *
 * Everything but the callback and the gate's call carries the frontend session
 * token (Bearer).
 * Reads of a group's spaces (its profile, its members, the tracker space) go
 * through /spaces/read, as the person; writes as the group go through `act`.
 * docs/GROUPS.md has the flows.
 */

const crypto = require('node:crypto');
const config = require('../../lib/config');
const oauthClient = require('../../lib/oauth-client');
const { frontendSessionStore } = require('../../lib/oauth-storage');
const groupOAuth = require('../../lib/group-oauth');
const spaceNotify = require('../../lib/space-notify');
const {
  rawXrpc,
  readXrpcResponse,
  parseSpaceUri,
  resolvePds,
  httpError,
  inTime,
} = require('../../lib/spaces');
const { readSpaceImage, sendImage } = require('../../lib/space-blob');
const { didDocument, publicFetch } = require('../../lib/hosts');
const { hostErrorCode } = require('../../lib/host-answer');
const { checkAddress, checkCall } = require('../../lib/group-names');
const { isAdminNow } = require('../../lib/access');
const { GROUP_ROOM_READ_FAILED, liveStore, roomFor, refusalWords } = require('../../lib/group-room');
const { TtlCache } = require('../../lib/ttl-cache');

const hostDidCache = new TtlCache({ ttlMs: 30 * 60 * 1000, max: 500 });

const DID_RE = /^did:[a-z]+:[A-Za-z0-9._:%-]+$/;
const HANDLE_RE = /^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$/;

// As the group: the record writes and space management a per-person session
// may make, the spec's two join-request methods, and a look at the session.
// The host checks every one against the person's roles; this list only keeps
// the endpoint from being a general-purpose proxy.
const ACT_METHODS = {
  'com.atproto.space.createRecord': 'POST',
  'com.atproto.space.putRecord': 'POST',
  'com.atproto.space.deleteRecord': 'POST',
  'com.atproto.space.applyWrites': 'POST',
  'com.atproto.space.createSpace': 'POST',
  'com.atproto.space.updateSpace': 'POST',
  'com.atproto.space.deleteSpace': 'POST',
  'com.atproto.space.getSpace': 'GET',
  'com.atproto.space.getRecord': 'GET',
  'com.atproto.space.listRecords': 'GET',
  'org.atgrp.listJoinRequests': 'GET',
  'org.atgrp.denyJoinRequest': 'POST',
  'com.atproto.server.getSession': 'GET',
  // The group's public repo, for one record only: its org.atgrp.declaration
  // (spec §8), which lists it where apps find groups (checkActTarget).
  'com.atproto.repo.getRecord': 'GET',
  'com.atproto.repo.putRecord': 'POST',
  'com.atproto.repo.deleteRecord': 'POST',
};

const DECLARATION = 'org.atgrp.declaration';

// As the person, sent through their own PDS to the group host's `#atgrp`
// service. createGroup and getJoinRequest are group-host's own methods
// (org.atgrp.internal.*, outside the spec, "may change"); the rest are the
// spec's. createGroup goes to this server's configured host.
const RPC_METHODS = {
  'org.atgrp.requestJoin': 'POST',
  'org.atgrp.cancelJoinRequest': 'POST',
  'org.atgrp.leaveGroup': 'POST',
  'org.atgrp.internal.getJoinRequest': 'GET',
  'org.atgrp.internal.createGroup': 'POST',
  // group-host's own, about one group: what the caller may do and give
  // (getGroup's viewer), the invites it has out, turning one down, ending it.
  'org.atgrp.internal.getGroup': 'GET',
  'org.atgrp.internal.listInvites': 'GET',
  'org.atgrp.internal.declineInvite': 'POST',
  'org.atgrp.internal.deleteGroup': 'POST',
  // group-host's own, about the caller: their invites waiting on this
  // server's group host (an app that can't read their inbox still sees them).
  'org.atgrp.internal.getActorInvites': 'GET',
};

// Asked of this server's own group host (GROUP_HOST_URL), not a group's.
const CREATE = 'org.atgrp.internal.createGroup';
const HOST_LEVEL = new Set([CREATE, 'org.atgrp.internal.getActorInvites']);

// The host goes by lists of its own, whoever our admins are: its gate lets its
// operators alone use the names kept for us, and the host has a few words nobody
// may take. What an admin of ours is told where it refuses one.
const NOT_OPERATOR =
  'The group host keeps that one back. To use it, this account has to be in its GROUP_HOST_ADMINS, and the address not in its GROUP_HOST_RESERVED_ADDRESSES.';

const MAX_UPLOAD_BYTES = 2000000; // org.atgrp.about#avatar maxSize

// How long a host has: to say who it is, and to do what it is asked (making a
// group makes an account). The function is stopped at 30 s (vercel.json).
const LOOK_MS = 6 * 1000;
const WORK_MS = 20 * 1000;

/** An error's code for the app: a host's name for one never passes as ours (it signs people out). */
const codeOf = (e) => (e.headers ? hostErrorCode(e.error) : e.error || e.code);

function cors(res) {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
}

async function personOf(req) {
  const auth = req.headers.authorization || '';
  if (!auth.startsWith('Bearer ')) throw httpError(401, 'Missing authorization');
  const v = await frontendSessionStore.validateWithDetails(auth.substring(7));
  if (!v.userDid) {
    const e = httpError(v.error ? 503 : 401, v.error ? 'Session validation temporarily unavailable' : 'Invalid or expired session');
    e.authenticated = false;
    throw e;
  }
  return v.userDid;
}

/** A group named by DID or handle, as { did, handle, host }. */
async function resolveGroup(group) {
  const g = String(group || '').trim().replace(/^@/, '');
  let did = null;
  if (DID_RE.test(g)) did = g;
  else if (HANDLE_RE.test(g)) did = await oauthClient.resolveDid(g);
  if (!did) throw httpError(400, 'Name a group by its handle or DID', 'InvalidGroup');
  const doc = await didDocument(did);
  if (!doc) throw httpError(404, 'That group could not be found', 'GroupNotFound');
  const aka = (Array.isArray(doc.alsoKnownAs) ? doc.alsoKnownAs : []).find((a) => String(a).startsWith('at://'));
  const host = await resolvePds(did);
  return { did, handle: aka ? aka.slice(5) : null, host };
}

/** What a host says of itself. */
function describeServer(hostOrigin) {
  const signal = AbortSignal.timeout(LOOK_MS);
  return inTime(signal, 'describeServer', async () => {
    const res = await publicFetch(new URL('/xrpc/com.atproto.server.describeServer', hostOrigin), { signal });
    return readXrpcResponse(res, 'describeServer');
  });
}

/** An XRPC call through `session`, given up on before this function is. */
function callIn(session, method, options) {
  const signal = AbortSignal.timeout(WORK_MS);
  return inTime(signal, method, () => rawXrpc(session, method, { ...options, signal }));
}

/** The DID a host calls itself (describeServer), which a PDS proxies to as `<did>#atgrp`. */
async function hostServiceDid(hostOrigin) {
  const cached = hostDidCache.get(hostOrigin);
  if (cached) return cached;
  const data = await describeServer(hostOrigin);
  if (!data?.did || !DID_RE.test(data.did)) throw httpError(502, 'The group host did not say who it is');
  hostDidCache.set(hostOrigin, data.did);
  return data.did;
}

async function personSession(personDid) {
  const session = await oauthClient.restoreSession(personDid);
  if (!session) {
    const e = httpError(401, 'OAuth session missing. Automatic re-authentication required.', 'OAUTH_SESSION_MISSING');
    throw e;
  }
  return session;
}

async function groupSession(personDid, groupDid) {
  const session = await groupOAuth.restoreGroupSession(personDid, groupDid);
  if (!session) throw httpError(401, 'Sign in as the group to do this', 'GROUP_SESSION_MISSING');
  return session;
}

/**
 * Whether someone is an admin of ours (D-55), who may use a name kept for us
 * (D-83). Asked only about such a name. A read that failed is no answer.
 */
async function isOurAdmin(personDid) {
  try {
    return await isAdminNow(personDid);
  } catch (e) {
    throw httpError(503, e.message, GROUP_ROOM_READ_FAILED);
  }
}

/**
 * The address and the name a call gives a group on this app's own host, held
 * to what may be under its domain (lib/group-names.js). The host's own gate
 * asks the same of every app (group-host/gate.cjs); asking here first answers
 * before anyone else is asked, and with a code that says which of the two it was.
 *
 * Answers null, or what was let by only because `starter` is an admin of ours. A
 * group made already is named by the rules, whoever runs it: the gate can't see
 * who is asking then.
 */
async function checkNames(method, input, { starter = null } = {}) {
  const why = checkCall(method, input);
  if (!why) return null;
  const ours = !!starter && why.reason === 'official' && (await isOurAdmin(starter));
  const left = ours ? checkCall(method, input, { ours }) : why;
  if (left) throw httpError(400, left.message, left.field === 'name' ? 'NameNotAllowed' : 'InvalidHandle');
  return why;
}

/**
 * Whether a group on this app's own host has `handle`. The gate in front of the
 * host never calls an address kept for us free, so who has one of those is
 * asked another way.
 */
function addressTaken(handle, { kept }) {
  const url = new URL(kept ? '/xrpc/com.atproto.identity.resolveHandle' : '/xrpc/org.atgrp.internal.checkAddress', config.groupHostUrl);
  url.searchParams.set(kept ? 'handle' : 'address', handle);
  const signal = AbortSignal.timeout(LOOK_MS);
  return inTime(signal, 'checkAddress', async () => {
    const said = await readXrpcResponse(await publicFetch(url, { signal }), 'checkAddress').catch((e) => {
      if (kept && e.error === 'HandleNotFound') return { available: true };
      throw e;
    });
    if (kept && DID_RE.test(said.did || '')) return true;
    if (typeof said.available !== 'boolean') throw httpError(502, 'The group host did not say whether that address is free');
    return !said.available;
  });
}

/** Who started what on this app's own host, and what the rule is worked out from. */
const starts = () => {
  if (!config.groupHostUrl) throw httpError(503, 'This app has no group host', 'NoGroupHost');
  return liveStore({ hostUrl: config.groupHostUrl });
};

/** Is it the gate that asks? */
function isGate(req) {
  const given = /^Bearer (.+)$/.exec(req.headers.authorization || '')?.[1] || '';
  // Hashed first, so that neither its length nor its bytes are told by the time it takes.
  const [a, b] = [given, process.env.GROUP_GATE_SECRET].map((v) => crypto.createHash('sha256').update(String(v)).digest());
  return crypto.timingSafeEqual(a, b);
}

/** Any space a call as the group names must be the group's own, or an invite into someone's inbox. */
function checkActTarget(groupDid, method, params, input) {
  if (method.startsWith('com.atproto.repo.')) {
    // Only the declaration, only in the group's own repo.
    const a = method === 'com.atproto.repo.getRecord' ? params : input;
    if (a?.repo !== groupDid || a?.collection !== DECLARATION || a?.rkey !== 'self') {
      throw httpError(403, 'As the group, the app writes to its public repo only to list it for finding');
    }
    return;
  }
  const space = input?.space || params?.space;
  if (method === 'com.atproto.space.createSpace') return;
  if (!space) {
    if (method.startsWith('com.atproto.space.')) throw httpError(400, 'A space is required');
    return;
  }
  const p = parseSpaceUri(space);
  if (!p) throw httpError(400, 'Not a space URI');
  if (p.authority === groupDid) return;
  const inviteWrite =
    p.type === 'org.atgrp.inbox' &&
    p.skey === 'self' &&
    (method === 'com.atproto.space.createRecord' || method === 'com.atproto.space.deleteRecord') &&
    input?.collection === 'org.atgrp.invite';
  if (!inviteWrite) throw httpError(403, 'As the group, the app writes only in the group’s spaces and invites in someone’s inbox');
}

/**
 * Where a group sign-in may end: a page of the web frontend, or one of the
 * native app's addresses, character for character (lib/config.js). Anything
 * else, the frontend. Asked when it starts and again when it comes back: the
 * state may name an address that is no longer listed.
 */
function returnBase(redirect) {
  return redirect && config.isAllowedRedirect(redirect) ? redirect : config.frontendUrl;
}

const handlers = {
  async host(req) {
    await personOf(req);
    if (!config.groupHostUrl) return { url: null, host: null, did: null, domains: [] };
    const origin = new URL(config.groupHostUrl).origin;
    const data = await describeServer(origin);
    return {
      url: origin,
      host: new URL(origin).host,
      did: data?.did || null,
      domains: Array.isArray(data?.availableUserDomains) ? data.availableUserDomains : [],
    };
  },

  async resolve(req) {
    await personOf(req);
    const g = await resolveGroup(req.query.group);
    return { ...g, hostDid: await hostServiceDid(g.host).catch(() => null) };
  },

  async login(req) {
    const personDid = await personOf(req);
    const redirect = returnBase(req.query.redirect_uri);
    const g = await resolveGroup(req.query.group);
    // No consent page is forced for the native app's custom scheme, as
    // api/oauth/login.js forces one: a session ends at the scheme there. Here
    // it stays on this server, under whoever this token belongs to, and an app
    // that claims the scheme reads only that someone signed in as the group.
    const authUrl = await groupOAuth.startGroupSignIn(personDid, g.did, { redirect_uri: redirect });
    // Where it will end, so the native app opens no sheet that would leave it
    // on the website.
    return { authUrl, group: g.did, redirect_uri: redirect };
  },

  async session(req) {
    const personDid = await personOf(req);
    const g = String(req.query.group || '');
    if (!DID_RE.test(g)) throw httpError(400, 'A group DID is required');
    return groupOAuth.groupSessionInfo(personDid, g);
  },

  async logout(req) {
    const personDid = await personOf(req);
    const g = String(req.body?.group || '');
    if (!DID_RE.test(g)) throw httpError(400, 'A group DID is required');
    await groupOAuth.forgetGroupSession(personDid, g);
    return { signedIn: false };
  },

  async act(req) {
    const personDid = await personOf(req);
    const b = req.body || {};
    const groupDid = String(b.group || '');
    if (!DID_RE.test(groupDid)) throw httpError(400, 'A group DID is required');
    const http = ACT_METHODS[b.method];
    if (!http) throw httpError(400, `Not a method the app calls as a group: ${b.method}`);
    checkActTarget(groupDid, b.method, b.params, b.input);
    const session = await groupSession(personDid, groupDid);
    // A group on another host is named by that host's rules.
    if (config.groupHostUrl && session.serverMetadata?.issuer === new URL(config.groupHostUrl).origin) await checkNames(b.method, b.input);
    const { data } = await callIn(session, b.method, { method: http, params: b.params || {}, body: b.input || {} });
    return data;
  },

  async upload(req) {
    const personDid = await personOf(req);
    const b = req.body || {};
    const groupDid = String(b.group || '');
    if (!DID_RE.test(groupDid)) throw httpError(400, 'A group DID is required');
    const encoding = String(b.encoding || '');
    if (!/^image\/(png|jpeg|webp)$/.test(encoding)) throw httpError(400, 'A PNG, JPEG or WebP image is required');
    const bytes = Buffer.from(String(b.blob || ''), 'base64');
    if (!bytes.length || bytes.length > MAX_UPLOAD_BYTES) throw httpError(413, 'The image must be under 2 MB');
    const session = await groupSession(personDid, groupDid);
    const signal = AbortSignal.timeout(WORK_MS);
    return inTime(signal, 'uploadBlob', async () => {
      const res = await session.fetchHandler('/xrpc/com.atproto.repo.uploadBlob', {
        method: 'POST',
        headers: { 'content-type': encoding },
        body: bytes,
        signal,
      });
      return readXrpcResponse(res, 'uploadBlob');
    });
  },

  async rpc(req) {
    const personDid = await personOf(req);
    const b = req.body || {};
    const http = RPC_METHODS[b.method];
    if (!http) throw httpError(400, `Not a group method the app calls for you: ${b.method}`);
    let hostOrigin;
    let letBy = null;
    if (HOST_LEVEL.has(b.method)) {
      if (!config.groupHostUrl) throw httpError(503, 'This app has no group host', 'NoGroupHost');
      letBy = await checkNames(b.method, b.input, { starter: personDid });
      if (b.method === CREATE) {
        // The host's gate asks the same of every app; here it is answered first,
        // and with a code of its own.
        const room = await roomFor(personDid, { store: starts() });
        if (!room.may) throw httpError(403, refusalWords(room), 'NoGroupRoom');
      }
      hostOrigin = new URL(config.groupHostUrl).origin;
    } else {
      const g = await resolveGroup(b.group || b.input?.group || b.params?.group);
      hostOrigin = g.host;
      if (b.input) b.input.group = g.did;
      if (b.params) b.params.group = g.did;
    }
    const hostDid = await hostServiceDid(hostOrigin);
    const session = await personSession(personDid);
    const { data } = await callIn(session, b.method, {
      method: http,
      params: b.params || {},
      body: b.input || {},
      headers: { 'atproto-proxy': `${hostDid}#atgrp` },
    }).catch((e) => {
      if (letBy && (e.error === 'InvalidHandle' || e.message === letBy.message)) throw httpError(403, NOT_OPERATOR, 'NotOperator');
      throw e;
    });
    // Counted by the gate as well. The group is made by now, so a list that
    // couldn't be written is said in the log and not to them.
    if (b.method === CREATE && DID_RE.test(data?.did || '')) {
      await starts().keep(personDid, data.did).catch((e) => console.error('❌ [Groups] a start was not counted:', e.message));
    }
    return data;
  },

  async room(req) {
    const personDid = await personOf(req);
    return roomFor(personDid, { store: starts() });
  },

  async address(req) {
    const personDid = await personOf(req);
    if (!config.groupHostUrl) throw httpError(503, 'This app has no group host', 'NoGroupHost');
    const handle = String(req.query.handle || '').toLowerCase();
    if (!HANDLE_RE.test(handle)) throw httpError(400, 'Ask about a whole address', 'InvalidHandle');
    const [label] = handle.split('.');
    const why = checkAddress(label);
    const kept = why?.reason === 'official' && !checkAddress(label, { ours: true }) && (await isOurAdmin(personDid));
    if (why && !kept) return { state: 'refused' };
    return { state: (await addressTaken(handle, { kept })) ? 'taken' : 'free', ...(kept ? { kept } : {}) };
  },

  async gate(req) {
    if (!process.env.GROUP_GATE_SECRET) throw httpError(503, 'This server has no secret for a gate', 'not_configured');
    if (!isGate(req)) throw httpError(401, 'Not the gate');
    const { did, moving = null, group = null } = req.body || {};
    for (const d of [did, moving ?? did, group ?? did]) if (typeof d !== 'string' || d.length > 256 || !DID_RE.test(d)) throw httpError(400, 'A DID is required');
    const store = starts();
    if (group) {
      await store.keep(did, group);
      return { kept: true };
    }
    const room = await roomFor(did, { store, moving });
    return { may: room.may, ...(room.may ? {} : { reason: room.reason, message: refusalWords(room) }) };
  },

  // Register this deployment for the person's inbox, so a group's invite
  // reaches their browsers as a push (lib/space-notify.js). Best effort and
  // at most twice a day; { registered, reason }.
  async notify(req) {
    const personDid = await personOf(req);
    if (!spaceNotify.notifyConfig().enabled) return { registered: false, reason: spaceNotify.notifyConfig().reason };
    const session = await personSession(personDid);
    return spaceNotify.registerInbox(session, personDid);
  },
};

async function blob(req, res) {
  const personDid = await personOf(req);
  return sendImage(res, await readSpaceImage(await personSession(personDid), personDid, req.query || {}));
}

async function callback(req, res) {
  const params = new URLSearchParams(req.url.split('?')[1] || '');
  // The address to go back to rides in the app state; on an error before the
  // state is read, the configured frontend.
  const back = (base, fields) => {
    const url = new URL(base);
    for (const [k, v] of Object.entries(fields)) if (v != null) url.searchParams.set(k, v);
    return url.toString();
  };
  const denied = params.get('error');
  const done = (redirect, group) => res.redirect(back(returnBase(redirect), { 'group-signin': 'done', group }));
  try {
    const { appState, groupDid } = await groupOAuth.finishGroupSignIn(params);
    return done(appState?.redirect_uri, groupDid);
  } catch (e) {
    // The same return again: the first one's way back, not an error that would
    // undo it.
    const before = e.code === 'unknown_state' && !denied ? await groupOAuth.recallReturn(params.get('state')) : null;
    if (before) return done(before.redirect, before.group);
    console.error('❌ [Groups] sign-in callback failed:', e.message);
    // A denial, and an approval by someone else or by nobody the host names, go
    // back to where the sign-in was asked for. So does any other failure for the
    // native app, whose sheet waits for it; the web's lands on the frontend's
    // root, as it always has.
    const asked = e.appState?.redirect_uri;
    const goesBack = denied || ['not_you', 'nobody_named'].includes(e.code) || config.isAllowedNativeRedirect(asked);
    const error = denied ? params.get('error_description') || denied : e.message;
    return res.redirect(back(returnBase(goesBack && asked), { 'group-signin': 'failed', error }));
  }
}

module.exports = async (req, res) => {
  cors(res);
  if (req.method === 'OPTIONS') return res.status(200).end();
  const action = String(req.query.action || '');

  if (!config.groupsEnabled) {
    return res.status(503).json({ success: false, error: 'Groups are off on this server', code: 'GroupsDisabled' });
  }
  if (action === 'callback') return callback(req, res);
  if (action === 'blob') {
    try {
      return await blob(req, res);
    } catch (e) {
      return res.status(e.status || 500).json({ success: false, error: e.message, code: codeOf(e) });
    }
  }

  const handler = handlers[action];
  if (!handler) return res.status(404).json({ success: false, error: 'Not found' });
  const wantsPost = ['logout', 'act', 'upload', 'rpc', 'notify', 'gate'].includes(action);
  if ((req.method === 'POST') !== wantsPost) return res.status(405).json({ success: false, error: 'Method not allowed' });

  try {
    const data = await handler(req);
    return res.json({ success: true, data });
  } catch (e) {
    const status = e.status || 500;
    if (status >= 500) console.error(`❌ [Groups] ${action} failed (${status}):`, e.message);
    return res.status(status).json({
      success: false,
      error: e.message,
      code: codeOf(e),
      ...(e.authenticated === false ? { authenticated: false } : {}),
    });
  }
};

// For backend/scripts/check-groups.mjs.
module.exports.checkActTarget = checkActTarget;
module.exports.ACT_METHODS = ACT_METHODS;
module.exports.RPC_METHODS = RPC_METHODS;
