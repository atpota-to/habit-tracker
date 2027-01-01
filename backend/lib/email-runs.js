/**
 * The two kinds of email that go to many accounts at once:
 *
 *   runDigest({ now })     email notifications: one digest per account of the
 *                          in-app notifications it hasn't been emailed yet
 *                          (api/email/notify.js, run daily)
 *   sendNewsletter(...)    the newsletter, to every account that turned it on
 *                          (api/email/newsletter.js, run by hand)
 *
 * Both go only to accounts that chose them in Settings and whose account host
 * says the address is confirmed (lib/account-email.js, sql/027). Both send
 * through lib/email-send.js and fail soft per person: one bad address never
 * stops a run. Answers are counts, never addresses or DIDs.
 *
 * `db`, `config` and `send` are parameters so the checks can run these with
 * stubs (scripts/check-oauth-scopes.mjs).
 */

const { TABLE } = require('./account-email');
const { composeEmail, digestFor, emailConfig, sendEmail } = require('./email-send');

const NOTIFICATIONS = 'trackerapp_notifications';
// Blocks both kinds: this app's, and Bluesky's for accounts that let them
// count here (sql/032, D-36). The table alone where 032 isn't applied.
const BLOCK_EDGES = 'trackerapp_block_edges';
const BLOCKS = 'trackerapp_block_records';
const MODERATED = 'trackerapp_moderated'; // sql/038: is this hidden?

const RUN_BUDGET_MS = 22 * 1000; // inside the function's 30s
const DIGEST_ACCOUNTS = 500; // accounts one digest run takes on
const DIGEST_ROWS = 51; // notifications read per account (one more than shown, for "and N more")
const NEWS_PAGE = 100;
const CONCURRENCY = 4;

function defaultDb() {
  const supabase = require('./supabase').getSupabaseClient();
  if (!supabase) {
    const err = new Error('Supabase is not configured');
    err.status = 503;
    throw err;
  }
  return supabase;
}

async function inBatches(items, size, fn, { started, budgetMs }) {
  let done = 0;
  for (let i = 0; i < items.length; i += size) {
    if (Date.now() - started > budgetMs) break;
    await Promise.all(items.slice(i, i + size).map(fn));
    done = Math.min(items.length, i + size);
  }
  return done;
}

function latest(a, b) {
  const ta = a ? new Date(a).getTime() : NaN;
  const tb = b ? new Date(b).getTime() : NaN;
  if (Number.isNaN(ta)) return Number.isNaN(tb) ? null : b;
  if (Number.isNaN(tb)) return a;
  return ta >= tb ? a : b;
}

function missingColumn(error) {
  return error && (error.code === '42703' || /notify_sent_until/.test(String(error.message || '')));
}

function isMissingRelation(error) {
  return error && (error.code === '42P01' || error.code === 'PGRST205' || /does not exist|Could not find the table/.test(String(error.message || '')));
}

/* ==========================================================================
   Email notifications (daily digest)
   ========================================================================== */

/** Who blocked whom, both ways, for one account: a Set of DIDs to leave out. */
async function blockedFor(db, did) {
  const read = (table) => db.from(table).select('did,subject_did').or(`did.eq.${did},subject_did.eq.${did}`);
  let { data, error } = await read(BLOCK_EDGES);
  if (error && isMissingRelation(error)) ({ data, error } = await read(BLOCKS));
  if (error) throw error;
  const out = new Set();
  for (const r of data || []) {
    if (r.did === did && r.subject_did) out.add(r.subject_did);
    else if (r.subject_did === did && r.did) out.add(r.did);
  }
  return out;
}

/**
 * What a moderator took down (sql/038, D-61), asked for these notifications.
 * The index's own read rules keep such a row from the app; this reads with
 * the server's key, which passes them, so it asks the same question itself:
 * is the one who did it stopped, is what it is about or what it says hidden,
 * or a record of a stopped account. → a test for one row.
 *
 * Where sql/038 isn't applied (no such function) nothing is hidden. Any other
 * failure throws, so that account's digest is tried again at the next run
 * and never sent unfiltered.
 */
