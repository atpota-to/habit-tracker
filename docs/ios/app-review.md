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

1. **Put the server's part of Delete account live before the build goes in**
   (5.1.1(v)): `sql/028`, the backend and the consumer, steps 1 to 6 of the
   [README](README.md)'s "Yours to do, in order". The app has the page, and
   without the server its button says "Our server isn’t answering, so nothing
   is deleted yet." How it works, and what is unproven:
   `docs/design/account-deletion.md`.
2. **Put the policy's lines on the web page** ([below](#lines-the-privacy-policy-needs)),
   move `POLICY_DATE` on, and deploy it before the build goes in. The app
   opens the live page.
3. **Name the app (D-14, I-2).** The landing, the sign-in and other screens
   still say "[App name]", and the Home Screen says "Tracker". Apple asks for
   "placeholder text" to be gone before a submission (2.1(a)). The name is
   `AppInfo.name` (`ios/Packages/TrackerKit/Sources/TrackerKit/Model/AppInfo.swift`)
   and `TRACKER_DISPLAY_NAME` (`ios/Config/Base.xcconfig`).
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
they come to 3,924, which leaves 76, enough for one short line with the second
account's handle and password. App Store Connect's sign-in fields hold only the first.
Every path was read from the app's own code. If the app has a name by then
(D-14), begin with it, and put it where "[App name]" stands.

### The app and Apple Health

```text
This app is a tracker for habits and health, built on the AT Protocol (the open network behind Bluesky, which the app calls the Atmosphere). A person signs in with their own Atmosphere account, and their trackers are records in that account. It needs an account because that is where everything they track is saved.

APPLE HEALTH is optional. A tracker can fill in from Apple Health (for example steps or sleep) and can save what the person logs (for example water) to Apple Health. The person chooses how far back it is filled in, and which past workouts come in.

By default, figures read from Apple Health stay on the device: they are shown in the app and never sent anywhere. For each tracker, the person can choose to copy its figures into their account, which makes them public records, unless the tracker or that column is kept in the person's private space. Before the first copy, the app shows a confirmation that says exactly that, and nothing is copied without it. Reproductive health, state of mind, heart and blood pressure readings and alcohol can never be copied.

A workout tracker (for example Running) can fill in one row for each workout: its distance, moving time, elevation, cadence and calories. Heart rate during a workout is shown on the device and never copied. A workout's route is read only if the person turns routes on for that tracker, and only a simplified line is kept, never the full track: public, with the first and last 500 m cut off, or in the person's private space, as they chose. The copy confirmation names each of these, and a later setting that would copy more waits until the person agrees again.

The app never saves a figure it worked out to Apple Health, never uses Apple Health data for advertising, marketing or analytics, and keeps nothing from Apple Health in iCloud.

To see it, signed in with the demo account: open Trackers, tap New, choose From Apple Health, tap Next, choose Steps, and go on to the last step. "Where its figures go" is there, set to "Only on this iPhone". Create Steps opens a screen that says what is asked for, then Apple Health's own request, then, if it has earlier days, asks how far back. You, then All settings, then Apple Health lists every linked tracker, and stops each one or all of them. Apple Health's own permission is changed in Settings, Privacy & Security, Health. A Simulator has no background delivery, so there the figures come in when the app is opened.
```

### Supporters and the rest

```text
DELETING AN ACCOUNT (5.1.1(v)): You, then All settings, then Delete account. "Delete my [App name] data" deletes what this app keeps in the account, on our server and on the device, in the app, and says when it is done. A subscriber is told that Apple goes on billing, with a button to manage the subscription. The account itself belongs to the person's account host (for example Bluesky) and works in other apps, so "Delete my whole account" opens that host's own account page in Safari: no app can delete it for them. To try it, use the second account in the sign-in notes.

SUPPORTER (monthly or yearly) shows a supporter badge beside the subscriber's name throughout the app (the You tab, feed cards, replies, the leaderboard, profiles) and on the web app, for as long as the subscription lasts. Nothing else depends on it. To see it: open You, then All settings, then Support the app, and subscribe with a sandbox account. The badge appears on the You tab at once. A sandbox purchase does not light it for other people.

OTHER PEOPLE'S CONTENT: someone else's profile, tracker, check-in, reply or challenge can be reported from its More menu, and the person blocked from their profile, tracker, check-in or reply. Reports go privately to our moderators, and blocking hides both people from each other. Settings, Contact has our address.

REMINDERS are local notifications, asked for when one is turned on. THE CAMERA is asked for only when a photo is taken for an entry.
```

The review screenshot for the products is the Support sheet with both prices
(24 §3.4).

## App Privacy answers

The answers in App Store Connect are the app's `PrivacyInfo.xcprivacy` word
for word, and `PrivacyManifestTests` holds the file to this table. Each type
is used for **App Functionality** alone, and none for tracking.

| Type in App Store Connect | Linked | What it is in the app | Decided |
|---|---|---|---|
| Health & Fitness › Health | yes | what people type into health trackers (weight, mood, sleep), indexed by our AppView; figures copied from Apple Health, by consent | C-80 |
| Health & Fitness › Fitness | yes | workouts, distances and steps, the same way | C-80 |
| Purchases › Purchase History | yes | a supporter's plan, its state, its dates and Apple's transaction id | C-80, 24 §9.5 |
| Identifiers › User ID | yes | the account's DID and handle | default, I-12 |
| Contact Info › Name | yes | the profile's display name | default, I-12 |
| User Content › Photos or Videos | yes | photos on an entry, and the profile's picture and banner | default, I-12 |
| User Content › Other User Content | yes | trackers, entries, notes, replies, challenges, a report's details | default, I-12 |
| Contacts › Contacts | yes | follows, blocks and a challenge's invited people | **new**, below |
| Location › Precise Location | yes | a workout's public route: a line of points at five decimal places | default, I-106 |
| Search History › Search History | **no** | what is typed to find a book, a film or a person, sent to Bookhive, Wikidata or Bluesky with no account and no key | default, I-12 |

