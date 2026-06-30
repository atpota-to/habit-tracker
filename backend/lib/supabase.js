/**
 * Supabase Client for the tracker BFF backend.
 * Provides a service-role Supabase client used by the OAuth session stores
 * and the cross-instance lock.
 */

const { createClient } = require('@supabase/supabase-js');
const config = require('./config');

let supabaseClient = null;

/**
 * Get or create the Supabase client singleton.
 * @returns {Object|null} Supabase client instance or null if not configured
 */
function getSupabaseClient() {
  // Return existing client if available
  if (supabaseClient) {
    return supabaseClient;
  }

  // Check if Supabase is configured
  if (!config.supabaseUrl || !config.supabaseServiceKey) {
    console.warn('⚠️ Supabase not configured. Client initialization skipped.');
    return null;
  }

  try {
    // Create Supabase client with service key (admin access)
    supabaseClient = createClient(
      config.supabaseUrl,
      config.supabaseServiceKey,
      {
        auth: {
          autoRefreshToken: false,
          persistSession: false
        },
        db: {
          schema: 'public'
        }
      }
    );

    console.log('✅ Supabase client initialized');
    return supabaseClient;
  } catch (error) {
    console.error('❌ Failed to initialize Supabase client:', error);
    return null;
  }
}

/**
 * Check if Supabase is available
 * @returns {boolean} True if Supabase is configured and available
 */
function isSupabaseAvailable() {
  return !!config.supabaseUrl && !!config.supabaseServiceKey;
}

module.exports = {
  getSupabaseClient,
  isSupabaseAvailable
};
