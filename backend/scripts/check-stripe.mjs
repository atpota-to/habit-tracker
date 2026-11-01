#!/usr/bin/env node
/**
 * check-stripe: the supporter endpoints' test bench (api/stripe/*,
 * lib/stripe.js, docs/SUPPORTERS.md).
 *
 * Drives the real handlers over an in-memory Supabase (trackerapp_supporters,
 * trackerapp_frontend_sessions) and the real Stripe SDK with its API calls
 * faked (signatures are real: events are signed with the SDK's own test
 * helper). It asserts:
 *   - checkout takes the account from the signed-in session, never from the
 *     form, and only the configured plans' prices;
 *   - one account, one paying subscription: checkout refuses an account whose
 *     row tracks an active one (or whose row can't be read) and reuses the
 *     customer Stripe already has for it; each checkout records its session
 *     on the row, so one paid before its webhook lands refuses the next, and
 *     one left open is closed before another opens;
 *   - a plan's retired price (STRIPE_PRICE_PREVIOUS) still counts as the plan;
 *   - every answer checkout and the portal give a form POST is a 303 back
 *     into the app with a reason code, never a JSON page; a Bearer caller
 *     gets JSON; and it goes out in time when Stripe stops answering, with
 *     no checkout handed out late (B2);
 *   - the webhook refuses everything while its signing secret is unset, and
 *     an unsigned or badly signed body is never read as an event;
 *   - the row follows Stripe's current view of the subscription it tracks: an
 *     older subscription's end, a retried or stale event, or a price that is
 *     not ours never turns the badge on or off wrongly;
 *   - a write that fails answers 500, so Stripe retries the event;
 *   - the app's side (src/hooks/useSupportInfo.js, useSupportReturn.js,
 *     bundled with the app's own esbuild): a status read that failed is
 *     unknown, not "not a supporter", checkout opens only once an answered
 *     read says the account isn't paying, and each way back from the backend
 *     is said in a toast.
 * No network, no Supabase, no Stripe account.
 *
 *   node scripts/check-stripe.mjs     (or: npm run check)  → exits 0 when all pass
 */

import { createRequire, Module } from 'node:module';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { Readable } from 'node:stream';

const require = createRequire(import.meta.url);

let failures = 0;
let checks = 0;
function ok(cond, what) {
  checks++;
  if (!cond) {
    failures++;
    // Said even while the handlers' own logs are quiet.
    real.error(`  ✗ ${what}`);
  }
}
function group(name) {
  console.log(name);
}

// The handlers log every step; keep the bench's own output readable.
const real = { log: console.log, warn: console.warn, error: console.error };
function quiet() {
  console.log = console.warn = console.error = () => {};
}
function loud() {
  Object.assign(console, real);
}

const clone = (v) => (v == null ? v : JSON.parse(JSON.stringify(v)));
const defined = (o) => Object.fromEntries(Object.entries(o).filter(([, v]) => v !== undefined));

/* ==========================================================================
   The fakes: Supabase tables and the Stripe API
   ========================================================================== */

const PK = { trackerapp_supporters: 'did', trackerapp_frontend_sessions: 'token' };
const db = { tables: new Map(), fail: null, offline: false };
const rows = (name) => {
  if (!db.tables.has(name)) db.tables.set(name, new Map());
  return db.tables.get(name);
};
function query(name) {
  const filters = [];
  let op = 'select';
  let payload;
  let opts = {};
  let returning = false;
  const run = async () => {
    if (db.fail && db.fail(op, name)) return { data: null, error: { message: 'fetch failed' } };
    const t = rows(name);
    const pk = PK[name];
    const match = (row) => filters.every(([c, v, is]) => (is ? (row[c] ?? null) === v : row[c] === v));
    if (op === 'select') return { data: [...t.values()].filter(match).map(clone), error: null };
    if (op === 'upsert') {
      const key = payload[pk];
      const fields = defined(payload);
      let wrote = [];
      if (!t.has(key)) {
        t.set(key, { status: 'inactive', source: 'stripe', ...fields });
        wrote = [t.get(key)];
      } else if (!opts.ignoreDuplicates) {
        Object.assign(t.get(key), fields);
        wrote = [t.get(key)];
      }
      return { data: returning ? wrote.map(clone) : null, error: null };
    }
    if (op === 'update') {
      const hit = [...t.values()].filter(match);
      for (const row of hit) Object.assign(row, defined(payload));
      return { data: returning ? hit.map(clone) : null, error: null };
    }
    if (op === 'delete') {
      for (const [k, row] of t) if (match(row)) t.delete(k);
      return { data: null, error: null };
    }
    throw new Error(`unexpected op ${op}`);
  };
  const api = {
    select() {
      if (op !== 'select') returning = true;
      return api;
    },
    eq(col, val) {
      filters.push([col, val]);
      return api;
    },
    is(col, val) {
      filters.push([col, val, true]);
      return api;
    },
    upsert(row, o = {}) {
      op = 'upsert';
      payload = row;
      opts = o;
      return api;
    },
    insert(row) {
      return api.upsert(row, { ignoreDuplicates: true });
    },
    update(fields) {
      op = 'update';
      payload = fields;
      return api;
    },
    delete() {
      op = 'delete';
      return api;
    },
    async single() {
      const r = await run();
      if (r.error) return r;
      return r.data.length ? { data: r.data[0], error: null } : { data: null, error: { code: 'PGRST116', message: 'no rows' } };
    },
    async maybeSingle() {
      const r = await run();
      if (r.error) return r;
      return { data: r.data[0] || null, error: null };
    },
    then(resolve, reject) {
      return run().then(resolve, reject);
    },
  };
  return api;
}
const fakeSupabase = { from: query };
const supabasePath = require.resolve('../lib/supabase.js');
require.cache[supabasePath] = {
  id: supabasePath,
  filename: supabasePath,
  loaded: true,
  exports: { getSupabaseClient: () => (db.offline ? null : fakeSupabase), isSupabaseAvailable: () => !db.offline },
};

// The real SDK (so constructEvent checks real signatures), its API calls faked.
const RealStripe = require('stripe');
const stripeApi = {
  subs: new Map(),
  sessions: new Map(),
  checkouts: [],
  portals: [],
  retrieveFails: false,
  createFails: null,
  portalFails: false,
  sessionReadFails: false,
  expireFails: null,
};
const stripeApiError = (message, extra) => Object.assign(new Error(message), extra);
// Calls held until the bench lets them go (B2): a Stripe that stops answering.
const held = { sessionRead: null, create: null, portal: null };
function FakeStripe(key, options) {
  const s = RealStripe(key, options);
  s.subscriptions = {
    async retrieve(id) {
      if (stripeApi.retrieveFails) throw stripeApiError('An error occurred with our connection to Stripe.', { type: 'StripeConnectionError' });
      const sub = stripeApi.subs.get(id);
      if (!sub) throw stripeApiError(`No such subscription: '${id}'`, { type: 'StripeInvalidRequestError', code: 'resource_missing', statusCode: 404 });
      return clone(sub);
    },
  };
  s.customers = {
    async retrieve(id) {
      return { id, deleted: true };
    },
  };
  s.checkout = {
    sessions: {
      async create(params) {
        if (held.create) await held.create;
        const refused = stripeApi.createFails && stripeApi.createFails(params);
        if (refused) throw refused;
        stripeApi.checkouts.push(clone(params));
        const n = stripeApi.checkouts.length;
        const session = { id: `cs_test_${n}`, object: 'checkout.session', status: 'open', url: `https://checkout.stripe.test/c/pay/${n}`, customer: params.customer || null, subscription: null };
        stripeApi.sessions.set(session.id, session);
        return clone(session);
      },
      async retrieve(id) {
        if (held.sessionRead) await held.sessionRead;
        if (stripeApi.sessionReadFails) throw stripeApiError('An error occurred with our connection to Stripe.', { type: 'StripeConnectionError' });
        const session = stripeApi.sessions.get(id);
        if (!session) throw stripeApiError(`No such checkout.session: '${id}'`, { type: 'StripeInvalidRequestError', code: 'resource_missing', statusCode: 404 });
        return clone(session);
      },
      async expire(id) {
        const refused = stripeApi.expireFails && stripeApi.expireFails(id);
        if (refused) throw refused;
        const session = stripeApi.sessions.get(id);
        if (!session) throw stripeApiError(`No such checkout.session: '${id}'`, { type: 'StripeInvalidRequestError', code: 'resource_missing', statusCode: 404 });
        if (session.status !== 'open') throw stripeApiError('Only Checkout Sessions with a status in ["open"] can be expired.', { type: 'StripeInvalidRequestError', statusCode: 400 });
        session.status = 'expired';
        return clone(session);
      },
      async list() {
        return { data: [] };
      },
    },
  };
  s.billingPortal = {
    sessions: {
      async create(params) {
        if (held.portal) await held.portal;
        if (stripeApi.portalFails) throw stripeApiError('No configuration provided and your test mode default configuration has not been created.', { type: 'StripeInvalidRequestError' });
        stripeApi.portals.push(clone(params));
        return { url: 'https://billing.stripe.test/p/session/test' };
      },
    },
  };
  return s;
}
const stripeModulePath = require.resolve('stripe');
require.cache[stripeModulePath].exports = FakeStripe;

