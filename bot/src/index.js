// index.js
// The notification bot: an always-on worker that delivers tracker notifications
// (the same trackerapp_notifications rows the header bell reads) to opted-in
// users' OWN Bluesky identities, via a private DM and/or a public @-mention.
//
// Each poll:
//   1. Read everyone who opted in (trackerapp_notify_prefs, enabled = true).
//   2. Read their recent notifications (within the lookback window).
//   3. For each notification × enabled-channel not already in the delivery
//      ledger, and newer than that user's opt-in floor, send it and record the
//      attempt (exactly-once via trackerapp_notification_deliveries).
//
// Safe by construction: the per-user opt-in floor stops backlog dumps, the ledger
// stops double-sends across restarts, and DM permission failures are recorded
// (not retried) so a chat-settings wall can't become an API-spam loop.

import { config, assertConfig } from './config.js';
import { logger } from './logger.js';
import { BotAgent } from './agent.js';
import { loadOptedIn, loadRecentNotifications, loadDeliveries, recordDelivery } from './db.js';
import { notificationBody } from './format.js';

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Which channels a notification should go out on, given the user's prefs and the
// fleet-wide kill switches.
function channelsFor(pref) {
  const out = [];
  if (pref.dm && config.channels.dm) out.push('dm');
  if (pref.mention && config.channels.mention) out.push('mention');
  return out;
}

// One poll cycle. Returns the number of successful sends (for logging).
async function tick(bot) {
  const optedIn = await loadOptedIn();
  if (optedIn.size === 0) {
    logger.debug('No opted-in users.');
    return 0;
  }

  const floorIso = new Date(Date.now() - config.lookbackMs).toISOString();
  const dids = [...optedIn.keys()];
  const notifications = await loadRecentNotifications(dids, floorIso, config.maxSendsPerPoll * 4);
  if (notifications.length === 0) {
    logger.debug(`${optedIn.size} opted-in, no recent notifications.`);
    return 0;
  }

  // Only rows newer than each user's own opt-in floor (so toggling on doesn't
  // back-deliver), and never a notification the bot itself would receive.
  const botDid = bot.did;
  const relevant = notifications.filter((n) => {
    const pref = optedIn.get(n.recipient_did);
    if (!pref) return false;
    if (n.recipient_did === botDid) return false;
    if (channelsFor(pref).length === 0) return false;
    if (pref.since && new Date(n.indexed_at) < new Date(pref.since)) return false;
    return true;
  });
  if (relevant.length === 0) return 0;

  const done = await loadDeliveries(relevant.map((n) => n.key));

  let sent = 0;
  for (const n of relevant) {
    const pref = optedIn.get(n.recipient_did);
    const body = notificationBody(n);
    for (const channel of channelsFor(pref)) {
      if (sent >= config.maxSendsPerPoll) {
        logger.info(`Hit per-poll cap (${config.maxSendsPerPoll}); remaining deliver next poll.`);
        return sent;
      }
      if (done.has(`${n.key}::${channel}`)) continue;

      try {
        if (channel === 'dm') {
          await bot.sendDM(n.recipient_did, body);
        } else {
          await bot.sendMention(n.recipient_did, pref.handle, body);
        }
        await recordDelivery({ key: n.key, channel, recipientDid: n.recipient_did, status: 'sent' });
        sent++;
        logger.debug(`Delivered ${n.type} to ${n.recipient_did} via ${channel}`);
      } catch (e) {
        // Record the failure so we don't hammer a permanent wall (e.g. the
        // recipient's chat settings block a bot-initiated DM).
        await recordDelivery({ key: n.key, channel, recipientDid: n.recipient_did, status: 'failed', error: e.message });
        logger.warn(`Failed ${n.type} to ${n.recipient_did} via ${channel}: ${e.message}`);
      }
      if (config.sendDelayMs) await sleep(config.sendDelayMs);
    }
  }
  if (sent) logger.info(`Delivered ${sent} notification(s) this cycle.`);
  return sent;
}

async function main() {
  assertConfig();
  logger.info(`tracker-notify-bot starting (dryRun=${config.dryRun}, channels: dm=${config.channels.dm} mention=${config.channels.mention})`);

  // In dry-run without creds we still want to preview formatting; only log in when
  // we have credentials.
  let bot;
  if (config.bot.identifier && config.bot.appPassword) {
    bot = await BotAgent.login();
  } else if (config.dryRun) {
    logger.warn('Dry-run without bot credentials — sends are simulated with no DID.');
    bot = new BotAgent({ session: {}, withProxy: () => ({}), getProfile: async () => ({ data: {} }) });
  } else {
    throw new Error('Missing bot credentials');
  }

  let stopping = false;
  const shutdown = (sig) => {
    if (stopping) return;
    stopping = true;
    logger.info(`Received ${sig}, shutting down.`);
    process.exit(0);
  };
  process.on('SIGINT', () => shutdown('SIGINT'));
  process.on('SIGTERM', () => shutdown('SIGTERM'));

  const runCycle = async () => {
    try {
      await tick(bot);
    } catch (e) {
      logger.error('Poll cycle error:', e.message);
    }
  };

  if (config.runOnce) {
    await runCycle();
    logger.info('RUN_ONCE set — exiting after one cycle.');
    return;
  }

  // Long-running loop. A fixed delay BETWEEN cycles (not a fixed interval) so a
  // slow cycle can't stack up overlapping polls.
  // eslint-disable-next-line no-unmodified-loop-condition
  while (!stopping) {
    await runCycle();
    await sleep(config.pollIntervalMs);
  }
}

main().catch((e) => {
  logger.error('Fatal:', e.message);
  process.exit(1);
});
