/**
 * The unsubscribe link in every newsletter and email notification
 * (lib/email-send.js#unsubscribeUrl): /email/unsubscribe?did=…&kind=…&token=…
 *
 *   GET   a small page with one button, so a mail scanner that opens links
 *         doesn't unsubscribe anyone by itself
 *   POST  turns that kind off (the page's button, and RFC 8058 one-click
 *         unsubscribe from the mail app, which posts to the same address)
 *
 * The token is an HMAC of the DID and kind with EMAIL_UNSUBSCRIBE_SECRET, so a
 * link only ever turns off its own account's choice. No sign-in needed. The
 * person can turn it back on in Settings.
 */

const { emailConfig, escapeHtml, verifyUnsubscribeToken } = require('../../lib/email-send');
const { setEmailChoices } = require('../../lib/account-email');

const WHAT = { news: 'the newsletter', notifications: 'email notifications' };
const CHOICE = { news: 'news', notifications: 'notifications' };

function page(res, status, title, text, form = '') {
  res.status(status);
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  res.setHeader('Cache-Control', 'no-store');
  res.setHeader('X-Robots-Tag', 'noindex');
  res.end(`<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${escapeHtml(title)}</title>
<style>body{font-family:-apple-system,BlinkMacSystemFont,Segoe UI,Roboto,sans-serif;max-width:28rem;margin:4rem auto;padding:0 1rem;line-height:1.5;color:#222}button{font:inherit;padding:.6rem 1.2rem;border-radius:.5rem;border:1px solid #222;background:#222;color:#fff;cursor:pointer}</style>
</head><body><h1 style="font-size:1.3rem">${escapeHtml(title)}</h1><p>${escapeHtml(text)}</p>${form}</body></html>`);
}

module.exports = async (req, res) => {
  if (req.method !== 'GET' && req.method !== 'POST') {
    res.setHeader('Allow', 'GET, POST');
    return page(res, 405, 'Not allowed', 'Open the link from your email.');
  }
  const config = emailConfig();
  const q = req.query || {};
  const did = typeof q.did === 'string' ? q.did : '';
  const kind = typeof q.kind === 'string' ? q.kind : '';
  const token = typeof q.token === 'string' ? q.token : '';
  if (!WHAT[kind] || !did || !verifyUnsubscribeToken(config.unsubscribeSecret, did, kind, token)) {
    return page(res, 400, 'This link doesn’t work', 'It may be incomplete. You can turn email off in Settings in the app.');
  }

  if (req.method === 'GET') {
    return page(
      res,
      200,
      `Turn off ${WHAT[kind]}?`,
      `You’ll stop getting ${WHAT[kind]} from ${config.appName}. You can turn it back on in Settings at any time.`,
      '<form method="post"><button type="submit">Turn it off</button></form>',
    );
  }

  try {
    await setEmailChoices(did, { [CHOICE[kind]]: false });
    // An account with no kept address has nothing to turn off: the answer is the same.
    return page(res, 200, 'You’re unsubscribed', `You won’t get ${WHAT[kind]} from ${config.appName} any more. You can turn it back on in Settings.`);
  } catch (error) {
    console.error('❌ [Email] unsubscribe failed:', error?.message || error);
    return page(res, 503, 'That didn’t work', 'Please try again in a minute, or turn it off in Settings in the app.');
  }
};
