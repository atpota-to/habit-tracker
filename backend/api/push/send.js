/**
 * Send the check-in reminders that are due (plan P6.3, docs/design/reminders.md).
 *
 * Called every 5 minutes by a scheduler you point at it (GET or POST): any
 * outside one (a GitHub Actions schedule, cron-job.org), or, on a Vercel plan
 * that allows a cron more often than daily, a `crons` entry you add to
 * vercel.json (docs/SETUP.md §8; it isn't there by default, because on Hobby a
 * frequent cron fails every deploy of this backend). It needs
 *   Authorization: Bearer <CRON_SECRET>
 * which a Vercel cron sends by itself once CRON_SECRET is set on the project.
 * Without the secret configured it refuses, so nobody else can make it run.
 *
 * Response: { success, due, sent, gone, failed, skipped: { reason: n } }
 * (lib/push.js#runDue). Counts only: no DIDs, endpoints or times.
 */

const crypto = require('crypto');
const { pushConfig, runDue } = require('../../lib/push');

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

  const config = pushConfig();
  if (!config.cronSecret) {
    return res.status(503).json({ success: false, configured: false, error: 'CRON_SECRET is not set' });
  }
  const auth = String(req.headers.authorization || '');
  if (!auth.startsWith('Bearer ') || !sameSecret(auth.substring(7), config.cronSecret)) {
    return res.status(401).json({ success: false, error: 'Unauthorized' });
  }
  if (!config.configured) {
    console.warn(`⚠️ [Push] send skipped, missing: ${config.missing.join(', ')}`);
    return res.status(503).json({ success: false, configured: false, error: 'Reminders are not set up on this server' });
  }

  try {
    const stats = await runDue({ now: Date.now() });
    if (stats.due) console.log(`🔔 [Push] due ${stats.due}, sent ${stats.sent}, gone ${stats.gone}, failed ${stats.failed}`, stats.skipped);
    res.json({ success: true, ...stats });
  } catch (error) {
    console.error('❌ [Push] send run failed:', error?.message || error);
    res.status(500).json({ success: false, error: 'Send run failed' });
  }
};
