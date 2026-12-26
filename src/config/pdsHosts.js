/**
 * PDS hosts offered on the "create account" flow (adapted from anisota).
 *
 * Every entry's `host` is a PDS / entryway base URL. The frontend passes it to
 * the OAuth client's signIn() — the same call used for a normal login, since a
 * PDS/entryway URL is one of the three identifier types it accepts (handle, DID,
 * or host URL). The host's OAuth authorize page hosts the AT Protocol
 * account-creation flow (choose a handle, agree to terms, pass anti-abuse
 * checks); when the visitor finishes, the host redirects back here signed in.
 *
 * `accountPath`, given to no host yet, is the page of a host's own on which one
 * account is deleted, with `<did>` where its DID goes
 * ('/account/u/<did>/manage'). Without one Delete account opens the host's
 * /account, which shows whichever account the browser is signed in to there.
 * A host gets one once it has been seen to lead to Delete account signed out,
 * signed in, and signed in as another (docs/design/account-deletion.md §12,
 * §19.4).
 *
 * `region` is the geographic location of the host's servers (where the account's data lives).
 */
export const PDS_HOSTS = [
  {
    id: 'bluesky',
    name: 'Bluesky',
    host: 'https://bsky.social',
    domain: 'bsky.social',
    region: 'United States',
    recommended: true,
  },
  {
    id: 'blacksky',
    name: 'Blacksky',
    host: 'https://blacksky.app',
    domain: 'blacksky.app',
    region: 'United States',
  },
  {
    id: 'eurosky',
    name: 'Eurosky',
    host: 'https://eurosky.social',
    domain: 'eurosky.social',
    region: 'Germany',
  },
  {
    id: 'selfhosted',
    name: 'self-hosted.social',
    host: 'https://selfhosted.social',
    domain: 'selfhosted.social',
    region: 'United States',
  },
]

/** A sign-in host's `accountPath` ('bsky.social'), or null. */
export const accountPathOf = (host) => PDS_HOSTS.find((h) => h.domain === host)?.accountPath || null
