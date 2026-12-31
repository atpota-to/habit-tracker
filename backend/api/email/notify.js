/**
 * Email notifications: the daily digest (lib/email-runs.js#runDigest).
 *
 * Called once a day by the `crons` entry in vercel.json (Vercel runs crons on
 * production deployments only, and sends CRON_SECRET as the Bearer token by
 * itself), or by any outside scheduler that sends
 *   Authorization: Bearer <CRON_SECRET>
 * Without CRON_SECRET set it refuses, so nobody else can make it run. Without
 * the Resend settings (lib/email-send.js#emailConfig) it sends nothing.
 *
 * Response: { success, configured, accounts, sent, nothing, failed,
 * unfinished }. Counts only: no addresses or DIDs.
 */

const crypto = require('crypto');
const { emailConfig } = require('../../lib/email-send');
const { runDigest } = require('../../lib/email-runs');

function sameSecret(given, expected) {
  const a = Buffer.from(String(given || ''));
  const b = Buffer.from(String(expected || ''));
  return a.length === b.length && a.length > 0 && crypto.timingSafeEqual(a, b);
}

module.exports = async (req, res) => {
  if (req.method !== 'GET' && req.method !== 'POST') {
    return res.status(405).json({ success: false, error: 'Method not allowed' });
  }
  res.setHeader('Cache-Control', 'no-store');

  const cronSecret = String(process.env.CRON_SECRET || '').trim();
  if (!cronSecret) {
    return res.status(503).json({ success: false, configured: false, error: 'CRON_SECRET is not set' });
  }
  const auth = String(req.headers.authorization || '');
  if (!auth.startsWith('Bearer ') || !sameSecret(auth.substring(7), cronSecret)) {
    return res.status(401).json({ success: false, error: 'Unauthorized' });
  }
  const config = emailConfig();
  if (!config.configured) {
    console.warn(`⚠️ [Email] digest skipped, missing: ${config.missing.join(', ')}`);
    return res.status(503).json({ success: false, configured: false, error: 'Email is not set up on this server' });
  }

  try {
    const stats = await runDigest({ now: Date.now(), config });
    if (stats.accounts) console.log(`✉️ [Email] digest: ${stats.accounts} accounts, sent ${stats.sent}, nothing ${stats.nothing}, failed ${stats.failed}, unfinished ${stats.unfinished}`);
    res.json({ success: true, ...stats });
  } catch (error) {
    console.error('❌ [Email] digest run failed:', error?.message || error);
    res.status(error?.status || 500).json({ success: false, error: error?.status === 503 ? error.message : 'Digest run failed' });
  }
};
