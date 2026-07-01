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
 * `icon` names map to lucide-react components in PdsHostChooser. `region` is the
 * geographic location of the host's servers (where the account's data lives).
 */
export const PDS_HOSTS = [
  {
    id: 'bluesky',
    name: 'Bluesky',
    host: 'https://bsky.social',
    domain: 'bsky.social',
    icon: 'Cloud',
    region: 'United States',
    recommended: true,
  },
  {
    id: 'blacksky',
    name: 'Blacksky',
    host: 'https://blacksky.app',
    domain: 'blacksky.app',
    icon: 'Users',
    region: 'United States',
  },
  {
    id: 'eurosky',
    name: 'Eurosky',
    host: 'https://eurosky.social',
    domain: 'eurosky.social',
    icon: 'Globe',
    region: 'Germany',
  },
  {
    id: 'selfhosted',
    name: 'self-hosted.social',
    host: 'https://selfhosted.social',
    domain: 'selfhosted.social',
    icon: 'Server',
    region: 'United States',
  },
]
