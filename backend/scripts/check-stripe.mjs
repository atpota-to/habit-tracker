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
 *   - the webhook refuses everything while its signing secret is unset, and
 *     an unsigned or badly signed body is never read as an event;
 *   - the row follows Stripe's current view of the subscription it tracks: an
 *     older subscription's end, a retried or stale event, or a price that is
 *     not ours never turns the badge on or off wrongly;
 *   - a write that fails answers 500, so Stripe retries the event.
 * No network, no Supabase, no Stripe account.
 *
 *   node scripts/check-stripe.mjs     (or: npm run check)  → exits 0 when all pass
 */

import { createRequire, Module } from 'node:module';
import { readFileSync } from 'node:fs';
import { dirname } from 'node:path';
import { Readable } from 'node:stream';

const require = createRequire(import.meta.url);

let failures = 0;
let checks = 0;
function ok(cond, what) {
  checks++;
  if (!cond) {
    failures++;
    console.error(`  ✗ ${what}`);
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
    const match = (row) => filters.every(([c, v]) => row[c] === v);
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
const stripeApi = { subs: new Map(), checkouts: [], portals: [], retrieveFails: false };
const stripeApiError = (message, extra) => Object.assign(new Error(message), extra);
function FakeStripe(key) {
  const s = RealStripe(key);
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
        stripeApi.checkouts.push(clone(params));
        return { id: `cs_test_${stripeApi.checkouts.length}`, url: `https://checkout.stripe.test/c/pay/${stripeApi.checkouts.length}` };
      },
      async list() {
        return { data: [] };
      },
    },
  };
  s.billingPortal = {
    sessions: {
      async create(params) {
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
  ok(r.status === 401, `a checkout with no session is refused (got ${r.status})`);
  ok(stripeApi.checkouts.length === 0, 'no Stripe session was made for it');

  r = await form(checkout, { plan: 'monthly', session_token: 'tok-unknown' });
  ok(r.status === 401, `an unknown session token is refused (got ${r.status})`);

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
  ok(r.status === 400, `a bare price_id is not a plan (got ${r.status})`);
  r = await form(checkout, { plan: 'constructor', session_token: 'tok-me' });
  ok(r.status === 400, `a plan name that is not ours is refused (got ${r.status})`);
  ok(stripeApi.checkouts.length === before, 'neither made a Stripe session');

  db.fail = (op, name) => name === 'trackerapp_frontend_sessions';
  r = await form(checkout, { plan: 'monthly', session_token: 'tok-blip' });
  db.fail = null;
  ok(r.status === 503, `a session store blip is a 503, not a dead session (got ${r.status})`);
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
  ok(r.status === 401, `no session is refused (got ${r.status})`);
  db.fail = (op, name) => name === 'trackerapp_frontend_sessions';
  r = await form(portal, { session_token: 'tok-blip-portal' });
  db.fail = null;
  ok(r.status === 503, `a session store blip is a 503, not a dead session (got ${r.status})`);
  r = await form(portal, { session_token: 'tok-me' });
  ok(r.status === 303 && stripeApi.portals.at(-1)?.customer === supporter(ME).stripe_customer, `the portal opens the session account's own customer (got ${r.status})`);
}

console.log('');
if (failures) {
  console.error(`check-stripe: ${failures} of ${checks} checks failed`);
  process.exit(1);
}
console.log(`check-stripe: ${checks} checks passed`);
