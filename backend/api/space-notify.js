/**
 * /xrpc/com.atproto.space.<method> (vercel.json rewrites it here with the
 * method in `?method=`): what a person's PDS calls on this
 * deployment once it is registered for their inbox (lib/space-notify.js,
 * docs/GROUPS.md "Notifications"). Two methods, both POST:
 *
 *   com.atproto.space.confirmRegistration   echo the challenge for a token we issued
 *   com.atproto.space.notifySpaceUpdate     a write to the inbox: push to their browsers
 *
 * No session here: the PDS proves itself with the registration's token, which
 * only it and the backend hold. Every other method is MethodNotImplemented.
 */

const { handleXrpc, notifyConfig } = require('../lib/space-notify');

const METHODS = new Set(['com.atproto.space.confirmRegistration', 'com.atproto.space.notifySpaceUpdate']);

module.exports = async function handler(req, res) {
  const method = String(req.query?.method || '');
  if (!METHODS.has(method)) {
    return res.status(404).json({ error: 'MethodNotImplemented', message: `Method not implemented: ${method}` });
  }
  if (req.method !== 'POST') {
    return res.status(405).json({ error: 'InvalidRequest', message: 'POST only' });
  }
  if (!notifyConfig().enabled) {
    return res.status(503).json({ error: 'NotConfigured', message: 'This app has no space notifications' });
  }
  try {
    const out = await handleXrpc(method, req.body || {});
    return res.json(out);
  } catch (error) {
    const status = error.status || 500;
    if (status >= 500) console.error(`❌ [Notify] ${method} failed:`, error.message);
    return res.status(status).json({ error: error.error || 'InternalServerError', message: error.message });
  }
};
