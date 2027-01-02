# App Review, the privacy label and the release build

What the iOS app says of itself to App Review and in App Store Connect
(README F7.3), checked against the code. Where a spec and this file differ on
a fact about the app, the code was read again for this file. The sources:
[25](port/25-health-opt-in.md) §10, [24](port/24-supporters-storekit.md)
§3.4, §9.1 and §9.5, [00](port/00-conventions.md) §1.4, §2 and C-80.
Guidelines are quoted from the version of October 16, 2026.

- [Yours to do](#yours-to-do)
- [Notes for App Review](#notes-for-app-review)
- [App Privacy answers](#app-privacy-answers)
- [Purpose strings and entitlements](#purpose-strings-and-entitlements)
- [Lines the privacy policy needs](#lines-the-privacy-policy-needs)
- [Put in on a default](#put-in-on-a-default)
- [What review may object to](#what-review-may-object-to)
- [The release build](#the-release-build)

## Yours to do

1. **Finish Delete account's server part before the build goes to App Review**
   (5.1.1(v)). The backend and `sql/028` are live since 27 December 2026, the
   consumer since the 29th; the trial is left, step 6 of the
   [README](README.md)'s "Yours to do, in order". How it works, and what is unproven:
   `docs/design/account-deletion.md`.
2. **Read the policy's new lines** ([below](#lines-the-privacy-policy-needs))
   before a build goes to App Review or to testers outside your team. They are
   live: the page the app opens said "Effective December 29, 2026" on 30 December.
   The lines of 31 December (accepting the terms, the account's email
   address, the newsletter and email notifications, Resend: D-40, D-41) are
   live since that day; the date reads December 31.
   **Email Address is in the answers below** and in `PrivacyInfo.xcprivacy`
   since 2027-01-01 (P17.3): the app signs in through the same backend, and
   `ENABLE_EMAIL` is on in production since 2026-12-31 (`docs/EMAIL.md`), so
   its accounts' addresses are kept too. Give App Store Connect its two
   purposes.
3. **The app's name is in** (D-14, I-2): Ethogram, on every screen and on the
   Home Screen, so no "placeholder text" is left of it (2.1(a)). The bundle id
   is `app.ethogram`; it can't change once a build is uploaded.
4. **Answer the defaults** ([below](#put-in-on-a-default)): the four types of
   I-12, Search History, Contacts and Precise Location.
5. **Set the release's own values** in `ios/Config/Local.xcconfig` or on the
   command line: the team, the backend, Supabase, the web app's address and
   host, `TRACKER_PRIVACY_POLICY_URL`. A Release build stops without the web
   address or the policy's.
6. **Make the demo account** App Review signs in with: an Atmosphere account
   of its own, with a tracker of each kind and a few weeks of entries, past
   first run. Its handle and password go in App Store Connect's sign-in
   fields, never in this repository. Its host must not ask for a code by
   email at sign-in, and the backend must be up while the build is in review.
   **And a second one to delete**, with a few records in it and nothing you
   want to keep: its handle and password go into the notes of App Review
   Information, never in this repository. Once it has been used it is
   empty, and can be filled again for the next build.
7. **App Store Connect**: the record, the privacy answers, the products and
   the sandbox run-through (24 §9.1, F7.4), the age rating (the terms and the
   policy say 18 or older, so choose 18+ in place of the calculated rating),
   and a description that names Apple Health (2.5.1) and links the terms and
   the policy (3.1.2(c)).

## Notes for App Review

For App Review Information › Notes, at most 4,000 characters with both parts:
they come to 3,885, which leaves 115, enough for a line with the second
account's handle and password. App Store Connect's sign-in fields hold only the
first account.
Every path was read from the app's own code.

### The app and Apple Health

```text
This app is a tracker for habits and health, built on the AT Protocol (the open network behind Bluesky, which the app calls the Atmosphere). A person signs in with their own Atmosphere account, and their trackers are records in that account. It needs an account because that is where everything they track is saved.

APPLE HEALTH is optional. A tracker can fill in from Apple Health (for example steps or sleep) and can save what the person logs (for example water) to Apple Health. The person chooses how far back it is filled in, and which past workouts come in.

By default, figures read from Apple Health stay on the device: they are shown in the app and never sent anywhere. For each tracker, the person can choose to copy its figures into their account: as public records, or into the private space or group space the tracker is kept in. A confirmation first says which, and nothing is copied without it. Reproductive health, state of mind, heart and blood pressure readings and alcohol can never be copied.

A workout tracker (for example Running) can fill in one row for each workout: its distance, moving time, elevation, cadence and calories. Heart rate during a workout is shown on the device and never copied. A workout's route is read only if the person turns routes on for that tracker, and only a simplified line is kept, never the full track: public, with the first and last 500 m cut off, or whole in their private space. The copy confirmation names each of these, and a later setting that would copy more waits until the person agrees again.

The app never saves back to Apple Health a figure it read there, never uses Apple Health data for advertising, marketing or analytics, and keeps nothing from Apple Health in iCloud.

To see it, signed in with the demo account: open Trackers, tap New, choose From Apple Health, tap Next, choose Steps, and go on to the last step. "Where its figures go" is there, set to "Only on this iPhone". Create Steps opens a screen that says what is asked for, then Apple Health's own request, then, if it has earlier days, asks how far back. You, then All settings, then Apple Health lists every linked tracker, and stops each one or all of them. Apple Health's own permission is changed in Settings, Privacy & Security, Health. A Simulator has no background delivery, so there the figures come in when the app is opened.
```

### Supporters and the rest

```text
DELETING AN ACCOUNT (5.1.1(v)): You, then All settings, then Delete account. "Delete my Ethogram data" deletes what this app keeps in the account, on our server and on the device, in the app, and says when it is done. A subscriber is told that Apple goes on billing, with a button to manage the subscription. The account itself belongs to the person's account host (for example Bluesky) and works in other apps, so "Delete my whole account" opens that host's own account page in Safari: no app can delete it for them. To try it, use the second account in the sign-in notes.

SUPPORTER (monthly or yearly) shows a supporter badge beside the subscriber's name throughout the app (the You tab, feed cards, replies, the leaderboard, profiles) and on the web app, for as long as the subscription lasts, and lifts two limits: without it 10 trackers can be active and 2 custom boards kept at once, the oldest first, and the rest are read only, never deleted. No feature is only for subscribers. To see it: open You, then All settings, then Support the app, and subscribe with a sandbox account. The badge appears on the You tab at once. A sandbox purchase does not light it for other people.

OTHER PEOPLE'S CONTENT: someone else's profile, tracker, check-in, reply or challenge, and an Atmosphere Group you do not run, can be reported from its More menu, and the person blocked from their profile, tracker, check-in or reply. Reports go privately to our moderators, and blocking hides both people from each other. Settings, Contact has our address.

REMINDERS are local notifications, asked for when one is turned on. THE CAMERA is asked for only when a photo is taken for an entry.
```

The review screenshot for the products is the Support sheet with both prices
(24 §3.4).

## App Privacy answers

The answers in App Store Connect are the app's `PrivacyInfo.xcprivacy` word
for word, and `PrivacyManifestTests` holds the file to this table. Each type
is used for **App Functionality** alone, but Email Address, which is also used
for **Developer's Advertising or Marketing**, and none for tracking.

| Type in App Store Connect | Linked | What it is in the app | Decided |
|---|---|---|---|
| Health & Fitness › Health | yes | what people type into health trackers (weight, mood, sleep), indexed by our AppView; figures copied from Apple Health, by consent | C-80 |
| Health & Fitness › Fitness | yes | workouts, distances and steps, the same way | C-80 |
| Purchases › Purchase History | yes | a supporter's plan, its state, its dates and Apple's transaction id | C-80, 24 §9.5 |
| Identifiers › User ID | yes | the account's DID and handle | default, I-12 |
| Contact Info › Name | yes | the profile's display name | default, I-12 |
| Contact Info › Email Address | yes | the address the account's host gives our server at sign-in: notices about the account and the terms, and, for whoever turns them on, email notifications and the newsletter | D-41 |
| User Content › Photos or Videos | yes | photos on an entry, the profile's picture and banner, and a group's picture | default, I-12 |
| User Content › Other User Content | yes | trackers, entries, notes, replies, challenges, a group's words and what is said when asking to join one, a report's details | default, I-12 |
| Contacts › Contacts | yes | follows, blocks and a challenge's invited people | **new**, below |
| Location › Precise Location | yes | a workout's public route: a line of points at five decimal places | default, I-106 |
| Search History › Search History | **no** | what is typed to find a book, a film or a person, sent to Bookhive, Wikidata, typeahead.waow.tech or Bluesky with no account and no key | default, I-12 |

**Contacts** is in no spec. The app never reads the phone's contacts, and
asks for none. Apple defines the type as "a list of contacts in the user's
phone, address book, or social graph", and the app writes follows, blocks and
invitations that our AppView indexes against the account. For an account that
turns it on (D-36, `port/27-bluesky-graph.md`) the AppView indexes its Bluesky
follows and blocks as well, for as long as it is on.

**Not declared**, and why:

- *Sensitive Info*: the sensitive Apple Health types never leave the device.
- *Coarse Location*: nothing asks for the phone's location. A route comes from
  a file or from Apple Health.
- *Usage Data*, *Diagnostics*, *Device ID*, *Advertising*: there is no
  analytics, crash reporting, advertising or third-party code in the app. The
  host's request logs (IP addresses, for a while) are kept to run and secure
  the service, as the policy says.
- *Payment Info*: Apple takes the payment. A password is typed on the
  account's host's own page, never in the app.

**Required-reason APIs.** The app and the widget call one category,
`UserDefaults`: the App Group's values (`1C8F.1`), which fall back to the
app's own where the group can't be had (`CA92.1`). Neither reads a file's
dates or attributes, the time since boot, the disk's free space or the
keyboards. So `FileTimestamp`, which 00 §2 asks for "wherever a file's
modification date or attributes are read", is in neither manifest.
The widget collects nothing: it reads a snapshot on the device.

## Purpose strings and entitlements

| Key | Text | Asked when |
|---|---|---|
| `NSHealthShareUsageDescription` | Reads the Apple Health data you link to a tracker, such as steps, sleep or a run and its route, so that tracker fills in on its own. What it reads stays on this device unless you choose to copy it into your account. | a tracker is linked, for that tracker's types |
| `NSHealthUpdateUsageDescription` | Saves what you log in a linked tracker, such as water or weight, to Apple Health. | saving is turned on for a tracker |
| `NSCameraUsageDescription` | Takes the photos you add to an entry. | Take a photo is pressed |

There is no fourth, and none is missing: photos are picked in the system's
picker, which asks for nothing; an export goes through the share sheet as a
file; a route's points come through Apple Health; notifications have no
purpose string.

| Entitlement | Where | Why |
|---|---|---|
| `com.apple.developer.healthkit` | app | reading and saving |
| `com.apple.developer.healthkit.access` (empty) | app | no clinical records |
| `com.apple.developer.healthkit.background-delivery` | app | a linked tracker fills in without being opened |
| `com.apple.security.application-groups` (`group.app.ethogram`) | app, widget | the snapshot, the settings and the session the widgets and Shortcuts read |

Nothing else is asked for, and nothing in the code needs more. In-App
Purchase has no entitlement, reminders are local (no push), and no
notification is time-sensitive. Still to come: `webcredentials:<host>` for
the https sign-in callback, once I-100 names the host. Background modes are
`fetch` alone, for the app's two refresh tasks. Never use Xcode's Signing &
Capabilities editor, which adds keys of its own (00 §2).

`ITSAppUsesNonExemptEncryption` is `false`, so App Store Connect asks nothing
about export: the app has the system's HTTPS and Keychain, and SHA-256 to
name records, and encrypts nothing itself.

## Lines the privacy policy needs

They are in `src/constants/legal.js`, written on 27 December 2026 from the lines
that stood here: an item of the short version, the Apple Health section, a
sentence on reminders, four paragraphs under "On your device" and an item of
"Services we rely on". Read against the code on the way in, most of them said
less or more than the app does, and were put right there:

- that a tracker uses Apple Health is in its record for the everyday types
  (`HealthPolicy.linkLivesInRecord`), not on the device alone, and a sensitive
  type's tracker still has a public name;
- the permission can be changed in the Health app too, not only in Settings;
- a figure logged in a tracker that fills in and saves may live in Apple Health
  alone, and where other apps hold part of a day the app saves the rest of it
  (`HealthDerivation.contribution`), so "never saves a figure it worked out"
  was wrong, here, in the notes above and in the app's own Settings;
- each figure saved there carries the tracker's address, and with it the
  account's DID (`HealthMetadata`), which another app allowed to read that type
  can see;
- only what is read from Apple Health is kept to the device: the same heart rate
  typed in, or brought in from a file, is an entry;
- copies of days and sessions follow Apple Health by themselves
  (`TrackerStore.copyHealth`), so "we never remove records on our own" needed its
  exception, for a tracker connected to another app's records too; a copied
  workout stays (I-85);
- stopping is done on each device, copied workouts can be deleted only on the
  device that copied them, and what is copied doesn't stay on the device;
- a sign-out leaves copies waiting to sync, a few small notes, and, while another
  account there uses Apple Health, the list of what was saved to it;
- Siri is told what is logged by hand, with a number's amount and a timer's
  category (`IntentDonations`), a private space's trackers included, is given
  what it is asked for (`IntentServiceAdapter`), and the open page can go on
  on another device (`OnscreenActivity`);
- a backup holds more than settings (a note just posted, a report not sent, the
  running timer) and, with the Keychain in it, the session tokens
  (`kSecAttrAccessibleAfterFirstUnlock`);
- suggestions by Apple Intelligence are worked out on the device (22): new.

These are live since 29 December 2026. A change to any of them in the app is a
change to that page. The app opens the live page, so it must be deployed before
the build that brings it goes to App Review or to testers outside your team;
move `POLICY_DATE` to that day. The App Store
supporter lines (24 §9.5) and the Books and films lines were there already.

How an account is deleted is there too, with what the consumer does since
29 December 2026 (README, "Yours to do, in order", 5).

## Put in on a default

Each is in the build now and waits for your yes. To take one out, delete its
dictionary from `ios/Tracker/Resources/PrivacyInfo.xcprivacy`, its name from
`PrivacyManifestTests`, and don't give the answer in App Store Connect.

| What | Question | Default put in | The case against |
|---|---|---|---|
| User ID, Name, Photos or Videos, Other User Content | I-12, first | declared, linked | none found: our AppView keeps all four |
| Search History | I-12, third | declared, not linked | Apple's "third-party partners" are those whose code is in the app, and these are services it calls |
| Precise Location | I-106 | declared, linked | none while a route can be public |
| Contacts | new | declared, linked | someone may read the label as the phone's address book, which the app never opens |
| Copying Apple Health figures into the account | I-12, second | submitted with copying on | see below |
| Terms of use | I-48, I-75 | Apple's standard licence | the web has `/terms` of its own |
| The callback's domain | I-100 | none: the app's own scheme | a release should use the https address |

## What review may object to

- **Account deletion, 5.1.1(v).** "If your app supports account creation, you
  must also offer account deletion within the app." The app deletes all of its
  own: every record it keeps in the account, what our server has, and the
  device's copies. The account itself is the host's, works in every other
  Atmosphere app, and no permission we ask for lets an app delete it, so
  **Delete my whole account** opens the host's page. Apple accepts a link
  "directly to the page" where deletion is finished, and what we open is the
  host's sign-in, one menu short of it: the reference host's Delete account is
  inside its account page. Newer hosts have an address of their own for it. If
  you see it work on bsky.social (the README's step 7), one line in
  `PDSHosts.swift` makes the app open that. The fallback is to take Create an
  account out of the iOS app, so that it only signs in.
- **The word beta, 2.2.** Betas belong on TestFlight, not on the App Store
  (read in copies of the guideline on 2027-01-01, not on Apple's page). The
  web says it is in beta, in a tag beside its name and a line in Settings'
  About; the iOS app says neither, and its store page shouldn't either, in
  its words or its screenshots. Groups' own beta line stays: it is about the
  Atmosphere Groups standard, not about the app.
- **Where sign-in tokens are kept, 5.1.1(v).** "An app may not store
  credentials or tokens to social networks off of the device." Our backend
  holds the host's OAuth tokens and the phone holds a session of ours. The
  answer: the account is where this app's own data is saved, not a login
  borrowed from a social network, and it works with any host.
- **Copying Apple Health figures, 5.1.2(i) and 5.1.3.** The figures go to the
  person's own host and to a public network, after a consent for that tracker
  on that device which says so. Earlier days and past workouts have a box of
  their own, off, and only the days or the workouts it names are copied (26 §4).
  If review refuses, set
  `FeatureFlags.healthCopying` to `false`
  (`ios/Packages/TrackerKit/Sources/TrackerKit/Model/Features.swift`): the
  choice goes everywhere, nothing is copied any more, and reading on the
  device and saving stay. Then take the copying sentences out of the notes
  and the policy. The label stays as it is, for what people type.
- **A subscription for a badge, 3.1.2(a).** Plan B is a non-renewing year,
  `app.ethogram.supporter.oneyear` (24 §3.4, I-47): made in App Store
  Connect, not submitted, and not in the code. Since the free limits
  (00 C-304) the subscription lifts those too, so it is no longer for a badge
  alone.
- **The free limits need the subscription to be there to buy, 3.1.1.** The
  limits come from the server and reach both apps at once
  (`docs/SUPPORTERS.md`, "The free limits"). Send both subscriptions for review
  with the version that has them: until they can be bought, the app says what
  the limit is with no way past it. The numbers in the notes above are the
  server's `FREE_TRACKERS` and `FREE_BOARDS`: change them together.
- **Other people's content, 1.2.** Report, Block and Contact are in the app,
  Report on an Atmosphere Group's page too (00 C-298).
  Apple also asks for "a method for filtering objectionable material from
  being posted", and the app has none before a post: posts are records in
  people's own accounts, and what we can filter is what our index shows.
  **Since 1 January 2027 there is a way to act on a report** (web D-66,
  `port/28-moderation.md`, `docs/MODERATION.md` §4): a moderator, an account
  the server names, can hide one record for everyone, keep an account off
  the feeds, or stop showing an account at all, from the same menus that
  carry Report and from a Moderation page in Settings that lists the open
  reports. It is enforced in the index, so both apps and a visitor's pages
  honour it. Guideline 1.2 asks for exactly this (reports acted on, the
  content removed, the person who posted it removed), so say it in the
  review notes once it is on. **It is not on yet**: `sql/038` isn't applied
  and no moderator is named (`docs/SETUP.md` §9b), and a build sent for
  review before then should describe only Report, Block and Contact. What it
  still isn't: a filter before posting, a promise of a time to act (Apple
  suggests 24 hours; nothing in the app says one), or a notice to the
  person. The iOS screens were written on Linux and have never been built or
  seen: look at them on a Mac before naming them to App Review.

## The release build

No address, key, team or name of anyone's is in the repository, so a check
passes placeholders in, from the repo root:

```sh
xcodebuild -project ios/Tracker.xcodeproj -scheme Tracker -configuration Release \
  -destination 'generic/platform=iOS' -archivePath <folder>/Tracker.xcarchive \
  -skipMacroValidation CODE_SIGNING_ALLOWED=NO \
  TRACKER_BACKEND_URL=https://backend.example.com \
  TRACKER_WEB_APP_URL=https://app.example.com TRACKER_WEB_HOST=app.example.com \
  TRACKER_PRIVACY_POLICY_URL=https://app.example.com/privacy archive
```

The gallery, the sample accounts and the launch arguments that open them are
in `#if DEBUG`, and `EXCLUDED_SOURCE_FILE_NAMES` leaves their files out of
Release. `ReleaseSourceTests` holds the source to that, and
`node ios/Tools/check-release.mjs <folder>/Tracker.xcarchive` reads the archive itself:
its files, its names, its words, its Info.plist and its manifests.
