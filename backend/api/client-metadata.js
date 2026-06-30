/**
 * OAuth Client Metadata Endpoint
 * Provides client metadata for OAuth discovery using @atproto/oauth-client-node.
 * Served at /oauth-client-metadata.json (see vercel.json rewrites).
 */

const oauthClient = require('../lib/oauth-client');

module.exports = async (req, res) => {
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    res.status(200).end();
    return;
  }

  try {
    const metadata = oauthClient.getClientMetadata();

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
