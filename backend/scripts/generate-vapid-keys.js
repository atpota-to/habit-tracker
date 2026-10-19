#!/usr/bin/env node
/**
 * Generate the VAPID key pair for check-in reminders (plan P6.3, lib/push.js).
 *
 * Web Push identifies the sender with a P-256 key pair: browsers subscribe with
 * the PUBLIC key (served at /push/config) and every push is signed with the
 * PRIVATE one. Same format as `npx web-push generate-vapid-keys`: the public key
 * is the uncompressed point, the private key the 32-byte scalar, both base64url.
 * Uses only Node's crypto, so it runs before `npm install`.
 *
 * Prints three lines for the backend env (Vercel project env vars), plus a
 * fresh CRON_SECRET for the send cron:
 *
 *     VAPID_PUBLIC_KEY=...
 *     VAPID_PRIVATE_KEY=...
 *     VAPID_SUBJECT=mailto:you@example.com   (edit: a contact for push services)
 *     CRON_SECRET=...
 *
 * Keep the private key and the cron secret secret. Changing the key pair later
 * strands every subscription made with the old public key: browsers re-subscribe
 * the next time someone opens a check-in's setup.
 *
 * Usage:
 *     npm run vapid
 *     # or: node scripts/generate-vapid-keys.js
 */

const { createECDH, randomBytes } = require('crypto');

const b64url = (buf) => Buffer.from(buf).toString('base64').replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');

const ecdh = createECDH('prime256v1');
ecdh.generateKeys();
const publicKey = b64url(ecdh.getPublicKey(null, 'uncompressed'));
const raw = ecdh.getPrivateKey();
// A scalar with leading zero bytes comes back short: push libraries want all 32.
const privateKey = b64url(Buffer.concat([Buffer.alloc(Math.max(0, 32 - raw.length)), raw]));
const cronSecret = b64url(randomBytes(32));

console.log('\n# Check-in reminders (web push). Paste into the backend env.');
console.log('# VAPID_SUBJECT is a contact the push services can reach: edit it.\n');
console.log(`VAPID_PUBLIC_KEY=${publicKey}`);
console.log(`VAPID_PRIVATE_KEY=${privateKey}`);
console.log('VAPID_SUBJECT=mailto:you@example.com');
console.log(`CRON_SECRET=${cronSecret}`);
console.log('');