process.env.STRIPE_SECRET_KEY = 'sk_test_bench';
process.env.STRIPE_PRICE_MONTHLY = 'price_monthly';
process.env.STRIPE_PRICE_YEARLY = 'price_yearly';
const SECRET = 'whsec_bench';
const signer = RealStripe('sk_test_bench');

// webhooks.js carries Vercel's `export const config` beside module.exports;
// Vercel's build compiles it to CommonJS, so load it the same way.
function loadHandler(rel) {
  const file = require.resolve(rel);
  const src = readFileSync(file, 'utf8').replace(/^export const config\b/m, 'const config');
  const m = new Module(file);
  m.filename = file;
  m.paths = Module._nodeModulePaths(dirname(file));
  m._compile(src, file);
  return m.exports;
}
quiet();
const checkout = loadHandler('../api/stripe/create-checkout-session.js');
const portal = loadHandler('../api/stripe/create-portal-session.js');
const webhook = loadHandler('../api/stripe/webhooks.js');
loud();
// The copy of lib/stripe.js these handlers hold (section 8 loads another).
const handlersStripe = require('../lib/stripe.js');

async function respond(handler, req) {
  // Answered once the handler settles, so its logs stay quiet to the end.
  let answer = { status: 'no answer' };
  const resolve = (value) => {
    answer = value;
  };
  {
    const res = {
      statusCode: 200,
      headers: {},
      setHeader(k, v) {
        this.headers[k] = v;
      },
      status(code) {
        this.statusCode = code;
        return this;
      },
      json(body) {
        resolve({ status: this.statusCode, body });
      },
      redirect(code, url) {
        resolve({ status: code, location: url });
      },
      end() {
        resolve({ status: this.statusCode, body: null });
      },
    };
    quiet();
    try {
      await handler(req, res);
    } catch (e) {
      resolve({ status: 'threw', error: e });
    } finally {
      loud();
    }
  }
  return answer;
}
const form = (handler, body, headers = {}) => respond(handler, { method: 'POST', headers, body });
function deliver(event, { sign = true, signature } = {}) {
  const payload = JSON.stringify(event);
  const req = Readable.from([Buffer.from(payload)]);
  req.method = 'POST';
  req.headers = {};
  if (signature) req.headers['stripe-signature'] = signature;
  else if (sign) req.headers['stripe-signature'] = signer.webhooks.generateTestHeaderString({ payload, secret: SECRET });
  return respond(webhook, req);
}

// A form POST sent back into the app: the Settings page, with what went wrong.
const APP = 'http://localhost:5173';
function backInApp(r) {
  if (r.status !== 303 || typeof r.location !== 'string') return null;
  const u = new URL(r.location);
  if (u.origin + u.pathname !== `${APP}/settings`) return null;
  return Object.fromEntries(u.searchParams);
}
const sameJson = (a, b) => JSON.stringify(a) === JSON.stringify(b);

const ME = 'did:plc:benchsupporteraaaaaaaaaa';
const VICTIM = 'did:plc:benchvictimaaaaaaaaaaaaa';
const supporter = (did) => rows('trackerapp_supporters').get(did);
rows('trackerapp_frontend_sessions').set('tok-me', { token: 'tok-me', user_did: ME, expires_at: new Date(Date.now() + 86400e3).toISOString() });

let n = 0;
function subscription({ did, price = 'price_monthly', status = 'active', id } = {}) {
  n++;
  return {
    id: id || `sub_${n}`,
    object: 'subscription',
    status,
    customer: `cus_${n}`,
    items: { object: 'list', data: [{ id: `si_${n}`, price: { id: price } }] },
    metadata: { user_did: did, user_handle: 'bench.test' },
  };
}
// Stripe holds `sub` as it is now; the event carries `payload` (default: the same).
function event(type, sub, payload = sub) {
  stripeApi.subs.set(sub.id, sub);
  return { id: `evt_${++n}`, object: 'event', type, data: { object: payload } };
}

/* ==========================================================================
   1. Checkout: the account is the session's, the price is ours
   ========================================================================== */
