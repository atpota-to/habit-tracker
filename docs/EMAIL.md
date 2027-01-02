# The terms step and the account's email address

Decisions D-40 and D-41 (`docs/design/decisions.md`). The email half was built
first, on its own branch (#170: the address at sign-in, the two opt-ins and
sending through Resend); the terms step, the `ENABLE_EMAIL` switch and the
`withheld` mark were built on top of it on 2026-12-31. This page is how the
two work together, what is and isn't verified, and what is left before a
message can go to anyone. How to connect Resend is `docs/SETUP.md` §9a.

Not legal advice. The policy's words were written from the code; nobody
qualified has read them against data protection or marketing law.

## Where it stands

Live since 2026-12-31: `sql/034` is applied, the terms step is on the web and
the backend (#204), and `ENABLE_EMAIL` is on in production. No message can be
sent yet: `RESEND_API_KEY` and `EMAIL_FROM` are unset. `docs/SETUP.md`'s
status has what was checked on production and what was not.

## What there is

| | Where |
|---|---|
| The address table, with the two opt-ins and how far the digest has got | `sql/027_account_email.sql`, `sql/028_email_sending.sql` |
| Who accepted which version of the terms; the `withheld` mark; the deletion functions knowing both tables | `sql/034_terms_and_email.sql` |
| Reading an address from a host, keeping it, the two choices | `backend/lib/account-email.js` |
| Validating and keeping an acceptance | `backend/lib/account-terms.js` |
| `/account/terms` (accept, with the newsletter's tick) | `backend/api/account/terms.js` |
| `/account/email` (the address and the two choices, for Settings) | `backend/api/account/email.js` |
| The scope, behind `ENABLE_EMAIL` | `backend/lib/scopes.js` (`EMAIL_SCOPE`, `allowsEmail`), `backend/lib/config.js` |
| Sign-in reads the address before it hands the session over | `backend/api/oauth/callback.js` |
| What the session answer says | `backend/api/oauth/session.js`: `capabilities.terms`, `.email`; `terms: { accepted }`; `email: { held }`; `grants.email` |
| Sending: the newsletter, the daily digest, unsubscribe | `backend/lib/email-send.js`, `email-runs.js`, `backend/api/email/*` |
| The step that asks | `src/app/gate.js` (`terms`), `src/screens/terms/AcceptTerms.jsx` |
| Settings' Email newsletter and Email notifications rows | `src/screens/settings/SettingsRows.jsx`, `src/hooks/useEmailChoices.js`, `src/services/emailService.js` |
| The words | the terms step's in `src/utils/terms.js`, the two sheets' in `src/utils/youSettings.js` |
| The policy's lines | `src/constants/legal.js`; `POLICY_DATE` and `TERMS_VERSION` in `src/constants/legalFacts.js` |
| Checks | `backend/scripts/check-account-terms.mjs`, `check-account-sql.mjs` (034 run for real in PGlite), `scripts/check-oauth-scopes.mjs` (the scope, the endpoints, the sending), `scripts/check-terms.mjs`, `check-shell.mjs` (the gate) |
| Preview | `--terms accepted\|due\|fail`, `--email kept\|news\|unconfirmed\|none\|fail` |

## The terms step

The session check says the newest version the account has accepted
(`terms.accepted`, 0 for none), and `capabilities.terms` says the backend can
keep acceptances at all. The gate asks when that number is below the app's
`TERMS_VERSION`, and only on what this launch's own session check said. So:

- before `sql/034` is applied, nobody is asked;
- offline, or when the read fails, nobody is asked;
- nothing comes up over a page that is already drawn. A launch that opened on
  the saved session, whose last answer said the terms were accepted, and then
  hears they are due, asks at the next launch.

That makes it a record of agreement, not a lock. It cannot keep anyone out of
their data, and it does not have to: the terms also say that using the app is
agreeing.

Agreeing posts `{ version, policyDate, client: 'web', news? }`. The server
takes the account from the session, never from the request, and keeps the
first acceptance of each version. A second one changes nothing, so the 30 days
the arbitration opt-out counts from are the first day's.

`news: true` is the newsletter's tick. The step draws it only when the server
holds an address for the account (`email.held`), since otherwise there is
nowhere to send to. The server turns the newsletter on before it keeps the
acceptance, drops the tick when no address is kept or `ENABLE_EMAIL` is off,
and never turns anything off from this endpoint.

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
- It is never in the session answer, never in a log line, never in a record.
  On the device it is held in memory while Settings is open, to show which
  address the two choices send to, and stored nowhere.
- It is read again at each sign-in, so a change at the host reaches the
  server. A sign-in whose host gives no address deletes the row.
- A sign-in from before the switch has no such permission. Its account's
  address comes with the next sign-in (sessions last 30 days). Until then
  Settings shows no email rows for it and the terms step no tick.
- A host that refuses the scope is asked again without it, so the account
  signs in and no address is kept.
- With `ENABLE_EMAIL` off, nothing is asked for and nothing new is kept,
  whatever a sign-in was granted.

What may be sent to it, by the decision: notices about the account, security
and changes to the terms, to everyone with an address; the newsletter (tips,
onboarding and news) only to `news_opt_in`; the daily notification digest only
to `notify_opt_in`. Both choices start off, are changed only by the person
(the terms step's tick, Settings, or the unsubscribe link), and are sent only
to an address the host says is confirmed.

The digest reads notifications with the server's key, which the index's read
rules don't bind, so it asks the index's own probe about each notification's
actor and records and leaves out what a moderator took down (D-66,
`backend/lib/email-runs.js#moderatedFor`; `docs/MODERATION.md` §4). A probe
that fails fails the run, which the next one makes up; an index from before
`sql/038` has no probe, and nothing is left out.

### Someone who wants their address gone

Delete account deletes it with everything else. For the address alone, they
ask through Contact, and you set the mark by hand in the Supabase dashboard:

```sql
update trackerapp.trackerapp_account_emails set withheld = true where did = '<their DID>';
```

A trigger clears the address and both choices at once and at every later
sign-in, and a sign-in never deletes a marked row. If the account has no row
yet, insert one with `withheld = true`. Setting it back to false lets the next
sign-in keep the address again.

## Turning it on, in order

Steps 1, 2 and 4 were done on 2026-12-31; 3, 5 and 6 are the owner's.

1. Apply `sql/034_terms_and_email.sql` (after `027_account_email`,
   `028_email_sending` and 032; idempotent). It makes the deletion functions
   again with both tables, so 028, 031 and 032 need no re-run for them. After
   any later re-run of 028, 031 or 032, run 034 again.
2. Deploy the backend and the web. From here every account is asked once to
   accept the terms. Nothing about email changes yet.
3. Read the policy's lines about the address (`src/constants/legal.js`: the
   short version, What our server keeps, Services we rely on, Your choices,
   How long we keep data, the Europe paragraph, and the Terms' Agreement and
   Changes).
4. Set `ENABLE_EMAIL=true` on the backend and redeploy. The client metadata
   gains the scope; a host caches metadata for about ten minutes, so a sign-in
   in that window may be asked without it.
5. Sign in once yourself and look at the host's page, then at Settings.
6. To send anything: `docs/SETUP.md` §9a (verify the sending domain in
   Resend, then `RESEND_API_KEY` and `EMAIL_FROM`). Until both are set nothing
   sends and the daily digest's cron answers 503.

## What sending still lacks

Built: the newsletter endpoint (admin secret), the daily digest, an
unsubscribe link signed per account that works signed out, one-click
unsubscribe headers, a postal address in the footer, and sending only to
confirmed addresses.

Not built:

- **Notices to everyone.** There is no sender for a message that goes to every
  kept address (a change to the terms, say). The newsletter endpoint reaches
  only people who opted in, which is right for news and wrong for a notice.
- **Onboarding email.** No welcome or tips sequence exists. By the decision it
  is news, so it goes only to people who ticked the newsletter.
- **Bounces and complaints** fed back from Resend, so a dead address stops
  being written to.
- **Which messages are notices.** A notice is about the account or a change
  to the terms. Anything that promotes the app is news, whatever it is called.

## What has not been verified

- That the reference PDS answers `email` only to a sign-in holding that
  permission, and leaves it out for one that doesn't, was read in its source,
  not seen. Other hosts may differ.
- Two real hosts (`bsky.social` and `pds.atpota.to`) accepted a sign-in
  request carrying the permission on 2026-12-31. No sign-in was finished, so
  the host's page with the email line, and an address reaching the table,
  have not been seen.
- Whether a host's page lets a person decline that one line and still sign
  in. If one does, the account signs in with no address, which the code
  handles.
- No message has been sent through Resend by this app.
- The iOS app has the step and the two email rows since 2027-01-01 (plan P17.3),
  written on Linux: nobody has built or seen them. Its privacy manifest and the
  App Store answers list Email Address (`docs/ios/app-review.md`).
- The words on both screens and in the policy have had no legal review.
