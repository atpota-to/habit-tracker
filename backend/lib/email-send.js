/**
 * Sending email through Resend (https://resend.com), the service Dame's PDS
 * already sends with.
 *
 *   emailConfig()              what this deployment has: the Resend key, the
 *                              From address, the unsubscribe secret
 *   sendEmail(config, msg)     one email through Resend's HTTP API
 *   composeEmail(...)          subject, text and HTML for one person, with the
 *                              footer and unsubscribe headers its kind needs
 *   unsubscribeToken/Url, verifyUnsubscribeToken
 *                              the signed link in every newsletter and
 *                              notification email (api/email/unsubscribe.js)
 *   notificationLine(row)      one in-app notification as a line of text
 *
 * Three kinds of email, and who gets each (the privacy policy,
 * src/constants/legal.js, says the same):
 *   - 'news'           the newsletter: only accounts that turned it on in
 *                      Settings, with a confirmed address
 *   - 'notifications'  a digest of in-app notifications: only accounts that
 *                      turned email notifications on, with a confirmed address
 *   - 'account'        a notice about the person's own account; no opt-in
 *                      (never marketing)
 * The first two carry an unsubscribe link, RFC 8058 one-click headers and
 * atpotato's postal address.
 *
 * No package: Resend is one HTTPS POST, made with Node's own fetch. Env-gated:
 * with RESEND_API_KEY, EMAIL_FROM or EMAIL_UNSUBSCRIBE_SECRET missing,
 * `configured` is false and nothing is sent. The address and the email's
 * contents never go in a log line.
 */

const crypto = require('crypto');

const RESEND_URL = 'https://api.resend.com/emails';
const SEND_TIMEOUT_MS = 10 * 1000;

const KINDS = ['news', 'notifications', 'account'];
const OPT_IN_KINDS = ['news', 'notifications'];

// atpotato's published postal address (the privacy policy has the same).
// Every newsletter must carry one (CAN-SPAM); EMAIL_POSTAL_ADDRESS overrides.
const DEFAULT_POSTAL_ADDRESS = 'atpotato, LLC, 8595 Pelham Road, Suite 400 #747, Greenville, SC 29615, USA';

/* ==========================================================================
   Configuration
   ========================================================================== */

function trimmed(name) {
  return String(process.env[name] || '').trim();
}

/**
 * { configured, apiKey, from, replyTo, postalAddress, unsubscribeSecret,
 *   appName, appUrl, backendUrl, missing[] }.
 * `missing` names what to set (never a value).
 */
function emailConfig() {
  const apiKey = trimmed('RESEND_API_KEY');
  const from = trimmed('EMAIL_FROM'); // e.g. "Ethogram <hello@updates.ethogram.app>", on a domain verified in Resend
  const unsubscribeSecret = trimmed('EMAIL_UNSUBSCRIBE_SECRET');
  const missing = [];
  if (!apiKey) missing.push('RESEND_API_KEY');
  if (!from) missing.push('EMAIL_FROM');
  if (!unsubscribeSecret) missing.push('EMAIL_UNSUBSCRIBE_SECRET');
  let backendUrl = '';
  let appUrl = '';
  try {
    // Loaded here, not at the top, so the pure helpers run without the
    // backend's packages (scripts/check-oauth-scopes.mjs).
    const config = require('./config');
    backendUrl = config.baseUrl;
    appUrl = String(config.frontendUrl || '').replace(/\/+$/, '');
  } catch {
    // the checks stub these
  }
  return {
    configured: missing.length === 0,
    apiKey,
    from,
    replyTo: trimmed('EMAIL_REPLY_TO'),
    postalAddress: trimmed('EMAIL_POSTAL_ADDRESS') || DEFAULT_POSTAL_ADDRESS,
    unsubscribeSecret,
    appName: trimmed('APP_NAME') || 'Ethogram',
    appUrl: trimmed('EMAIL_APP_URL') || appUrl,
    backendUrl: trimmed('EMAIL_LINK_BASE_URL') || backendUrl,
    missing,
  };
}

/* ==========================================================================
   Unsubscribe links
   ========================================================================== */