group('1. checkout (stripe-1)');
{
  stripeApi.checkouts.length = 0;
  let r = await form(checkout, { plan: 'monthly', user_did: VICTIM, user_handle: 'victim.test', price_id: 'price_someone_elses' });
  ok(sameJson(backInApp(r), { support: 'error', reason: 'signed_out', from: 'checkout', plan: 'monthly' }), `a checkout with no session is refused, back in the app (got ${r.status} ${r.location})`);
  ok(stripeApi.checkouts.length === 0, 'no Stripe session was made for it');

  r = await form(checkout, { plan: 'monthly', session_token: 'tok-unknown' });
  ok(backInApp(r)?.reason === 'signed_out', `an unknown session token is refused (got ${r.status} ${r.location})`);
  r = await form(checkout, { plan: 'monthly' }, { authorization: 'Bearer tok-unknown' });
  ok(r.status === 401 && r.body?.code === 'signed_out', `a Bearer caller gets the status and JSON (got ${r.status} ${r.body?.code})`);

  r = await form(checkout, { plan: 'monthly', session_token: 'tok-me', user_did: VICTIM, user_handle: 'Me.Bench.Test', price_id: 'price_someone_elses' });
  const made = stripeApi.checkouts.at(-1);
  ok(r.status === 303 && /^https:\/\/checkout\.stripe\.test\//.test(r.location || ''), `a signed-in checkout redirects to Stripe (got ${r.status})`);
  ok(made?.metadata?.user_did === ME, `the account is the session's, not the form's (got ${made?.metadata?.user_did})`);
  ok(made?.subscription_data?.metadata?.user_did === ME, 'the subscription carries the session account too');
  ok(made?.line_items?.[0]?.price === 'price_monthly', `the price is the plan's, never the form's price_id (got ${made?.line_items?.[0]?.price})`);
  ok(made?.metadata?.user_handle === 'me.bench.test', `a handle is kept as a display hint, lowercased (got ${made?.metadata?.user_handle})`);

  r = await form(checkout, { plan: 'yearly', user_handle: '<b>not a handle</b>' }, { authorization: 'Bearer tok-me' });
  ok(r.status === 303 && stripeApi.checkouts.at(-1)?.line_items?.[0]?.price === 'price_yearly', 'a Bearer session and the yearly plan work');
  ok(stripeApi.checkouts.at(-1)?.metadata?.user_handle === '', 'something that is not a handle is dropped');

  const before = stripeApi.checkouts.length;
  r = await form(checkout, { price_id: 'price_monthly', session_token: 'tok-me' });
  ok(sameJson(backInApp(r), { support: 'error', reason: 'failed', from: 'checkout' }), `a bare price_id is not a plan (got ${r.status} ${r.location})`);
  r = await form(checkout, { plan: 'constructor', session_token: 'tok-me' });
  ok(backInApp(r)?.reason === 'failed' && !('plan' in backInApp(r)), `a plan name that is not ours is refused, and not sent back (got ${r.status} ${r.location})`);
  r = await form(checkout, { plan: 'constructor' }, { authorization: 'Bearer tok-me' });
  ok(r.status === 400, `... a 400 for a Bearer caller (got ${r.status})`);
  ok(stripeApi.checkouts.length === before, 'none made a Stripe session');

  db.fail = (op, name) => name === 'trackerapp_frontend_sessions';
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-blip' });
  const bearerBlip = await form(checkout, { plan: 'monthly' }, { authorization: 'Bearer tok-blip-2' });
  db.fail = null;
  ok(backInApp(r)?.reason === 'unavailable', `a session store blip is "unavailable", not a dead session (got ${r.status} ${r.location})`);
  ok(bearerBlip.status === 503, `... a 503 for a Bearer caller (got ${bearerBlip.status})`);
}

/* ==========================================================================
   2. The webhook only reads signed events, and only with its secret set
   ========================================================================== */
group('2. webhook signatures (stripe-2)');
{
  delete process.env.STRIPE_WEBHOOK_SECRET;
  const forged = subscription({ did: 'did:plc:benchforgedaaaaaaaaaaaaa', id: 'sub_forged' });
  let r = await deliver({ type: 'customer.subscription.updated', data: { object: forged } }, { sign: false });
  ok(r.status === 503, `with no signing secret the webhook refuses (got ${r.status})`);
  ok(!supporter('did:plc:benchforgedaaaaaaaaaaaaa'), 'an unsigned body writes nothing');

  process.env.STRIPE_WEBHOOK_SECRET = SECRET;
  r = await deliver({ type: 'customer.subscription.updated', data: { object: forged } }, { sign: false });
  ok(r.status === 400, `an unsigned body is refused (got ${r.status})`);
  r = await deliver({ type: 'customer.subscription.updated', data: { object: forged } }, { signature: 't=1,v1=deadbeef' });
  ok(r.status === 400, `a bad signature is refused (got ${r.status})`);
  ok(!supporter('did:plc:benchforgedaaaaaaaaaaaaa'), 'neither wrote anything');

  const good = subscription({ did: ME });
  r = await deliver(event('customer.subscription.created', good));
  ok(r.status === 200, `a signed event is read (got ${r.status})`);
  ok(supporter(ME)?.status === 'active' && supporter(ME)?.tier === 'monthly', 'it marks the supporter active on its plan');
  ok(supporter(ME)?.stripe_subscription === good.id && supporter(ME)?.stripe_customer === good.customer, 'the row tracks that subscription');
}

/* ==========================================================================
   3. The row follows Stripe's current view of the subscription it tracks
   ========================================================================== */
group('3. ordering, retries and prices (stripe-1, stripe-3)');
{
  // A price that is not ours never turns the badge on.
  const foreignDid = 'did:plc:benchforeignaaaaaaaaaaaa';
  let r = await deliver(event('customer.subscription.created', subscription({ did: foreignDid, price: 'price_someone_elses' })));
  ok(r.status === 200, `a subscription on another price is acknowledged (got ${r.status})`);
  ok(supporter(foreignDid)?.status !== 'active', `it never marks the account active (got ${supporter(foreignDid)?.status})`);

  // Cancel and resubscribe: the new one lands first, then the old one's end.
  const u = 'did:plc:benchresubscribeaaaaaaaa';
  const oldSub = subscription({ did: u, price: 'price_monthly' });
  await deliver(event('customer.subscription.created', oldSub));
  const newSub = subscription({ did: u, price: 'price_yearly' });
  await deliver(event('customer.subscription.created', newSub));
  r = await deliver(event('customer.subscription.deleted', { ...oldSub, status: 'canceled' }));
  ok(r.status === 200, `the old subscription's end is acknowledged (got ${r.status})`);
  ok(supporter(u)?.status === 'active' && supporter(u)?.stripe_subscription === newSub.id, `an older subscription's end leaves the new one on (got ${supporter(u)?.status} ${supporter(u)?.stripe_subscription})`);
  ok(supporter(u)?.stripe_customer === newSub.customer, 'Manage still opens the new subscription\'s customer');

  // A retried "active" for a subscription Stripe has since cancelled.
  const v = 'did:plc:benchretriedaaaaaaaaaaaa';
  const sub = subscription({ did: v });
  await deliver(event('customer.subscription.created', sub));
  r = await deliver(event('customer.subscription.updated', { ...sub, status: 'canceled' }, sub));
  ok(r.status === 200 && supporter(v)?.status === 'inactive', `Stripe's current state wins over a stale "active" payload (got ${supporter(v)?.status})`);

  // ... and one that arrives after a resubscription.
  const v2 = subscription({ did: v, price: 'price_yearly' });
  await deliver(event('customer.subscription.created', v2));
  await deliver(event('customer.subscription.updated', { ...sub, status: 'canceled' }, { ...sub, status: 'active' }));
  ok(supporter(v)?.status === 'active' && supporter(v)?.stripe_subscription === v2.id, 'a stale event for an old subscription leaves the current one alone');

  // A subscription Stripe no longer has reads as ended.
  const w = 'did:plc:benchgoneaaaaaaaaaaaaaaa';
  const gone = subscription({ did: w });
  await deliver(event('customer.subscription.created', gone));
  stripeApi.subs.delete(gone.id);
  r = await deliver({ id: 'evt_gone', type: 'customer.subscription.deleted', data: { object: { ...gone, status: 'canceled' } } });
  ok(r.status === 200 && supporter(w)?.status === 'inactive', `a subscription Stripe no longer has turns its row off (got ${r.status} ${supporter(w)?.status})`);
  ok(supporter(w)?.tier === 'monthly', 'its tier is kept for history');

  // The first event for a new account can be an incomplete subscription.
  const x = 'did:plc:benchincompleteaaaaaaaaa';
  const inc = subscription({ did: x, status: 'incomplete' });
  await deliver(event('customer.subscription.created', inc));
  ok(supporter(x)?.status === 'inactive' && supporter(x)?.stripe_subscription === inc.id, 'an incomplete first subscription is recorded inactive');
  await deliver(event('customer.subscription.updated', { ...inc, status: 'active' }));
  ok(supporter(x)?.status === 'active', 'and turns on once it pays');

  // A row nobody's subscription tracks (a comped supporter) is never turned off.
  const y = 'did:plc:benchcompedaaaaaaaaaaaaa';
  rows('trackerapp_supporters').set(y, { did: y, status: 'active', source: 'manual', tier: 'monthly' });
  await deliver(event('customer.subscription.deleted', subscription({ did: y, status: 'canceled' })));
  ok(supporter(y)?.status === 'active', 'a subscription the row does not track cannot end it');

  // The plan's price id is replaced (prices can't be edited in Stripe, so a new
  // price means a new id): a supporter still paying on the old one keeps it.
  const r2 = 'did:plc:benchrotatedaaaaaaaaaaaa';
  const legacy = subscription({ did: r2, price: 'price_monthly' });
  await deliver(event('customer.subscription.created', legacy));
  process.env.STRIPE_PRICE_MONTHLY = 'price_monthly_v2';
  r = await deliver(event('customer.subscription.updated', legacy));
  ok(r.status === 200 && supporter(r2)?.status === 'active' && supporter(r2)?.tier === 'monthly', `a renewal on a price that left PLAN_ENV keeps the badge (got ${r.status} ${supporter(r2)?.status} ${supporter(r2)?.tier})`);
  // ... and a foreign price beside it changes nothing.
  r = await deliver(event('customer.subscription.created', subscription({ did: r2, price: 'price_someone_elses' })));
  ok(r.status === 200 && supporter(r2)?.stripe_subscription === legacy.id, 'a foreign price never takes over a supporter row');
  r = await deliver(event('customer.subscription.deleted', { ...legacy, status: 'canceled' }));
  ok(r.status === 200 && supporter(r2)?.status === 'inactive', `the old price ending still ends it (got ${supporter(r2)?.status})`);
  process.env.STRIPE_PRICE_MONTHLY = 'price_monthly';

  // A paying subscription on a foreign price, with no row: nothing is written.
  const f2 = 'did:plc:benchforeigntwoaaaaaaaaa';
  r = await deliver(event('customer.subscription.updated', subscription({ did: f2, price: 'price_someone_elses' })));
  ok(r.status === 200 && !supporter(f2), 'a foreign price writes no row');
}

/* ==========================================================================
   4. A write that fails is retried by Stripe
   ========================================================================== */
group('4. failed writes answer 500 (stripe-4)');
{
  const z = 'did:plc:benchfailingaaaaaaaaaaaa';
  db.fail = (op, name) => name === 'trackerapp_supporters' && op !== 'select';
  let r = await deliver(event('customer.subscription.created', subscription({ did: z })));
  db.fail = null;
  ok(r.status === 500, `a failed upsert answers 500 (got ${r.status})`);
  ok(!supporter(z), 'and wrote nothing');

  db.offline = true;
  r = await deliver(event('customer.subscription.created', subscription({ did: z })));
  db.offline = false;
  ok(r.status === 500, `no Supabase answers 500 (got ${r.status})`);

  const ended = subscription({ did: ME, status: 'canceled', id: supporter(ME).stripe_subscription });
  db.fail = (op, name) => name === 'trackerapp_supporters' && op !== 'select';
  r = await deliver(event('customer.subscription.deleted', ended));
  db.fail = null;
  ok(r.status === 500 && supporter(ME)?.status === 'active', `a failed deactivation answers 500 and leaves the row (got ${r.status})`);

  stripeApi.retrieveFails = true;
  r = await deliver(event('customer.subscription.updated', subscription({ did: z })));
  stripeApi.retrieveFails = false;
  ok(r.status === 500, `Stripe unreachable answers 500 (got ${r.status})`);

  r = await deliver(event('customer.subscription.deleted', ended));
  ok(r.status === 200 && supporter(ME)?.status === 'inactive', 'the retried deactivation then lands');
}

/* ==========================================================================
   5. The billing portal
   ========================================================================== */
group('5. billing portal');
{
  let r = await form(portal, {});
  ok(sameJson(backInApp(r), { support: 'error', reason: 'signed_out', from: 'manage' }), `no session is refused, back in the app (got ${r.status} ${r.location})`);
  db.fail = (op, name) => name === 'trackerapp_frontend_sessions';
  r = await form(portal, { session_token: 'tok-blip-portal' });
  db.fail = null;
  ok(backInApp(r)?.reason === 'unavailable', `a session store blip is "unavailable", not a dead session (got ${r.status} ${r.location})`);
  r = await form(portal, { session_token: 'tok-me' });
  ok(r.status === 303 && stripeApi.portals.at(-1)?.customer === supporter(ME).stripe_customer, `the portal opens the session account's own customer (got ${r.status})`);
}

/* ==========================================================================
   6. One account, one paying subscription (B3-1)
   ========================================================================== */
group('6. a second checkout (B3-1)');
{
  const T = 'did:plc:benchtwiceaaaaaaaaaaaaaa';
  rows('trackerapp_frontend_sessions').set('tok-twice', { token: 'tok-twice', user_did: T, expires_at: new Date(Date.now() + 86400e3).toISOString() });

  let r = await form(checkout, { plan: 'monthly', session_token: 'tok-twice' });
  ok(r.status === 303 && /^https:\/\/checkout\.stripe\.test\//.test(r.location || ''), `a first checkout goes to Stripe (got ${r.status})`);
  ok(!('customer' in stripeApi.checkouts.at(-1)), 'with no customer: Stripe makes one');

  const first = subscription({ did: T });
  await deliver(event('customer.subscription.created', first));
  ok(supporter(T)?.status === 'active' && supporter(T)?.stripe_customer === first.customer, 'it pays and the row tracks it');

  const before = stripeApi.checkouts.length;
  r = await form(checkout, { plan: 'yearly', session_token: 'tok-twice' });
  ok(sameJson(backInApp(r), { support: 'already', from: 'checkout' }), `a second checkout while one pays goes back to the app (got ${r.status} ${r.location})`);
  r = await form(checkout, { plan: 'yearly' }, { authorization: 'Bearer tok-twice' });
  ok(r.status === 409 && r.body?.code === 'already_supporter', `... a 409 for a Bearer caller (got ${r.status} ${r.body?.code})`);
  ok(stripeApi.checkouts.length === before, 'no second Stripe session was made');

  db.fail = (op, name) => name === 'trackerapp_supporters' && op === 'select';
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-twice' });
  db.fail = null;
  ok(backInApp(r)?.reason === 'unavailable' && stripeApi.checkouts.length === before, `a row that can't be read is not "no subscription" (got ${r.status} ${r.location})`);

  // It ends; supporting again reuses the customer, so Manage reaches both.
  await deliver(event('customer.subscription.deleted', { ...first, status: 'canceled' }));
  ok(supporter(T)?.status === 'inactive', 'the subscription ended');
  r = await form(checkout, { plan: 'yearly', session_token: 'tok-twice' });
  ok(r.status === 303 && stripeApi.checkouts.at(-1)?.customer === first.customer, `supporting again reuses the account's customer (got ${r.status} ${stripeApi.checkouts.at(-1)?.customer})`);

  // A customer deleted in Stripe: checkout goes on without it.
  rows('trackerapp_supporters').get(T).stripe_customer = 'cus_gone';
  stripeApi.createFails = (params) =>
    params.customer === 'cus_gone' ? stripeApiError("No such customer: 'cus_gone'", { type: 'StripeInvalidRequestError', code: 'resource_missing', param: 'customer', statusCode: 400 }) : null;
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-twice' });
  stripeApi.createFails = null;
  ok(r.status === 303 && /^https:\/\/checkout\.stripe\.test\//.test(r.location || '') && !('customer' in stripeApi.checkouts.at(-1)), `a customer Stripe no longer has: a new one (got ${r.status} ${r.location})`);

  // A row left active on a subscription Stripe has ended (an event that never
  // landed, or a row written under test keys before the switch to live ones)
  // doesn't refuse checkout for good; one still paying (past_due) does, and so
  // does the row's word when Stripe can't be asked.
  const S = 'did:plc:benchstalerowaaaaaaaaaa';
  rows('trackerapp_frontend_sessions').set('tok-stale', { token: 'tok-stale', user_did: S, expires_at: new Date(Date.now() + 86400e3).toISOString() });
  const staleRow = (sub) => rows('trackerapp_supporters').set(S, { did: S, status: 'active', source: 'stripe', tier: 'monthly', stripe_customer: 'cus_stale', stripe_subscription: sub });
  const priced = { object: 'list', data: [{ id: 'si_stale', price: { id: 'price_monthly' } }] };
  staleRow('sub_stale');
  stripeApi.subs.set('sub_stale', { id: 'sub_stale', object: 'subscription', status: 'canceled', customer: 'cus_stale', items: priced, metadata: { user_did: S } });
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-stale' });
  ok(r.status === 303 && /^https:\/\/checkout\.stripe\.test\//.test(r.location || '') && stripeApi.checkouts.at(-1)?.customer === 'cus_stale', `a row left active on a subscription Stripe ended doesn't refuse checkout (got ${r.status} ${r.location})`);
  staleRow('sub_never_seen');
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-stale' });
  ok(r.status === 303 && /^https:\/\/checkout\.stripe\.test\//.test(r.location || ''), `... nor one on a subscription Stripe doesn't have (got ${r.status} ${r.location})`);
  staleRow('sub_stale');
  stripeApi.subs.set('sub_stale', { ...stripeApi.subs.get('sub_stale'), status: 'past_due' });
  const beforeStale = stripeApi.checkouts.length;
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-stale' });
  ok(backInApp(r)?.support === 'already' && stripeApi.checkouts.length === beforeStale, `a subscription still paying (past_due) is refused a second (got ${r.status} ${r.location})`);
  stripeApi.retrieveFails = true;
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-stale' });
  stripeApi.retrieveFails = false;
  ok(backInApp(r)?.support === 'already' && stripeApi.checkouts.length === beforeStale, `Stripe not answering: the row's word stands (got ${r.status} ${r.location})`);

  // A row nobody's subscription tracks (comped, Patreon) never blocks Stripe.
  const C = 'did:plc:benchcompedtwoaaaaaaaaa';
  rows('trackerapp_supporters').set(C, { did: C, status: 'active', source: 'manual', tier: 'monthly' });
  rows('trackerapp_frontend_sessions').set('tok-comped', { token: 'tok-comped', user_did: C, expires_at: new Date(Date.now() + 86400e3).toISOString() });
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-comped' });
  ok(r.status === 303 && /^https:\/\/checkout\.stripe\.test\//.test(r.location || ''), `a comped supporter can still subscribe (got ${r.status})`);
}

/* ==========================================================================
   7. A plan's retired price still counts (B3-2)
   ========================================================================== */
group('7. retired prices (B3-2)');
{
  const lib = require('../lib/stripe.js');
  quiet();
  const parsed = lib.previousPrices(' monthly:price_old_m , yearly:price_old_y, constructor:price_x, price_bare, monthly: ,');
  loud();
  ok(sameJson([...parsed], [['price_old_m', 'monthly'], ['price_old_y', 'yearly']]), `STRIPE_PRICE_PREVIOUS keeps only plan:price pairs for our plans (got ${JSON.stringify([...parsed])})`);

  // The owner moves monthly to a new price; a Checkout opened on the old one is paid after.
  process.env.STRIPE_PRICE_MONTHLY = 'price_monthly_v2';
  const P = 'did:plc:benchlatepayeraaaaaaaaa';
  let r = await deliver(event('customer.subscription.created', subscription({ did: P, price: 'price_monthly' })));
  ok(r.status === 200 && !supporter(P), 'unlisted, the old price turns nothing on (as before)');

  process.env.STRIPE_PRICE_PREVIOUS = 'monthly:price_monthly';
  const late = subscription({ did: P, price: 'price_monthly' });
  r = await deliver(event('customer.subscription.created', late));
  ok(r.status === 200 && supporter(P)?.status === 'active' && supporter(P)?.tier === 'monthly' && supporter(P)?.stripe_subscription === late.id, `listed in STRIPE_PRICE_PREVIOUS, it counts as monthly (got ${supporter(P)?.status} ${supporter(P)?.tier})`);

  const N = 'did:plc:benchnewpriceaaaaaaaaaa';
  rows('trackerapp_frontend_sessions').set('tok-new', { token: 'tok-new', user_did: N, expires_at: new Date(Date.now() + 86400e3).toISOString() });
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-new' });
  ok(r.status === 303 && stripeApi.checkouts.at(-1)?.line_items?.[0]?.price === 'price_monthly_v2', `checkout only ever offers the current price (got ${stripeApi.checkouts.at(-1)?.line_items?.[0]?.price})`);

  const F = 'did:plc:benchforeignthreeaaaaaa';
  r = await deliver(event('customer.subscription.created', subscription({ did: F, price: 'price_someone_elses' })));
  ok(r.status === 200 && !supporter(F), 'a price nobody listed still writes no row');
  delete process.env.STRIPE_PRICE_PREVIOUS;
  process.env.STRIPE_PRICE_MONTHLY = 'price_monthly';
}

/* ==========================================================================
   8. A form POST always lands back in the app (B3-n2)
   ========================================================================== */
group('8. every form answer is a 303 (B3-n2)');
{
  // A Stripe API error: back to the app, and Stripe's words stay out of the address.
  stripeApi.createFails = () => stripeApiError('No such price: price_monthly; a similar object exists in live mode', { type: 'StripeInvalidRequestError' });
  let r = await form(checkout, { plan: 'monthly', session_token: 'tok-new' });
  stripeApi.createFails = null;
  ok(sameJson(backInApp(r), { support: 'error', reason: 'failed', from: 'checkout', plan: 'monthly' }) && !/price_monthly;/.test(r.location), `a Stripe error goes back to the app with a code (got ${r.status} ${r.location})`);

  // The portal: no customer, a row that can't be read, Stripe failing.
  const R = 'did:plc:benchnocustomeraaaaaaaa';
  rows('trackerapp_supporters').set(R, { did: R, status: 'active', source: 'manual' });
  rows('trackerapp_frontend_sessions').set('tok-nocus', { token: 'tok-nocus', user_did: R, expires_at: new Date(Date.now() + 86400e3).toISOString() });
  r = await form(portal, { session_token: 'tok-nocus' });
  ok(sameJson(backInApp(r), { support: 'error', reason: 'not_found', from: 'manage' }), `no customer on file goes back to the app (got ${r.status} ${r.location})`);
  r = await form(portal, {}, { authorization: 'Bearer tok-nocus' });
  ok(r.status === 404 && r.body?.code === 'not_found', `... a 404 for a Bearer caller (got ${r.status})`);
  db.fail = (op, name) => name === 'trackerapp_supporters' && op === 'select';
  r = await form(portal, { session_token: 'tok-me' });
  db.fail = null;
  ok(backInApp(r)?.reason === 'unavailable', `a row that can't be read is "unavailable" (got ${r.status} ${r.location})`);
  stripeApi.portalFails = true;
  r = await form(portal, { session_token: 'tok-me' });
  stripeApi.portalFails = false;
  ok(backInApp(r)?.reason === 'failed', `a portal Stripe refuses goes back to the app (got ${r.status} ${r.location})`);

  // Stripe not set up on this backend: a fresh copy of the handlers with no key.
  const libPath = require.resolve('../lib/stripe.js');
  const key = process.env.STRIPE_SECRET_KEY;
  delete require.cache[libPath];
  delete process.env.STRIPE_SECRET_KEY;
  quiet();
  const bareCheckout = loadHandler('../api/stripe/create-checkout-session.js');
  const barePortal = loadHandler('../api/stripe/create-portal-session.js');
  loud();
  r = await form(bareCheckout, { plan: 'yearly', session_token: 'tok-me' });
  ok(sameJson(backInApp(r), { support: 'error', reason: 'unavailable', from: 'checkout', plan: 'yearly' }), `checkout with Stripe unset goes back to the app (got ${r.status} ${r.location})`);
  r = await form(barePortal, { session_token: 'tok-me' });
  ok(backInApp(r)?.reason === 'unavailable', `the portal too (got ${r.status} ${r.location})`);
  r = await form(barePortal, {}, { authorization: 'Bearer tok-me' });
  ok(r.status === 503, `... a 503 for a Bearer caller (got ${r.status})`);
  process.env.STRIPE_SECRET_KEY = key;

  const lib = require('../lib/stripe.js');
  ok(lib.supportReturnUrl('https://app.example/', { reason: '<script>', from: 'x', plan: 'constructor' }) === 'https://app.example/settings?support=error&reason=failed', 'the return address takes only known codes, plans and steps');
}

/* ==========================================================================
   9. The app's side: unknown is not "no", and every way back is said (B3-n1, B3-n2)
   ========================================================================== */
group('9. the app: useSupportInfo and useSupportReturn (B3-n1, B3-n2)');
{
  const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
  let esbuild = null;
  try {
    // The app's own esbuild (the repo root's npm install), not the backend's.
    esbuild = await import(pathToFileURL(createRequire(join(ROOT, 'package.json')).resolve('esbuild')).href);
  } catch {}
  ok(!!esbuild, 'esbuild loads from the repo root (run npm install there)');
  if (esbuild) {
    const stubs = {
      'services/supporterService.js': `export const PATREON_URL = ''; export const stripeEnabled = true;
        export function startCheckout(c, plan) { globalThis.__ui.checkouts.push(plan) }
        export function openBillingPortal() { globalThis.__ui.portals++ }
        export async function fetchSupportInfo() { return globalThis.__ui.answer() }`,
      'useAuth.js': 'export function useAuth() { return {} }',
      'state/toastStore.js': 'export function pushToast(message, type, ttl, action) { globalThis.__ui.toasts.push({ message, type, action }) }',
    };
    const build = await esbuild.build({
      stdin: {
        contents: "export * from './useSupportInfo.js'; export { supportReturnNote } from './useSupportReturn.js'",
        resolveDir: join(ROOT, 'src/hooks'),
        loader: 'js',
      },
      bundle: true,
      write: false,
      format: 'esm',
      platform: 'node',
      logLevel: 'silent',
      define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
      plugins: [
        {
          name: 'stubs',
          setup(b) {
            b.onResolve({ filter: /.*/ }, (args) => {
              const hit = Object.keys(stubs).find((k) => args.path.endsWith(k));
              return hit ? { path: hit, namespace: 'stub' } : undefined;
            });
            b.onLoad({ filter: /.*/, namespace: 'stub' }, (args) => ({ contents: stubs[args.path], loader: 'js' }));
          },
        },
      ],
    });
    const H = await import(`data:text/javascript;base64,${Buffer.from(build.outputFiles[0].text).toString('base64')}`);
    const ui = (globalThis.__ui = { checkouts: [], portals: 0, toasts: [], answer: () => ({ ok: false, supporter: null, stripeConfigured: null }) });
    const client = { session: { did: 'did:plc:alex' } };
    const failed = () => ({ ok: false, supporter: null, stripeConfigured: null });
    const paying = () => ({ ok: true, supporter: { active: true, tier: 'monthly', source: 'stripe' }, stripeConfigured: true });
    const notPaying = () => ({ ok: true, supporter: null, stripeConfigured: true });

    // A cold load whose first read fails: unknown, and checkout waits.
    ui.answer = failed;
    await H.readSupportStatus(client, { force: true });
    const cold = H.getSupportSnapshot();
    ok(cold.known === false && cold.supporter === null, `a cold failed read is unknown (got ${JSON.stringify(cold)})`);
    ok(H.checkoutGate(cold, 'did:plc:alex') === 'unknown', 'and the gate says unknown, not open');
    ok((await H.beginCheckout(client, 'monthly')) === 'unknown' && ui.checkouts.length === 0, 'checkout asks again, and still unanswered it does not open');
    const told = ui.toasts.at(-1);
    ok(told?.type === 'error' && told?.action?.label === 'Try again', `it says so, with Try again (got ${JSON.stringify(told)})`);

    // Asked again, the answer says this account pays: no second subscription.
    ui.answer = paying;
    await told.action.onAction();
    ok(ui.checkouts.length === 0 && ui.toasts.at(-1)?.message === H.ALREADY_SUPPORTER, `a supporter whose status comes back is not sent to checkout (got ${ui.checkouts.join(',')} ${ui.toasts.at(-1)?.message})`);
    ok(H.getSupportSnapshot().known === true, 'an answered read is known');

    // Known and paying, a later failed read keeps it (as before).
    ui.answer = failed;
    await H.readSupportStatus(client, { force: true });
    ok(H.getSupportSnapshot().known === true && H.getSupportSnapshot().supporter?.active, 'a failed read after an answer keeps what was known');
    ok((await H.beginCheckout(client, 'yearly')) === 'already', 'and checkout stays shut');

    // Answered and not paying: checkout opens with the plan.
    ui.answer = notPaying;
    await H.readSupportStatus(client, { force: true });
    ok((await H.beginCheckout(client, 'yearly')) === 'started' && ui.checkouts.join(',') === 'yearly', `an answered "not a supporter" opens checkout (got ${ui.checkouts.join(',')})`);

    // Another account never inherits a known answer.
    ok(H.checkoutGate(H.getSupportSnapshot(), 'did:plc:other') === 'unknown', "another account's reading is not this one's");

    // The ways back from the backend and Stripe.
    const note = (q) => H.supportReturnNote(new URLSearchParams(q));
    ok(note('') === null && note('tab=x') === null, 'no support param: nothing to say');
    ok(note('support=already')?.message === H.ALREADY_SUPPORTER && !note('support=already').again, 'already a supporter');
    const ck = note('support=error&reason=unavailable&from=checkout&plan=yearly');
    ok(ck?.type === 'error' && ck.message === 'Couldn’t start checkout. Nothing was charged.' && ck.again?.from === 'checkout' && ck.again?.plan === 'yearly', `checkout that couldn't start, with Try again for the plan (got ${JSON.stringify(ck)})`);
    ok(note('support=error&reason=failed&from=checkout&plan=constructor')?.again === null, 'no plan of ours, no Try again');
    ok(note('support=error&reason=signed_out&from=checkout&plan=monthly')?.again === null, 'signed out: sign in, not Try again');
    const mg = note('support=error&reason=not_found&from=manage');
    ok(mg?.message === 'This account has no Stripe billing to manage.' && mg.again === null, `no billing to manage (got ${JSON.stringify(mg)})`);
    ok(note('support=error&reason=unavailable&from=manage')?.again?.from === 'manage', 'billing that could not open, with Try again');
    ok(note('support=success')?.recheck === true && note('support=cancelled')?.message === 'Checkout cancelled. Nothing was charged.', 'success and cancel still read as before');
    const said = ['already', 'error&reason=unavailable&from=checkout&plan=monthly', 'error&reason=signed_out&from=checkout', 'error&reason=failed&from=manage', 'error&reason=signed_out&from=manage', 'error&reason=not_found&from=manage'].map((q) => note(`support=${q}`).message);
    ok(said.every((m) => typeof m === 'string' && !/[—–!]/.test(m)), `the words: no dashes, no exclamation marks (${said.join(' | ')})`);
  }
}

/* ==========================================================================
   10. A checkout paid before its webhook lands (B14)
   ========================================================================== */
group('10. a second checkout before the first one\'s webhook (B14)');
{
  const signIn = (token, did) => rows('trackerapp_frontend_sessions').set(token, { token, user_did: did, expires_at: new Date(Date.now() + 86400e3).toISOString() });
  const lastId = () => `cs_test_${stripeApi.checkouts.length}`;
  const toStripe = (r) => r.status === 303 && /^https:\/\/checkout\.stripe\.test\//.test(r.location || '');
  // Stripe's side only: the session is paid and its subscription made, no event sent.
  const pay = (sessionId, sub) => {
    stripeApi.subs.set(sub.id, sub);
    Object.assign(stripeApi.sessions.get(sessionId), { status: 'complete', subscription: sub.id, customer: sub.customer });
  };

  const W = 'did:plc:benchwindowaaaaaaaaaaaaa';
  signIn('tok-window', W);
  let r = await form(checkout, { plan: 'monthly', session_token: 'tok-window' });
  const firstId = lastId();
  ok(toStripe(r) && r.location === stripeApi.sessions.get(firstId)?.url, `a first checkout goes to Stripe (got ${r.status} ${r.location})`);
  ok(supporter(W)?.stripe_checkout_session === firstId, `its session is recorded on the account's row before the redirect (got ${supporter(W)?.stripe_checkout_session})`);
  ok(supporter(W)?.status === 'inactive' && !supporter(W)?.stripe_subscription, 'a row that is not a badge and tracks no subscription');

  // Paid; the webhook hasn't landed, so the app still offers checkout.
  const paid = subscription({ did: W });
  pay(firstId, paid);
  const before = stripeApi.checkouts.length;
  r = await form(checkout, { plan: 'yearly', session_token: 'tok-window' });
  ok(sameJson(backInApp(r), { support: 'already', from: 'checkout' }), `a second checkout before the first one's webhook goes back to the app (got ${r.status} ${r.location})`);
  r = await form(checkout, { plan: 'yearly' }, { authorization: 'Bearer tok-window' });
  ok(r.status === 409 && r.body?.code === 'already_supporter', `... a 409 for a Bearer caller (got ${r.status} ${r.body?.code})`);
  ok(stripeApi.checkouts.length === before, 'no second Stripe session was made');

  stripeApi.sessionReadFails = true;
  r = await form(checkout, { plan: 'yearly', session_token: 'tok-window' });
  stripeApi.sessionReadFails = false;
  ok(backInApp(r)?.reason === 'unavailable' && stripeApi.checkouts.length === before, `a last checkout Stripe can't be asked about refuses another (got ${r.status} ${r.location})`);
  stripeApi.retrieveFails = true;
  r = await form(checkout, { plan: 'yearly', session_token: 'tok-window' });
  stripeApi.retrieveFails = false;
  ok(backInApp(r)?.reason === 'unavailable' && stripeApi.checkouts.length === before, `... and so does one whose subscription Stripe can't be asked about (got ${r.status} ${r.location})`);

  // The webhook lands and keeps the record; the subscription ends; support again.
  await deliver(event('customer.subscription.created', paid));
  ok(supporter(W)?.status === 'active' && supporter(W)?.stripe_subscription === paid.id && supporter(W)?.stripe_checkout_session === firstId, 'the webhook turns the row on and leaves the record');
  await deliver(event('customer.subscription.deleted', { ...paid, status: 'canceled' }));
  r = await form(checkout, { plan: 'yearly', session_token: 'tok-window' });
  const secondId = lastId();
  ok(toStripe(r) && stripeApi.checkouts.length === before + 1 && supporter(W)?.stripe_checkout_session === secondId, `paid for a subscription that has ended: checkout opens again, recorded (got ${r.status} ${supporter(W)?.stripe_checkout_session})`);
  ok(stripeApi.checkouts.at(-1)?.customer === paid.customer, 'and reuses the customer');

  // Left open in another tab: closed before the next one opens.
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-window' });
  const thirdId = lastId();
  ok(toStripe(r) && stripeApi.sessions.get(secondId)?.status === 'expired' && supporter(W)?.stripe_checkout_session === thirdId, `a checkout left open is expired before the next one opens (got ${stripeApi.sessions.get(secondId)?.status})`);

  // Paid in that tab just as the next checkout closes it: found paid, refused.
  const late = subscription({ did: W, price: 'price_yearly' });
  stripeApi.expireFails = (id) => {
    if (id === thirdId && stripeApi.sessions.get(id).status === 'open') pay(id, late);
    return null;
  };
  const count = stripeApi.checkouts.length;
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-window' });
  stripeApi.expireFails = null;
  ok(backInApp(r)?.support === 'already' && stripeApi.checkouts.length === count, `one paid while the next checkout closes it refuses that checkout (got ${r.status} ${r.location})`);

  const O = 'did:plc:benchopentabaaaaaaaaaaaa';
  signIn('tok-open', O);
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-open' });
  const openId = lastId();
  stripeApi.expireFails = () => stripeApiError('An error occurred with our connection to Stripe.', { type: 'StripeConnectionError' });
  const openCount = stripeApi.checkouts.length;
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-open' });
  stripeApi.expireFails = null;
  ok(backInApp(r)?.reason === 'unavailable' && stripeApi.checkouts.length === openCount && stripeApi.sessions.get(openId)?.status === 'open', `an open checkout that can't be closed refuses another (got ${r.status} ${r.location})`);

  stripeApi.sessions.get(openId).status = 'expired';
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-open' });
  ok(toStripe(r) && supporter(O)?.stripe_checkout_session === lastId(), `one that expired on its own is no bar (got ${r.status})`);
  rows('trackerapp_supporters').get(O).stripe_checkout_session = 'cs_test_made_under_test_keys';
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-open' });
  ok(toStripe(r) && supporter(O)?.stripe_checkout_session === lastId(), `nor one Stripe doesn't have (got ${r.status} ${r.location})`);

  // Two at once: only one is recorded, and the other's session is expired, never handed out.
  stripeApi.createFails = () => {
    rows('trackerapp_supporters').get(O).stripe_checkout_session = 'cs_test_the_other_tab';
    return null;
  };
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-open' });
  stripeApi.createFails = null;
  ok(backInApp(r)?.reason === 'unavailable' && stripeApi.sessions.get(lastId())?.status === 'expired' && supporter(O)?.stripe_checkout_session === 'cs_test_the_other_tab', `two checkouts at once: the one not recorded is expired and not handed out (got ${r.status} ${r.location})`);
  const Q = 'did:plc:benchfirsttwiceaaaaaaaaa';
  signIn('tok-first-twice', Q);
  stripeApi.createFails = () => {
    rows('trackerapp_supporters').set(Q, { did: Q, status: 'inactive', source: 'stripe', stripe_checkout_session: 'cs_test_the_other_first' });
    return null;
  };
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-first-twice' });
  stripeApi.createFails = null;
  ok(backInApp(r)?.reason === 'unavailable' && stripeApi.sessions.get(lastId())?.status === 'expired' && supporter(Q)?.stripe_checkout_session === 'cs_test_the_other_first', `... the same for an account's very first two (got ${r.status} ${r.location})`);

  db.fail = (op, name) => name === 'trackerapp_supporters' && op !== 'select';
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-open' });
  db.fail = null;
  ok(backInApp(r)?.reason === 'unavailable' && stripeApi.sessions.get(lastId())?.status === 'expired', `a session that couldn't be recorded is expired, not handed out (got ${r.status} ${r.location})`);

  // An unpaid first subscription still leaves its ids, on the row its checkout made.
  const I = 'did:plc:benchunpaidfirstaaaaaaaa';
  signIn('tok-unpaid', I);
  await form(checkout, { plan: 'monthly', session_token: 'tok-unpaid' });
  const unpaid = subscription({ did: I, status: 'incomplete' });
  await deliver(event('customer.subscription.created', unpaid));
  ok(supporter(I)?.status === 'inactive' && supporter(I)?.stripe_subscription === unpaid.id && supporter(I)?.stripe_customer === unpaid.customer, `an unpaid first subscription's ids land on its checkout's row (got ${supporter(I)?.stripe_subscription})`);
  const K = 'did:plc:benchcompedthreeaaaaaaa';
  rows('trackerapp_supporters').set(K, { did: K, status: 'active', source: 'manual', tier: 'monthly' });
  await deliver(event('customer.subscription.created', subscription({ did: K, status: 'incomplete' })));
  ok(supporter(K)?.status === 'active' && !supporter(K)?.stripe_subscription, 'but never on a comped supporter\'s row');
}

/* ==========================================================================
   11. Stripe calls are bounded, and a form POST is answered in time (B2)
   ========================================================================== */
group('11. a Stripe that stops answering: bounded calls, and the 303 still goes out (B2)');
{
  const stripeLib = handlersStripe;
  const client = stripeLib.getStripe();
  ok(client.getApiField('timeout') === 8_000 && client.getMaxNetworkRetries() === 1, `the Stripe client gives up on a silent request after 8 s and tries it once more, not stripe-node's 80 s and 2 (got ${client.getApiField('timeout')} ms, ${client.getMaxNetworkRetries()})`);
  const answerBy = stripeLib.SUPPORT_ANSWER_BY_MS;
  const vercel = JSON.parse(readFileSync(join(dirname(fileURLToPath(import.meta.url)), '..', 'vercel.json'), 'utf8'));
  const globRe = (g) => new RegExp(`^${g.split('**/').map((part) => part.split('*').map((x) => x.replace(/[.+?^${}()|[\]\\]/g, '\\$&')).join('[^/]*')).join('(?:.*/)?')}$`);
  const maxFor = (f) => (vercel.functions?.[Object.keys(vercel.functions || {}).find((k) => k === f || globRe(k).test(f))]?.maxDuration || 0) * 1000;
  const oneCall = 2 * 8_000 + 1_000; // a try, the wait, one more try
  ok(answerBy >= oneCall && ['api/stripe/create-checkout-session.js', 'api/stripe/create-portal-session.js'].every((f) => answerBy + 3_000 <= maxFor(f)), `the form endpoints answer by ${answerBy} ms: after one whole Stripe call (${oneCall} ms), 3 s or more inside their ${maxFor('api/stripe/create-checkout-session.js')} ms (vercel.json)`);

  // Every answer the handler gives, while its work may still be going on.
  async function answersWithin(handler, req, ms) {
    const answers = [];
    const res = {
      statusCode: 200,
      headers: {},
      setHeader(k, v) {
        this.headers[k] = v;
      },
      status(code) {
        this.statusCode = code;
        return this;
      },
      json(body) {
        answers.push({ status: this.statusCode, body });
      },
      redirect(code, url) {
        answers.push({ status: code, location: url });
      },
      end() {
        answers.push({ status: this.statusCode, body: null });
      },
    };
    const began = Date.now();
    const run = Promise.resolve()
      .then(() => handler(req, res))
      .catch((error) => answers.push({ status: 'threw', error }));
    await Promise.race([run, new Promise((r) => setTimeout(r, ms))]);
    return { answers, run, took: Date.now() - began };
  }
  const hold = (name) => {
    let release;
    held[name] = new Promise((r) => (release = r));
    return () => {
      held[name] = null;
      release();
    };
  };
  const settle = (run) => Promise.race([run, new Promise((r) => setTimeout(r, 2_000))]);
  const H = 'did:plc:benchstripehangsaaaaaaaa';
  rows('trackerapp_frontend_sessions').set('tok-hang', { token: 'tok-hang', user_did: H, expires_at: new Date(Date.now() + 86400e3).toISOString() });
  let r = await form(checkout, { plan: 'monthly', session_token: 'tok-hang' });
  const priorId = `cs_test_${stripeApi.checkouts.length}`;
  ok(r.status === 303 && supporter(H)?.stripe_checkout_session === priorId, 'a first checkout, left open (the next one asks Stripe about it)');
  const keep = stripeLib.supportTiming ? stripeLib.supportTiming.answerByMs : null;
  if (stripeLib.supportTiming) stripeLib.supportTiming.answerByMs = 200;

  quiet();
  try {
    // Stripe stops answering the read of that last checkout.
    let release = hold('sessionRead');
    let count = stripeApi.checkouts.length;
    let got = await answersWithin(checkout, { method: 'POST', headers: {}, body: { plan: 'monthly', session_token: 'tok-hang' } }, 2_000);
    const first = got.answers.map((a) => backInApp(a));
    release();
    await settle(got.run);
    ok(got.answers.length >= 1 && sameJson(first[0], { support: 'error', reason: 'unavailable', from: 'checkout', plan: 'monthly' }) && got.took < 1_500, `Stripe stops answering: the form POST still gets its 303 back to Settings, in time (${got.took} ms, got ${JSON.stringify(got.answers[0] || 'no answer')})`);
    ok(got.answers.length === 1 && stripeApi.checkouts.length === count, `when Stripe answers after all, the late work answers nothing more and opens no checkout (${got.answers.length} answers, ${stripeApi.checkouts.length - count} opened)`);

    // Stripe stops answering the create itself: the session it makes later is closed at once.
    release = hold('create');
    count = stripeApi.checkouts.length;
    got = await answersWithin(checkout, { method: 'POST', headers: {}, body: { plan: 'yearly', session_token: 'tok-hang' } }, 2_000);
    const second = got.answers[0] ? backInApp(got.answers[0]) : null;
    release();
    await settle(got.run);
    const lateId = `cs_test_${stripeApi.checkouts.length}`;
    ok(second?.reason === 'unavailable' && second?.plan === 'yearly', `a create that hangs: 303 unavailable, in time (got ${JSON.stringify(got.answers[0] || 'no answer')})`);
    ok(got.answers.length === 1 && stripeApi.checkouts.length === count + 1 && stripeApi.sessions.get(lateId)?.status === 'expired' && supporter(H)?.stripe_checkout_session === priorId, `the checkout Stripe makes late is expired at once and never handed out or recorded (got ${stripeApi.sessions.get(lateId)?.status}, ${got.answers.length} answers)`);

    // A Bearer caller: the same, as JSON.
    release = hold('sessionRead');
    got = await answersWithin(checkout, { method: 'POST', headers: { authorization: 'Bearer tok-hang' }, body: { plan: 'monthly' } }, 2_000);
    release();
    await settle(got.run);
    ok(got.answers[0]?.status === 503 && got.answers[0]?.body?.code === 'unavailable' && got.answers.length === 1, `... a Bearer caller gets a 503 unavailable (got ${JSON.stringify(got.answers[0] || 'no answer')})`);

    // The billing portal.
    rows('trackerapp_supporters').get(H).stripe_customer = 'cus_hang';
    release = hold('portal');
    got = await answersWithin(portal, { method: 'POST', headers: {}, body: { session_token: 'tok-hang' } }, 2_000);
    const manage = got.answers[0] ? backInApp(got.answers[0]) : null;
    release();
    await settle(got.run);
    ok(sameJson(manage, { support: 'error', reason: 'unavailable', from: 'manage' }) && got.answers.length === 1, `Manage, when the portal call hangs: 303 back to Settings, once (got ${JSON.stringify(got.answers)})`);
  } finally {
    loud();
    if (stripeLib.supportTiming) stripeLib.supportTiming.answerByMs = keep;
    for (const k of Object.keys(held)) held[k] = null;
  }
}

console.log('');
if (failures) {
  console.error(`check-stripe: ${failures} of ${checks} checks failed`);
  process.exit(1);
}
console.log(`check-stripe: ${checks} checks passed`);