async function moderatedFor(db, rows) {
  const ownerOf = (uri) => (typeof uri === 'string' && uri.startsWith('at://') ? uri.slice('at://'.length).split('/')[0] : null);
  const about = (n) => [n.subject_uri, n.reason_uri].filter((u) => typeof u === 'string' && u);
  const uris = [...new Set(rows.flatMap(about))];
  const dids = [...new Set(rows.flatMap((n) => [n.actor_did, ...about(n).map(ownerOf)]).filter(Boolean))];
  if (!uris.length && !dids.length) return () => false;
  const { data, error } = await db.rpc(MODERATED, { p_dids: dids.slice(0, 200), p_uris: uris.slice(0, 200) });
  if (error) {
    if (error.code === 'PGRST202' || error.code === '42883') return () => false;
    throw error;
  }
  const stopped = new Set((data && data.dids) || []);
  const hidden = new Set((data && data.uris) || []);
  return (n) => stopped.has(n.actor_did) || about(n).some((u) => hidden.has(u) || stopped.has(ownerOf(u)));
}

/**
 * Send each opted-in account one email listing its in-app notifications
 * indexed after its mark (the later of notify_sent_until and when it last
 * turned email notifications on) and up to `now`, then move the mark to `now`. Notifications
 * from someone either side blocked are left out, as in the app, and so is
 * anything a moderator took down. A failed send
 * leaves the mark where it was, so the next run tries again.
 *
 * Whoever has waited longest goes first (the oldest mark, then none at all
 * before any): what one run has no time for, or no room, the next begins with.
 *
 * Returns { configured, accounts, sent, nothing, failed, unfinished }.
 */
async function runDigest({ now = Date.now(), db = defaultDb(), config = emailConfig(), send = sendEmail } = {}) {
  const stats = { configured: config.configured, accounts: 0, sent: 0, nothing: 0, failed: 0, unfinished: 0 };
  if (!config.configured) return stats;
  const started = Date.now();
  const until = new Date(now).toISOString();

  const { data: accounts, error } = await db
    .from(TABLE)
    .select('did, email, notify_opt_in_at, notify_sent_until')
    .eq('notify_opt_in', true)
    .eq('email_confirmed', true)
    .order('notify_sent_until', { ascending: true, nullsFirst: true })
    .order('did')
    .limit(DIGEST_ACCOUNTS);
  if (error) {
    if (missingColumn(error)) {
      const err = new Error('Email notifications need sql/028_email_sending.sql applied');
      err.status = 503;
      throw err;
    }
    throw error;
  }
  stats.accounts = (accounts || []).length;

  const markUntil = async (did) => {
    const { error: e } = await db.from(TABLE).update({ notify_sent_until: until }).eq('did', did);
    if (e) throw e;
  };

  const one = async (acct) => {
    try {
      // The later of the mark and when email notifications were last turned
      // on: nothing from a time they were off is ever emailed.
      const since = latest(acct.notify_sent_until, acct.notify_opt_in_at);
      if (!since) {
        await markUntil(acct.did);
        stats.nothing += 1;
        return;
      }
      const { data: rows, error: readError } = await db
        .from(NOTIFICATIONS)
        .select('type, actor_did, actor_handle, subject_uri, reason_uri, record, indexed_at')
        .eq('recipient_did', acct.did)
        .gt('indexed_at', since)
        .lte('indexed_at', until)
        .order('indexed_at', { ascending: false })
        .limit(DIGEST_ROWS);
      if (readError) throw readError;
      const blocked = rows?.length ? await blockedFor(db, acct.did) : new Set();
      const takenDown = rows?.length ? await moderatedFor(db, rows) : () => false;
      const shown = (rows || []).filter((n) => n.actor_did !== acct.did && !blocked.has(n.actor_did) && !takenDown(n));
      if (!shown.length) {
        await markUntil(acct.did);
        stats.nothing += 1;
        return;
      }
      const { subject, body } = digestFor(config, shown);
      const message = composeEmail(config, { did: acct.did, to: acct.email, kind: 'notifications', subject, body });
      const result = await send(config, message, { idempotencyKey: `digest:${acct.did}:${until}` });
      if (!result.ok) {
        stats.failed += 1;
        console.warn(`⚠️ [Email] digest send failed (HTTP ${result.status}): ${result.error}`);
        return;
      }
      await markUntil(acct.did);
      stats.sent += 1;
    } catch (err) {
      stats.failed += 1;
      console.warn('⚠️ [Email] digest failed for one account:', err?.message || err);
    }
  };

  const done = await inBatches(accounts || [], CONCURRENCY, one, { started, budgetMs: RUN_BUDGET_MS });
  stats.unfinished = stats.accounts - done;
  return stats;
}

