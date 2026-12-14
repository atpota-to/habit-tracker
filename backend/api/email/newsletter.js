/**
 * Send a newsletter issue (lib/email-runs.js#sendNewsletter), by hand.
 *
 *   POST /email/newsletter
 *   Authorization: Bearer <EMAIL_ADMIN_SECRET>
 *   { issue: "2027-01", subject, body, dryRun?: boolean, after?: string }
 *
 * `body` is plain text; blank lines make paragraphs. Every email adds the
 * footer, the unsubscribe link and atpotato's postal address itself.
 *
 * A DRY RUN unless `dryRun` is exactly false: it sends nothing and answers how
 * many accounts would get it. `issue` keys each send, so repeating the same
 * issue within a day doesn't send twice. When the run stops at its time
 * budget, `next` is set: send the same request again with `after: next`.
 *
 * Only accounts that turned the newsletter on in Settings, with a confirmed
 * address, get it. Without EMAIL_ADMIN_SECRET set this refuses.
 *
 * Response: { success, configured, dryRun, recipients, sent, failed, next }.
 */

const crypto = require('crypto');
const { emailConfig } = require('../../lib/email-send');
const { readNewsletterInput, sendNewsletter } = require('../../lib/email-runs');

function sameSecret(given, expected) {
  const a = Buffer.from(String(given || ''));
  const b = Buffer.from(String(expected || ''));
  return a.length === b.length && a.length > 0 && crypto.timingSafeEqual(a, b);
}

module.exports = async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  if (req.method !== 'POST') {
    return res.status(405).json({ success: false, error: 'Method not allowed' });
  }
  const adminSecret = String(process.env.EMAIL_ADMIN_SECRET || '').trim();
  if (!adminSecret) {
    return res.status(503).json({ success: false, configured: false, error: 'EMAIL_ADMIN_SECRET is not set' });
  }
  const auth = String(req.headers.authorization || '');
  if (!auth.startsWith('Bearer ') || !sameSecret(auth.substring(7), adminSecret)) {
    return res.status(401).json({ success: false, error: 'Unauthorized' });
  }

  const input = readNewsletterInput(req.body || {});
  if (input.error) return res.status(400).json({ success: false, error: input.error });

  const config = emailConfig();
  if (!config.configured && !input.dryRun) {
    return res.status(503).json({ success: false, configured: false, error: `Email is not set up on this server (missing: ${config.missing.join(', ')})` });
  }

  try {
    const stats = await sendNewsletter(input, { config });
    console.log(`✉️ [Email] newsletter ${input.issue}${stats.dryRun ? ' (dry run)' : ''}: ${stats.recipients} recipients, sent ${stats.sent}, failed ${stats.failed}${stats.next ? ', more to send' : ''}`);
    res.json({ success: true, ...stats });
  } catch (error) {
    console.error('❌ [Email] newsletter run failed:', error?.message || error);
    res.status(error?.status || 500).json({ success: false, error: 'Newsletter run failed' });
  }
};