**Contacts** is in no spec. The app never reads the phone's contacts, and
asks for none. Apple defines the type as "a list of contacts in the user's
phone, address book, or social graph", and the app writes follows, blocks and
invitations that our AppView indexes against the account.

**Not declared**, and why:

- *Sensitive Info*: the sensitive Apple Health types never leave the device.
- *Coarse Location*: nothing asks for the phone's location. A route comes from
  a file or from Apple Health.
- *Usage Data*, *Diagnostics*, *Device ID*, *Advertising*: there is no
  analytics, crash reporting, advertising or third-party code in the app. The
  host's request logs (IP addresses, for a while) are kept to run and secure
  the service, as the policy says.
- *Email Address*, *Payment Info*: the password and address someone signs up
  with are typed on their host's own page, and Apple takes the payment.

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
| `com.apple.security.application-groups` (`group.to.atpota.tracker`) | app, widget | the snapshot, the settings and the session the widgets and Shortcuts read |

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

For `src/constants/legal.js`, in its own format, with `POLICY_DATE` moved on.
The page was read at December 17, 2026: it says nothing of Apple Health, and
speaks of the browser where the iOS app keeps things its own way. The App
Store supporter lines (24 §9.5) and the Books and films lines are already
there. This file changes no web page.

```js
// PRIVACY, 'The short version': one more item
'On iPhone and iPad, Apple Health is optional. What the app reads from it stays on your device unless you choose to copy a tracker’s figures into your account.',

// PRIVACY: a new section after 'Health and fitness figures'
['h', 'Apple Health'],
['p', 'On iPhone and iPad, a tracker can fill in from Apple Health, and can save what you log in it to Apple Health. Apple Health asks you first, type by type, and only your device’s settings can change what it allows.'],
['ul', [
  '**What it reads:** only the types you link to a tracker, such as steps, sleep, weight, water or your workouts, and only to fill that tracker in.',
  '**On your device by default:** what the app reads from Apple Health is shown on that device and isn’t sent to us or to your account.',
  '**Copying, only if you choose:** for each tracker, you can choose to copy its figures from Apple Health into your account. Copied figures are entries like any other: public records kept off your profile and the feeds, or kept in a private space where the tracker, a column or its routes are. Our index of public records includes the public ones, challenges you join can count them, and anyone who opens the tracker can see figures worked out from them, such as this week’s distance.',
  '**Always on your device:** reproductive health, state of mind, heart and blood pressure readings, alcohol, and your heart rate during workouts are never copied into your account or sent to us.',
  '**Workout routes:** the app reads a workout’s route only if you turn routes on for that tracker, and copies it only as you chose there: a simplified line that is public for good once saved, or kept in your private space. The full track is never uploaded or kept.',
  '**Saving to Apple Health:** if you turn it on for a tracker, what you log there is saved to Apple Health too. The app never saves a figure it worked out.',
  '**What we never do:** use Apple Health data for ads, marketing or data mining, sell it, or keep it in iCloud.',
  '**Stopping:** stop a tracker in its settings, or stop everything in the app’s Settings under Apple Health. You choose whether copied entries are kept or deleted, and apps that already read them may keep a copy. To take away Apple Health’s permission, use Settings › Privacy & Security › Health on your device.',
]],

// PRIVACY, 'What our server keeps', the end of the Reminders item
'… On iPhone and iPad, the app makes its reminders on the device itself, and sends us nothing about them.',

// PRIVACY, 'On your device': three more paragraphs
['p', '**On iPhone and iPad,** the app keeps all this in its own storage on the device, and a session token for each account in the device’s Keychain. Signing out removes that account’s token and the device’s copy of its data, except changes that haven’t synced yet. The account stays listed until you forget it in Accounts.'],
['p', 'The app also keeps what it reads from Apple Health, and which trackers use it, on that device alone, never in iCloud or a device backup. Signing out of an account there removes what it keeps for that account.'],
['p', 'Your trackers’ names and descriptions are given to the device’s own search, Siri and Shortcuts, so you can find them there.'],
['p', 'A backup you make of the device, to iCloud or a computer, holds a few of the app’s settings, such as your check-in times, the names of your private spaces and which accounts are signed in here. It doesn’t hold your entries, or anything read from Apple Health.'],

// PRIVACY, 'Services we rely on': one more item
'**Apple Health** on your iPhone or iPad, only if you link a tracker to it. It stays on your device, and Apple’s privacy policy covers it.',
```

25 §10.5 has the reasons for the Apple Health lines; "the public ones" is
added to its Copying item, since a private space is never indexed. The
Reminders, Keychain and search lines are I-74's and this review's. The backup
line is there because `UserDefaults` can't be left out of a backup: without it,
"stay on your device" is not the whole of it.

How an account is deleted is written there already
(`docs/design/account-deletion.md` §15.1): three of its lines rest on the
consumer, so the page goes out after it. One line more, only if it ships:
suggestions by Apple Intelligence (22; "worked out on your device, and what
they read isn’t sent to us or to Apple’s servers").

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
  `to.atpota.tracker.supporter.oneyear` (24 §3.4, I-47): made in App Store
  Connect, not submitted, and not in the code.
- **Other people's content, 1.2.** Report, Block and Contact are in the app.
  Apple also asks for "a method for filtering objectionable material from
  being posted", and the app has none: posts are records in people's own
  accounts, and what we can filter is what our index shows.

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