/* ==========================================================================
   Newsletter
   ========================================================================== */

const ISSUE_SHAPE = /^[a-z0-9][a-z0-9-]{0,63}$/;

/** The newsletter's input, checked: { issue, subject, body, dryRun, after } or { error }. */
function readNewsletterInput(input) {
  const issue = String(input?.issue || '').trim();
  const subject = String(input?.subject || '').trim();
  const body = String(input?.body || '').trim();
  if (!ISSUE_SHAPE.test(issue)) return { error: 'issue must be a short slug, like 2027-01' };
  if (!subject || subject.length > 200) return { error: 'subject is required (200 characters at most)' };
  if (!body || body.length > 20000) return { error: 'body is required (20,000 characters at most)' };
  const after = typeof input?.after === 'string' ? input.after : '';
  // Only an explicit false sends: anything else is a dry run.
  return { issue, subject, body, after, dryRun: input?.dryRun !== false };
}

/**
 * Send one newsletter issue to every opted-in account with a confirmed
 * address, in DID order from after `after`. A dry run sends nothing and
 * counts who would get it. `issue` keys each send (Resend's idempotency
 * key), so running the same issue again within a day doesn't send twice.
 *
 * Returns { configured, dryRun, recipients, sent, failed, next } where `next`
 * is the DID to pass as `after` when the run stopped at its time budget (null
 * when it finished).
 */
async function sendNewsletter(
  { issue, subject, body, dryRun = true, after = '' },
  { db = defaultDb(), config = emailConfig(), send = sendEmail } = {},
) {
  const stats = { configured: config.configured, dryRun, recipients: 0, sent: 0, failed: 0, next: null };
  if (!config.configured && !dryRun) return stats;
  const started = Date.now();
  let cursor = after || '';
  for (;;) {
    if (Date.now() - started > RUN_BUDGET_MS) {
      stats.next = cursor || null;
      break;
    }
    let q = db.from(TABLE).select('did, email').eq('news_opt_in', true).eq('email_confirmed', true).order('did').limit(NEWS_PAGE);
    if (cursor) q = q.gt('did', cursor);
    const { data, error } = await q;
    if (error) throw error;
    const page = data || [];
    if (!page.length) break;
    stats.recipients += page.length;
    if (!dryRun) {
      const done = await inBatches(
        page,
        CONCURRENCY,
        async (acct) => {
          const message = composeEmail(config, { did: acct.did, to: acct.email, kind: 'news', subject, body });
          const result = await send(config, message, { idempotencyKey: `news:${issue}:${acct.did}` });
          if (result.ok) stats.sent += 1;
          else {
            stats.failed += 1;
            console.warn(`⚠️ [Email] newsletter send failed (HTTP ${result.status}): ${result.error}`);
          }
        },
        { started, budgetMs: RUN_BUDGET_MS },
      );
      if (done < page.length) {
        stats.recipients -= page.length - done;
        stats.next = page[done - 1]?.did || cursor || null;
        break;
      }
    }
    cursor = page[page.length - 1].did;
    if (page.length < NEWS_PAGE) break;
  }
  return stats;
}

module.exports = {
  runDigest,
  sendNewsletter,
  readNewsletterInput,
  blockedFor,
  moderatedFor,
  latest,
};
