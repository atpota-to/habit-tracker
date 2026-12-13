/**
 * OAuth Client Metadata Endpoint
 * Provides client metadata for OAuth discovery using @atproto/oauth-client-node.
 * Served at /oauth-client-metadata.json (see vercel.json rewrites).
 */

const config = require('../lib/config');
const { registeredNsids } = require('../lib/scope-registry');

module.exports = async (req, res) => {
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    res.status(200).end();
    return;
  }

  try {
    // The declared scope names every outside collection someone has asked to
    // connect (lib/scope-registry.js), so a step-up sign-in may ask for it.
    // The registry fails soft to [] (base + built-in integrations).
    const metadata = config.clientMetadataWith(await registeredNsids());

    res.setHeader('Content-Type', 'application/json');
    // OAuth AS / proxies fetch this URL to validate requested scopes. Avoid stale CDN caches from masking deploys.
    res.setHeader('Cache-Control', 'no-store, no-cache, must-revalidate');
    res.json(metadata);

  } catch (error) {
    console.error('❌ Client metadata error:', error);
    res.status(500).json({
      error: 'server_error',
      error_description: error.message
    });
  }
};
