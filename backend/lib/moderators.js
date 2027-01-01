/**
 * Who may moderate (D-64, docs/MODERATION.md §4): the accounts named in
 * MODERATOR_DIDS, a list of DIDs separated by commas or spaces. Unset, nobody
 * is one and the moderation endpoints answer 403 to everyone.
 *
 * It is a setting, not a table, on purpose: making someone a moderator takes
 * access to the backend's settings, and a Redeploy (docs/SETUP.md §3).
 *
 * The session check tells the app whether to draw the controls
 * (`capabilities.moderator`); every moderation request asks here again, with
 * the DID of its own session, never one from the request.
 */
const DID_RE = /^did:[a-z]+:[a-zA-Z0-9._:%-]+$/;

/** The DIDs in the setting, as a Set. Anything that isn't a DID is left out. */
function moderatorDids(env = process.env) {
  return new Set(
    String((env && env.MODERATOR_DIDS) || '')
      .split(/[\s,]+/)
      .filter((d) => DID_RE.test(d)),
  );
}

function isModerator(did, env = process.env) {
  return typeof did === 'string' && did !== '' && moderatorDids(env).has(did);
}

module.exports = { moderatorDids, isModerator, DID_RE };
