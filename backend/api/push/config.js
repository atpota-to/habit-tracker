/**
 * Reminder configuration for the app (plan P6.3, docs/design/reminders.md).
 *
 * GET, no session needed. Response:
 *   { success, configured, publicKey }
 * `publicKey` is the VAPID application server key a browser subscribes with
 * (public by design); it is null and `configured` false until the deployment
 * has VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY, VAPID_SUBJECT, CRON_SECRET,
 * Supabase and the web-push package, so the app can say "Reminders aren't set
 * up on this app's server yet" instead of offering a switch that can't work.
 * What is missing is logged here, never sent.
 */

const { pushConfig } = require('../../lib/push');

let warned = false;

module.exports = async (req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Methods', 'GET, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.status(200).end();
    return;
  }
  if (req.method !== 'GET') {
    return res.status(405).json({ success: false, error: 'Method not allowed' });
  }

  const config = pushConfig();
  if (!config.configured && !warned) {
    warned = true;
    console.warn(`⚠️ [Push] Reminders are off on this deployment. Missing: ${config.missing.join(', ')}`);
  }
  res.setHeader('Cache-Control', 'no-store');
  res.json({ success: true, configured: config.configured, publicKey: config.configured ? config.publicKey : null });
};
