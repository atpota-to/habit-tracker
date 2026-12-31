# The terms step and the account's email address

Decisions D-39 and D-40 (`docs/design/decisions.md`), built on 2026-12-31. This
page is how the two work, what is and isn't verified, and what is still to do
before anything is sent to anyone.

Not legal advice. The policy's words were written from the code; nobody
qualified has read them against data protection or marketing law.

## What there is

| | Where |
|---|---|
| Two private tables: who accepted which version of the terms, and each account's address with the news choice | `sql/034_terms_and_email.sql` |
| The library: validate and keep an acceptance, read an address from a host, keep it, the news choice | `backend/lib/account-contact.js` |
| The endpoints `/account/terms` and `/account/email` | `backend/api/account/contact.js` |
| The scope, behind `ENABLE_EMAIL` | `backend/lib/scopes.js` (`EMAIL_SCOPE`, `allowsEmail`), `backend/lib/config.js` |
| Sign-in reads the address before it hands the session over | `backend/api/oauth/callback.js` |
| What the session answer says | `backend/api/oauth/session.js`: `capabilities.terms`, `.email`, `.emailGrant`; `terms: { accepted }`; `email: { held, news }` |
| The step that asks | `src/app/gate.js` (`terms`), `src/screens/terms/AcceptTerms.jsx` |
| Settings' Email row and sheet | `src/screens/settings/SettingsRows.jsx`, `EmailSheet.jsx`, `src/hooks/useEmailSettings.js` |
| Every word on both, and when the terms are due | `src/utils/terms.js` |
| The policy's lines | `src/constants/legal.js` (`POLICY_DATE`, `TERMS_VERSION`) |
| Checks | `backend/scripts/check-account-contact.mjs`, `check-account-sql.mjs` (034 run for real in PGlite), `scripts/check-terms.mjs`, `check-shell.mjs` (the gate) |
| Preview | `--terms accepted\|due\|fail`, `--email kept\|news\|unconfirmed\|none\|old\|fail` |

## The terms step

The session check says the newest version the account has accepted
(`terms.accepted`, 0 for none), and `capabilities.terms` says the backend can
keep acceptances at all. The gate asks when that number is below the app's
`TERMS_VERSION`, and only on what this launch's own session check said. So:

- before `sql/034` is applied, nobody is asked;
- offline, or when the read fails, nobody is asked;
- nothing comes up over a page that is already drawn.

That makes it a record of agreement, not a lock. It cannot keep anyone out of
their data, and it does not have to: the terms also say that using the app is
agreeing.

Agreeing posts `{ version, policyDate, client: 'web', news? }`. The server
takes the account from the session, never from the request, and keeps the
first acceptance of each version. A second one changes nothing, so the 30 days
the arbitration opt-out counts from are the first day's.

To ask everyone again: raise `TERMS_VERSION` and move `POLICY_DATE`. Raise it
only for a change people must agree to. A rewording moves the date alone.

## The email address

With `ENABLE_EMAIL=true`, sign-in asks for one more permission,
`account:email`. It can't go into the app's permission set, so the host's
page shows it as a line of its own. After the host sends the person back, the
backend calls `com.atproto.server.getSession` as that sign-in and keeps
`email` and `emailConfirmed`. It tries for four seconds and then goes on: a
slow host never holds a sign-in up.

- The address is read from the host and from nowhere else. No endpoint takes
  one from a browser.
- It is never in the session answer, never in a log line, never on the
  device, never in a record.
- It is read again at each sign-in and each time Settings' Email sheet opens,
  so a change at the host reaches the server.
- A sign-in from before the switch has no such permission. Its account's
  address comes with the next sign-in (sessions last 30 days), and the sheet
  says "Sign out and in again to share it."
- A host that refuses the scope is asked again without it, so the account
  signs in and no address is kept.

What may be sent to it, by the decision: notices about the account, security
and changes to the terms, to everyone; tips, onboarding and news only to
`news = true`. The choice is off to begin with, offered on the terms step and
in Settings.

### Someone who wants their address gone

Delete account deletes it with everything else. For the address alone, they
ask through Contact, and you set the flag by hand in the Supabase dashboard:

```sql
update trackerapp.trackerapp_account_emails set withheld = true where did = '<their DID>';
```

A trigger clears the address at once and drops it at every later sign-in.
Setting it back to false lets the next sign-in keep it again.

## Turning it on, in order

1. Apply `sql/034_terms_and_email.sql` (after 032; idempotent). After any
   later re-run of 028, 031 or 032, run it again.
2. Deploy the backend and the web. From here every account is asked once to
   accept the terms. Nothing about email changes yet.
3. Read the policy's lines about the address (`src/constants/legal.js`: the
   short version, What our server keeps, Your choices, How long we keep data,
   the Europe paragraph, and the Terms' Agreement and Changes). They say an
   address is kept "if your account host gives us" one, which is true with the
   switch off as well.
4. Set `ENABLE_EMAIL=true` on the backend and redeploy. The client metadata
   gains the scope; a host caches metadata for about ten minutes, so a sign-in
   in that window may be asked without it.
5. Sign in once yourself and look at the host's page, then at Settings →
   Email.

## Before the first message is sent

None of this is built or chosen:

- **A mail service**, with its name added to the policy's Services we rely on.
- **A sending domain** with SPF, DKIM and DMARC.
- **A way out in every news message**: an unsubscribe link that works without
  signing in, which means a signed token per account and an endpoint that sets
  `news = false`. Gmail and Yahoo also ask bulk senders for one-click
  unsubscribe headers.
- **The company's postal address** in every news message (CAN-SPAM).
- **Bounces and complaints** fed back, so a dead address stops being written
  to.
- **Which messages are notices.** A notice is about the account or a change
  to the terms. Anything that promotes the app is news, whatever it is called.

## What has not been verified

- No real host has been asked for `account:email` by this app. That the
  reference PDS answers `email` only to a sign-in holding that permission, and
  leaves it out for one that doesn't, was read in its source, not seen. Other
  hosts may differ.
- Whether a host's page lets a person decline that one line and still sign
  in. If one does, the account signs in with no address, which the code
  handles.
- The iOS app has neither the step nor the Email row (plan P16.3). It signs in
  through the same backend, so with the switch on, an account that signs in
  there is asked for the address too. The App Store privacy label has to list
  Email Address before a build goes to review (`docs/ios/app-review.md`).
- The words on both screens and in the policy have had no legal review.
