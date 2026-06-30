/**
 * JWKS Endpoint
 * Provides the JSON Web Key Set (public keys) for OAuth JWT verification.
 * Served at /jwks.json (see vercel.json rewrites).
 */

const oauthClient = require('../lib/oauth-client');

module.exports = async (req, res) => {
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    res.status(200).end();
    return;
  }

  try {
    const jwks = await oauthClient.getJWKS();

    res.setHeader('Content-Type', 'application/json');
    res.setHeader('Cache-Control', 'public, max-age=3600'); // Cache for 1 hour
    res.json(jwks);

  } catch (error) {
    console.error('❌ JWKS error:', error);
    res.status(500).json({
      error: 'server_error',
      error_description: error.message
    });
  }
};
