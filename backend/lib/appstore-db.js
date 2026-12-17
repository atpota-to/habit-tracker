/**
 * The two PRIVATE App Store tables (sql/027_supporters_apple.sql): the app
 * account token issued to each DID, and the log of App Store Server
 * Notifications already handled (idempotency). Service role only: RLS on with
 * no policy, client roles revoked. scripts/check-appstore.mjs swaps in a fake.
 */

const { randomUUID } = require('node:crypto');

const ACCOUNTS_TABLE = 'trackerapp_appstore_accounts';
const NOTIFICATIONS_TABLE = 'trackerapp_appstore_notifications';

function liveAppleDb(getClient = null) {
  const db = () => {
    const get = getClient || require('./supabase').getSupabaseClient;
    const supabase = get();
    if (!supabase) throw new Error('Supabase unavailable');
    return supabase;
  };
  return {
    /** The DID's token, issued once (a random v4 UUID) and the same ever after. */
    async tokenFor(did) {
      const ins = await db().from(ACCOUNTS_TABLE)
        .upsert({ did, app_account_token: randomUUID() }, { onConflict: 'did', ignoreDuplicates: true });
      if (ins.error) throw new Error(ins.error.message);
      const { data, error } = await db().from(ACCOUNTS_TABLE).select('app_account_token').eq('did', did).single();
      if (error) throw new Error(error.message);
      return String(data.app_account_token).toLowerCase();
    },
    async didForToken(token) {
      const { data, error } = await db().from(ACCOUNTS_TABLE).select('did').eq('app_account_token', token).maybeSingle();
      if (error) throw new Error(error.message);
      return data ? data.did : null;
    },
    /** 'new' | 'pending' (seen, not finished: process again) | 'done'. */
    async notificationState(uuid) {
      const { data, error } = await db().from(NOTIFICATIONS_TABLE).select('processed_at').eq('notification_uuid', uuid).maybeSingle();
      if (error) throw new Error(error.message);
      return !data ? 'new' : data.processed_at ? 'done' : 'pending';
    },
    async recordNotification(n, environment) {
      const { error } = await db().from(NOTIFICATIONS_TABLE).upsert({
        notification_uuid: n.notificationUUID,
        notification_type: n.notificationType,
        subtype: n.subtype || null,
        environment,
        signed_at: n.signedDate ? new Date(n.signedDate).toISOString() : null,
      }, { onConflict: 'notification_uuid', ignoreDuplicates: true });
      if (error) throw new Error(error.message);
    },
    async markProcessed(uuid, originalTransactionId) {
      const { error } = await db().from(NOTIFICATIONS_TABLE)
        .update({ processed_at: new Date().toISOString(), original_transaction_id: originalTransactionId || null })
        .eq('notification_uuid', uuid);
      if (error) throw new Error(error.message);
    },
  };
}

module.exports = { ACCOUNTS_TABLE, NOTIFICATIONS_TABLE, liveAppleDb };
