#!/usr/bin/env node
/**
 * Generate an OAuth signing key for the BFF confidential client.
 *
 * The backend authenticates to the PDS/authorization-server with
 * `private_key_jwt` (see lib/config.js). That requires an ES256 (P-256) keypair:
 * the PRIVATE JWK lives in the backend env, the PUBLIC half is published at
 * /jwks.json so the AS can verify the client-assertion JWTs we sign.
 *
 * This prints a single line you can paste straight into your env / Vercel:
 *
 *     OAUTH_PRIVATE_KEY_1=<jwk json>
 *
 * The JWK is a full private key (it contains the `d` parameter) and also carries
 * the public components, so `JoseKey.fromImportable` can derive the public JWKS
 * from it — you only need to store this one value. Generate up to three
 * (OAUTH_PRIVATE_KEY_1..3) if you want to rotate keys.
 *
 * Usage:
 *     npm run keys
 *     # or: node scripts/generate-oauth-keys.js
 */

const { generateKeyPair, exportJWK } = require('jose');
const { randomUUID } = require('crypto');

async function main() {
  // ES256 == ECDSA on the P-256 curve, required by @atproto/oauth-client-node v0.3+.
  // `extractable: true` so we can export the private JWK.
  const { privateKey } = await generateKeyPair('ES256', { extractable: true });

  const jwk = await exportJWK(privateKey);
  jwk.kid = randomUUID();
  jwk.alg = 'ES256';
  jwk.use = 'sig';

  const line = `OAUTH_PRIVATE_KEY_1=${JSON.stringify(jwk)}`;

  console.log('\n# Generated ES256 OAuth signing key (private JWK).');
  console.log('# Paste this into your backend env (e.g. Vercel project env vars).');
  console.log('# Keep it SECRET — it is the private key. The public half is served at /jwks.json.\n');
  console.log(line);
  console.log('');
}

main().catch((err) => {
  console.error('Failed to generate OAuth key:', err);
  process.exit(1);
});