function b64url(buf) {
  return Buffer.from(buf).toString('base64').replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

/** The signature on an unsubscribe link: HMAC-SHA256 over the DID and kind. */
function unsubscribeToken(secret, did, kind) {
  if (!secret || !did || !OPT_IN_KINDS.includes(kind)) return '';
  return b64url(crypto.createHmac('sha256', secret).update(`unsubscribe\n${did}\n${kind}`).digest());
}

function verifyUnsubscribeToken(secret, did, kind, token) {
  const expected = unsubscribeToken(secret, did, kind);
  if (!expected || typeof token !== 'string') return false;
  const a = Buffer.from(expected);
  const b = Buffer.from(token);
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

/** The link in the email's footer and List-Unsubscribe header. */
function unsubscribeUrl(config, did, kind) {
  const token = unsubscribeToken(config.unsubscribeSecret, did, kind);
  if (!token || !config.backendUrl) return '';
  const q = new URLSearchParams({ did, kind, token });
  return `${config.backendUrl}/email/unsubscribe?${q.toString()}`;
}

/* ==========================================================================
   Composing
   ========================================================================== */

function escapeHtml(s) {
  return String(s)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

// Text to HTML: escaped, paragraphs on blank lines, single newlines as <br>.
// Only links to our own app and server (`ownPrefixes`) become clickable, so a
// link someone put in a reply or a challenge name stays plain text.
function textToHtml(text, ownPrefixes = []) {
  const own = ownPrefixes.filter(Boolean).map((p) => escapeHtml(p));
  return String(text || '')
    .split(/\n{2,}/)
    .map((para) => {
      const html = escapeHtml(para)
        .replace(/https:\/\/[^\s<]+/g, (url) => (own.some((p) => url === p || url.startsWith(`${p}/`) || url.startsWith(`${p}?`)) ? `<a href="${url}">${url}</a>` : url))
        .replace(/\n/g, '<br>');
      return `<p style="margin:0 0 16px">${html}</p>`;
    })
    .join('\n');
}

function footerFor(config, kind, link) {
  if (kind === 'news') {
    return [
      `You’re getting this because you turned on the ${config.appName} newsletter in Settings.`,
      link ? `Unsubscribe: ${link}` : 'Turn it off in Settings at any time.',
      config.postalAddress,
    ].join('\n');
  }
  if (kind === 'notifications') {
    return [
      `You’re getting this because you turned on email notifications in ${config.appName} Settings.`,
      link ? `Turn them off: ${link}` : 'Turn them off in Settings at any time.',
      config.postalAddress,
    ].join('\n');
  }
  return `This is a notice about your ${config.appName} account.`;
}

/**
 * One email for one person: { to, subject, text, html, headers }. `kind` is
 * one of KINDS; `body` is plain text (the HTML is made from it). Throws on a
 * kind it doesn't know.
 */
function composeEmail(config, { did, to, kind, subject, body }) {
  if (!KINDS.includes(kind)) throw new Error(`Unknown email kind: ${kind}`);
  const link = OPT_IN_KINDS.includes(kind) ? unsubscribeUrl(config, did, kind) : '';
  const footer = footerFor(config, kind, link);
  const text = `${String(body || '').trim()}\n\n--\n${footer}\n`;
  const html = [
    '<div style="font-family:-apple-system,BlinkMacSystemFont,Segoe UI,Roboto,sans-serif;font-size:15px;line-height:1.5;color:#222;max-width:560px">',
    textToHtml(body, [config.appUrl, config.backendUrl]),
    '<hr style="border:none;border-top:1px solid #ddd;margin:24px 0">',
    `<div style="font-size:12px;color:#666">${textToHtml(footer, [config.backendUrl])}</div>`,
    '</div>',
  ].join('\n');
  const headers = {};
  if (link) {
    headers['List-Unsubscribe'] = `<${link}>`;
    headers['List-Unsubscribe-Post'] = 'List-Unsubscribe=One-Click';
  }
  return { to, subject: String(subject || '').trim(), text, html, headers };
}

/* ==========================================================================
   Notification digest
   ========================================================================== */

/** One in-app notification as a line (the app's src/utils/notifications.js#textFor). */
function notificationLine(n) {
  const who = n?.actor_handle ? `@${n.actor_handle}` : 'Someone';
  const name = typeof n?.record?.name === 'string' ? n.record.name : '';
  const reply = typeof n?.record?.text === 'string' ? n.record.text : '';
  switch (n?.type) {
    case 'challenge_invite':
      return `${who} invited you to “${name || 'a challenge'}”`;
    case 'challenge_join':
      return `${who} joined your challenge`;
    case 'follow':
      return `${who} followed you`;
    case 'like':
      return `${who} liked your entry`;
    case 'comment':
      return reply ? `${who} replied: ${reply.length > 140 ? `${reply.slice(0, 139)}…` : reply}` : `${who} replied`;
    case 'referral':
      return `${who} joined through your invite`;
    default:
      return `${who} sent you a notification`;
  }
}

const DIGEST_MAX_LINES = 10;

/** The digest's subject and body for a list of notification rows (newest first). */
function digestFor(config, rows) {
  const count = rows.length;
  const subject = count === 1 ? `1 new notification in ${config.appName}` : `${count} new notifications in ${config.appName}`;
  const lines = rows.slice(0, DIGEST_MAX_LINES).map((n) => `- ${notificationLine(n)}`);
  if (count > DIGEST_MAX_LINES) lines.push(`- and ${count - DIGEST_MAX_LINES} more`);
  const link = config.appUrl ? `${config.appUrl}/notifications` : '';
  const body = [`Here’s what happened since we last wrote:`, lines.join('\n'), link ? `See them all: ${link}` : '']
    .filter(Boolean)
    .join('\n\n');
  return { subject, body };
}

/* ==========================================================================
   Sending
   ========================================================================== */

/**
 * Send one composed email through Resend. Returns { ok: true, id } or
 * { ok: false, status, error } (error is Resend's message or the network
 * failure, never the address). `idempotencyKey` makes a retried send a no-op
 * on Resend's side for 24 hours.
 */
async function sendEmail(config, message, { idempotencyKey, fetchImpl = globalThis.fetch } = {}) {
  if (!config.configured) return { ok: false, status: 0, error: 'not-configured' };
  const payload = {
    from: config.from,
    to: [message.to],
    subject: message.subject,
    text: message.text,
    html: message.html,
  };
  if (config.replyTo) payload.reply_to = config.replyTo;
  if (message.headers && Object.keys(message.headers).length) payload.headers = message.headers;
  const headers = {
    Authorization: `Bearer ${config.apiKey}`,
    'Content-Type': 'application/json',
  };
  if (idempotencyKey) headers['Idempotency-Key'] = String(idempotencyKey).slice(0, 256);
  try {
    const res = await fetchImpl(RESEND_URL, {
      method: 'POST',
      headers,
      body: JSON.stringify(payload),
      signal: AbortSignal.timeout(SEND_TIMEOUT_MS),
    });
    const body = await res.json().catch(() => ({}));
    if (!res.ok) return { ok: false, status: res.status, error: withoutAddresses(body?.message || body?.name || `HTTP ${res.status}`) };
    return { ok: true, id: body?.id || null };
  } catch (err) {
    return { ok: false, status: 0, error: withoutAddresses(err?.name === 'TimeoutError' ? 'timeout' : err?.message || err) };
  }
}

// A failed send's reason is logged by its caller, and the mail service's words
// may repeat the address it was given: an address is never in a log line.
function withoutAddresses(text) {
  return String(text).replace(/[^\s@<>"'(),;:]+@[^\s@<>"'(),;:]+/g, '[address]');
}

module.exports = {
  KINDS,
  OPT_IN_KINDS,
  DEFAULT_POSTAL_ADDRESS,
  DIGEST_MAX_LINES,
  emailConfig,
  unsubscribeToken,
  verifyUnsubscribeToken,
  unsubscribeUrl,
  escapeHtml,
  textToHtml,
  composeEmail,
  notificationLine,
  digestFor,
  sendEmail,
};
