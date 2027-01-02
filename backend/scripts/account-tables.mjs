/**
 * What a deletion does to every table of the `trackerapp` schema: the list of
 * docs/design/account-deletion.md §3.2, kept as data for the two checks that
 * read it. check-account-delete.mjs fails when sql/ makes a table this list
 * hasn't, or when sql/028 (031, 032, 034, 037, 038, 040, 041 or 042, where it makes a function of
 * 028's again) doesn't name one where the list says it goes;
 * check-account-sql.mjs runs the SQL and compares every row with it.
 *
 * `in` is the function that must name the table, as the last of them makes it. `column` is where
 * the account is. A new table goes here, in §3.2 and in sql/ in one change.
 */
const index = (name) => ({ table: `trackerapp_${name}`, column: 'did', rule: 'delete', in: 'trackerapp_forget_index' });
const signIn = (name, column, rule = 'delete') => ({ table: `trackerapp_${name}`, column, rule, in: 'trackerapp_delete_account' });
const server = (name, column, rule = 'delete') => ({ table: `trackerapp_${name}`, column, rule, in: 'trackerapp_forget_private' });

export const ACCOUNT_TABLES = [
  // The index: the copy of public records.
  index('tracker_records'),
  index('entry_records'),
  index('challenge_records'),
  index('challenge_participant_records'),
  index('folder_records'),
  index('comment_records'),
  index('follow_records'),
  index('like_records'),
  index('block_records'),
  index('progress_records'),
  index('referral_records'),
  index('group_declarations'), // sql/030: when the account is a group
  index('graph_settings'), // sql/032: whether its Bluesky follows and blocks count here
  index('bsky_follow_records'),
  index('bsky_block_records'),
  { table: 'trackerapp_notifications', column: ['recipient_did', 'actor_did'], rule: 'delete', in: 'trackerapp_forget_index' },
  // What only the server holds.
  signIn('oauth_sessions', 'sub', 'session'), // and 'group:<person>::<group>', of either (031)
  signIn('oauth_state', 'state_data', 'value'), // the DID as a value in it, at any depth
  signIn('oauth_locks', 'key', 'ends'), // '@atproto-oauth-client-<did>'
  signIn('frontend_sessions', 'user_did', 'mark'), // the DID out, data_deleted, a year
  server('oauth_wanted', 'did'),
  server('oauth_collections', 'requested_by', 'rename'), // the kind stays, who asked goes
  server('push_schedules', 'did'),
  server('push_subscriptions', 'did'),
  server('space_notify', 'did'), // sql/029
  server('reports', 'reporter_did'),
  server('supporter_entitlements', 'did', 'support'), // Stripe and Apple stay with no account; what was given by hand goes (037's trackerapp_delete_account), and what invites earned (042)
  // sql/042: the friends someone invited who have counted. Theirs as the
  // person who invited: it goes. As the friend: the count stays, with no name.
  { table: 'trackerapp_invited_friends', column: ['referrer_did', 'friend_did'], rule: 'friends', in: 'trackerapp_forget_private' },
  server('appstore_accounts', 'did'),
  server('account_emails', 'did'), // 027_account_email: the account's email address, its two email choices, and 034's withheld mark
  server('supporters_016', 'did'), // what 027 renamed 016's trackerapp_supporters to
  server('terms_acceptances', 'did'), // sql/034: which terms the account accepted
  server('account_seen', 'did'), // sql/040: the first and the last day it opened the app
  // sql/038: what moderators did. About the account: what was undone or
  // dismissed goes; what still stands (a hide, a limit, a stop) is kept as a
  // mark with no note. By the account, as a moderator: it stays with no name.
  { table: 'trackerapp_moderation_actions', column: ['actor_did', 'lifted_by'], rule: 'moderation', in: 'trackerapp_forget_private' },
  server('group_starts', ['did', 'group_did']), // sql/041: which groups the account started on our group host, and who started it when it is one
  signIn('away_accounts', 'did'),
  // sql/040: how many accounts opened the app on a day, in a week, in a month. It names nobody.
  { table: 'trackerapp_usage_opened', column: null, rule: 'keep', in: null },
  // Names a purchase, never an account.
  { table: 'trackerapp_appstore_notifications', column: null, rule: 'keep', in: null },
];

/** 016 makes `trackerapp_supporters`; 027 renames it and puts a view there. */
export const RENAMED = { trackerapp_supporters: 'trackerapp_supporters_016' };
