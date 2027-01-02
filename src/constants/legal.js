// The words of the three public pages: Privacy (/privacy), Terms (/terms) and
// Contact (/contact), drawn by screens/legal/LegalPage.jsx. Reachable signed
// out (app/nav.js#publicPageOf: 'legal'), linked from the landing's foot,
// Settings' About section, and the OAuth client metadata's policy_uri and
// tos_uri (backend/lib/config.js), which an account's host may show at
// sign-in.
//
// Written from what the code stores and sends (README "Privacy", sql/,
// backend/api/), and reviewed by the owner before launch. A change to what
// the app keeps, where it sends data or which services it uses should be
// carried here, and POLICY_DATE moved on.
//
// The blocks: ['h', heading], ['p', paragraph] and ['ul', [items]]. In the
// text, {app} is the app's name (constants/app.js#APP_NAME), **…** is bold, [[words|/path]] a link inside the app, and an
// email address becomes a mailto: link.

// The date the pages take effect, printed at the top of Privacy and Terms:
// the day they went live. Move it on with every change to their words.
export const POLICY_DATE = 'January 6, 2027'

// Which terms an account is asked to accept (D-40): the app asks once, and
// the server keeps the version and POLICY_DATE with the acceptance
// (sql/034). Raise it only for a change people must agree to again (what
// they owe or give up, a new use of their data): everyone is then asked at
// their next launch. A rewording, or a change the pages only need to say,
// moves POLICY_DATE alone.
export const TERMS_VERSION = 1

export { CONTACT_EMAIL } from './app.js'

export const PRIVACY_PATH = '/privacy'
export const TERMS_PATH = '/terms'
export const CONTACT_PATH = '/contact'

export const PRIVACY = [
  ['h', 'The short version'],
  ['ul', [
    'What you track is saved as records in your own Atmosphere account, on the open network Bluesky runs on. You choose who can see each tracker.',
    '**Public** and **Off your profile** trackers are public records: anyone can read them, and other apps can copy them. “Off your profile” only keeps a tracker out of this app’s feeds and off your profile. It does not make it secret.',
    '**A private space** keeps a tracker, a check-in or a board off the public network. Only the people in the space can ask for it. You can keep single columns and workout routes there too. It isn’t encrypted: your account host, and any app you sign in to, can still read it. Private spaces are new, and not every account host offers them yet.',
    'Some records are always public, whatever you choose for your trackers: your profile, follows, likes and blocks, and the books and films you add. Check-ins, boards and settings are public too, unless they’re in your private space.',
    'Workout routes are off unless you turn them on, and a public route stays public.',
    'We keep our own copy of public records, including “Off your profile” trackers and their entries, so we can show feeds, friends, challenges and levels, and see how much {app} is used. Nothing you keep in a private space is in that copy.',
    'Besides that copy, our server keeps only what it needs to sign you in, reach you and run a few features: sign-in details, when you accepted the terms, the first and last day you opened {app}, the email address on your account if your account host gives it to us, reports you send, reminder times if you turn reminders on, and supporter status if you choose to pay, are given it or earn it by inviting friends (and, in the iOS app, a random ID that links App Store purchases to your account).',
    'We email you our newsletter or notifications only if you turn them on, and you can turn them off at any time.',
    'A group started in {app} is kept on a group host we run: the group’s own account, who is in it and who has asked to join. What members put in a group stays in their own accounts.',
    'On iPhone and iPad, Apple Health is optional. What the app reads from it stays on your device unless you choose to copy a tracker’s figures into your account.',
    'We don’t sell your data, show ads or use advertising trackers. In a browser, we count visits without cookies: the kind of page that was opened, never whose it is or who you are.',
  ]],
  ['h', 'Who we are'],
  ['p', '{app} is run by atpotato, LLC (“we” or “us”), a Delaware limited liability company based in the United States. You can reach us at contact@atpota.to, or by mail at 8595 Pelham Road, Suite 400 #747, Greenville, SC 29615, USA.'],
  ['h', 'What you save in your account'],
  ['p', '{app} is an app in the Atmosphere, the open network behind Bluesky, which runs on the AT Protocol. You sign in with an Atmosphere account you already have with a provider such as Bluesky (your “account host”). Everything you make in {app} is saved as records in that account: your trackers, entries and notes, check-ins and what you skipped, goals and when you reached them, challenges, groups, comments, likes, follows, blocks, invites, your profile and your preferences.'],
  ['p', 'You choose who can see each tracker: Public, Off your profile or A private space. The first two are both public records, and private spaces have their own section below. New trackers start as Public unless you change that in Settings. Some records are always public, whatever you choose for your trackers: your profile, follows, likes, blocks and the invites you accept. Check-ins, boards and settings are public too, unless they’re in your private space.'],
  ['ul', [
    '**Public:** anyone can read a public tracker and its entries without signing in, and they’re broadcast across the network as soon as they’re saved. We keep a copy (see What our server keeps). Other apps and services can copy them too, and we can’t control those copies.',
    '**Off your profile:** a tracker set this way stays out of {app}’s feeds and off your profile, but it’s still a public record that anyone reading your account’s data can see. Please don’t use it for anything you’d want kept secret.',
    '**Deleting:** you can delete a tracker, an entry, or your {app} data as a whole (Settings, under [[Delete account|/settings/delete-account]]). Copies other services already made may remain.',
    '**Your account host’s policy:** your account host’s own privacy policy covers how it stores your account.',
    '**Books and films:** a Books tracker saves the books you add as Bookhive records, and a Films tracker saves the films you log, your stars and reviews as Popfeed records, in your account, where those apps read them. They’re public whatever the tracker’s own setting, and deleting the tracker leaves them there: remove a book or a film in {app} or in those apps.',
    '**Feedback:** what you send to the feedback board, your votes and your replies there are saved in your account as public records, in a format other apps share (userinput.app’s). Anyone can read them, here and in other apps, with your name beside them. {app} keeps no copy on our server. You can delete a piece of feedback or a reply of yours from its page; deleting your {app} data leaves them.',
    '**Suggestions from your other apps:** a tracker can count records another app keeps in your account, such as songs you played, books you finished or links you saved. When you set {app} up in a browser, or make a tracker there that counts from another app, the app looks at which kinds of records your account holds and reads the most recent of a few of them, so it can suggest trackers. These are public records already. The app asks your account host for them, in part through our server, and we keep none of what comes back. Nothing is made until you pick a suggestion.',
  ]],
  ['h', 'Keeping data out of public view'],
  ['p', 'You can keep some data off the public network by putting it in your personal private space, or in a private space you share with people you choose. Private spaces are new, so this works only if your account host offers them. Only a space’s members can read what’s in it, and none of it goes into our index of public records. **It isn’t encrypted.** Your account host, each member’s account host, and any app a member signs in to can read it. To show you a shared space, or a photo in any space, our server reads it from the account host on your behalf, and it doesn’t keep a copy.'],
  ['ul', [
    '**Trackers:** a whole tracker can live in a private space, with its entries and their photos.',
    '**Check-ins:** a check-in can be kept in your personal private space, with when you did it and what you skipped. It can ask about trackers there; a public one can’t.',
    '**Columns:** on a form or workout tracker, each column can be Public, Off your profile or A private space. A private column’s values are saved in a separate record in your personal space, and the public entry leaves them out. Off your profile values stay in the public record but are kept out of feeds, profiles, posts and share images.',
    '**Totals and goals:** anything worked out from a private column is kept just as private.',
    '**Areas:** if an Area includes trackers from your private space, that list is kept in your private space, not in the public Area.',
    '**Boards:** once you have a private space, new boards are kept there, and a public board moves there when you add a chart of a private tracker. Copies other services made of it while it was public may remain.',
    '**Settings:** the web app keeps your settings, and the times you set for check-ins, in your private space, so your other devices have them, and makes that space for you if you have none. Your units, whether your streak shows on your profile, whether your Bluesky follows and blocks count here, and when you finished setting up stay public.',
  ]],
  ['p', '**Atmosphere Groups.** You can join, start or run a group that has an account of its own, kept by a group host. A group started in {app} since December 31, 2026 is kept by a host we run, at groups.ethogram.app, and this policy covers it (see What our server keeps). Any other group is kept by another host, which has its own privacy policy. A group’s host knows who is in the group, who has asked to join and what they wrote when they asked. What you put in a group’s space stays with your account host, off the public network. The group’s members, its host and any app a member signs in to can read it. A group’s admins can choose to list it publicly so other people can find it.'],
  ['h', 'Location'],
  ['p', 'Workout routes are off unless you turn them on for a tracker. When you do, you choose Public or A private space.'],
  ['ul', [
    '**Public:** a simplified line of the route is saved with the entry, with the first and last 500 metres cut off so it doesn’t show where you started and finished. **A public route is public for good once saved.** You can delete it from your account, but copies others already made may remain. Public routes show in feeds, on friends’ cards and in share images, and our index of public records includes them.',
    '**A private space:** the route is saved only in your personal space and never reaches our index.',
    '**Importing files:** when you import a GPX or FIT file, the app reads it on your device. The full track is never uploaded or kept.',
  ]],
  ['h', 'Health and fitness figures'],
  ['p', 'Workout trackers can record heart rate, calories, cadence and similar figures, and you can track anything else you like, such as sleep or mood. These are saved like any other entry, so they’re public unless you put them in a private column or a private space. When a tracker’s name or unit suggests it’s about your health, {app} asks who can see it before making it. It goes by English words like “sleep” or “blood pressure”, so it will miss some. We use them only to run {app}, such as showing them to you and to people who can see them, and we never sell them.'],
  ['h', 'Apple Health'],
  ['p', 'On iPhone and iPad, a tracker can fill in from Apple Health, and can save what you log in it to Apple Health. Apple Health asks you first, type by type, and only you can change what it allows, in your device’s settings or in the Health app.'],
  ['ul', [
    '**What it reads:** only the types you link to a tracker, such as steps, sleep, weight, water or your workouts, and only to fill that tracker in.',
    '**On your device by default:** what the app reads from Apple Health is shown on that device and isn’t sent to us or to your account. That a tracker uses Apple Health, and for which type, is saved in the tracker’s record, so it’s public unless the tracker is in a private space.',
    '**Copying, only if you choose:** for each tracker, you can choose to copy its figures from Apple Health into your account. Copied figures are entries like any other: public records kept off your profile and the feeds, or kept in a private space where the tracker, a column or its routes are. When a day’s figure or a session changes or is deleted in Apple Health, the app changes or deletes its copy by itself, though an older copy, or one you corrected or wrote a note on, may stay. A copied workout stays as it was copied until you delete it in the app, even if you delete it in Apple Health. Our index of public records includes the public ones, challenges you join can count them, and anyone who opens the tracker can see figures worked out from them, such as this week’s distance.',
    '**Always on your device:** what the app reads from Apple Health about reproductive health, state of mind, heart and blood pressure, alcohol, and your heart rate during workouts is never copied into your account or sent to us, and which tracker shows it is kept on the device too, except for heart rate during workouts, since a workout tracker’s record lists its columns. The tracker itself is still a record in your account, so its name and how it’s set up are public unless it’s in a private space. The same kinds of figures, typed in by you or brought in from a workout file, are saved like any other entry.',
    '**Workout routes:** the app reads a workout’s route only if you turn routes on for that tracker, and copies it only as you chose there: a simplified line that is public for good once saved, or kept in your private space. The full track is never uploaded or kept.',
    '**Saving to Apple Health:** if you turn it on for a tracker, what you log there is saved to Apple Health. If the tracker also fills in from Apple Health, a figure you log may be kept there instead of in your account, and where other apps already hold part of a day’s total, the app saves only the rest. It never saves back a figure it read from Apple Health. Figures kept only in Apple Health aren’t in your account or in the data you download. Each one the app saves there carries the address of its tracker, which includes your account’s ID, so another app you let read that type can see it.',
    '**What we never do:** use Apple Health data for ads, marketing or data mining, sell it, or keep it in iCloud.',
    '**Stopping:** stop a tracker in its settings, or stop everything in the app’s Settings under Apple Health, on each device that uses it. You choose whether copied entries are kept or deleted (a workout only on the device that copied it), and apps that already read them may keep a copy. To take away Apple Health’s permission, use Settings › Privacy & Security › Health on your device.',
  ]],
  ['h', 'What our server keeps'],
  ['ul', [
    '**Sign-in:** your account ID, the access tokens your account host gives us so we can save records on your behalf, and a session token for your browser that runs out after 30 days. Sign-in steps in progress are deleted within about a day. If you help run an Atmosphere Group, we keep the access tokens its host gives us for that too. Signing out deletes your sessions.',
    '**Accepting the terms:** when you accept the [[terms|/terms]] and this policy in the app, we keep your account ID, which version you accepted and its date, when you accepted it, and which app you were using. That’s how we know not to ask again until an important change.',
    '**Email address:** when you sign in, {app} asks your account host for the email address on your account, and your account host shows that request on its sign-in screen. If it gives us the address, we keep it with your account ID, along with whether your account host says it’s confirmed, so we can write to you about your account and {app}: a problem with your account, a security matter, or an important change to the service, the terms or this policy. We don’t show it to anyone, put it in your account’s records, keep it on your device or sell it. We update it each time you sign in, and remove it if your account no longer has one. To change it, change it with your account host.',
    '**Newsletter and email notifications:** both are off until you turn them on, in Settings or, for the newsletter, when you accept the terms. If you turn on the newsletter, we send you tips and news about {app} now and then. If you turn on email notifications, we send you at most one email a day listing the notifications you’d otherwise see only in the app, such as follows, likes, replies and challenge invites. We send either one only if your account host says your address is confirmed. We keep each choice and when you made it, and how far we’ve got in emailing your notifications. You can turn either off in Settings at any time, or with the unsubscribe link in every one of these emails.',
    '**Groups we host:** for a group kept at groups.ethogram.app, we keep the group’s own account: its name, address, picture, description, rules and roles, and its public listing if its admins list it. We keep who is in it and their roles, invites, and requests to join with what was written in them. For its moderators, we keep reports sent to the group and what was done about them, including who was removed and by whom. When you sign in to the group host, or let an app act for a group you help run, the host keeps that sign-in until you sign out there, or until it has gone unused for up to 90 days. We also keep which account started each group there, and when, because there’s a limit to how many one account can have; deleting your {app} data deletes that. {app}’s moderators and admins can see a list of the groups kept there, so they can look after the host: each group’s address, its name and picture if it lets anyone see them, the day it came to the host, whether it’s running, and how many people are in it. That list never says who is in a group, who runs it or what they share there. Leaving a group takes you off its member list. The people who run a group can delete it, which deletes what the host keeps for it. All of this covers people who use that host from another app, too.',
    '**Access to other apps’ data:** signing in also lets {app} save Bookhive and Popfeed records in your account, which it does only when you add a book or a film. The first time you send feedback, vote or reply on the feedback board, your account host asks whether {app} may save those records too. If you allow {app} to work with another app’s records in your account, we remember which kinds of records you allowed, so a later sign-in asks for them again. The kinds of records are listed publicly in the app’s sign-in details; who allowed them is not.',
    '**Reports:** when you report an account or a post, we keep your account ID, what you reported, the reason you picked and any details you wrote. Only the people who moderate {app} see reports, and the person you report isn’t told who reported them. We keep a report as long as we need it to review and act on it. Deleting your {app} data deletes the reports you sent, but not those others sent about you.',
    '**What moderators do:** when a moderator hides a post, keeps an account off {app}’s feeds or stops showing an account, we keep which account or post it was, what was done, which moderator did it and when, and how many reports it answered. Only the people who moderate {app} see this, and it isn’t published anywhere. For now we don’t tell the account it happened to. Deleting your {app} data deletes what we kept about anything a moderator has since undone. What still stands (a post still hidden, your account still kept off our feeds or not shown) we keep as one mark each, with your account’s ID and a hidden post’s address, after you delete your data, so that deleting and coming back doesn’t undo it.',
    '**Reminders:** if you turn on reminders for a check-in, we keep that device’s push address and keys, and that check-in’s times or random window and time zone, so we know when to remind you. Before we remind you, we read that check-in from your account host, from your private space if you keep it there, and we don’t keep a copy. The times and the address are deleted when you turn the reminder off, when you sign out, or when your browser’s push service tells us the device is gone. With reminders on, we may also ask your account host to tell us when a group invites you, so we can notify you; that ends when you sign out. On iPhone and iPad, the app makes its reminders on the device itself, and sends us nothing about them.',
    '**Supporters:** if you choose to support {app}, Stripe, Apple’s App Store or Patreon handles the payment, and we never see your card or your Apple Account. We keep your account ID, your plan, whether your support is active, when it renews or ends, and the payment service’s IDs for it: Stripe’s customer and subscription IDs, the App Store’s transaction ID and whether it was a test purchase, or your Patreon member ID, which we record by hand when you support {app} on Patreon and ask for the supporter badge. For the App Store, the iOS app asks us for a random ID for your account (when you open its support options, or when it finds an App Store subscription on your device), so we can match Apple’s updates to your account, and we keep a log of those updates. Supporter records from before December 2026 also keep your handle. Being a supporter shows as a public badge, but not your plan or how you pay.',
    '**Full access without paying:** a membership in Anisota, our other app, comes with everything {app}’s supporters have. To give you that, our server looks up whether your account has an Anisota membership, which one, and when it last changed, and keeps no copy of its own. We can also give an account full access ourselves: then we keep its account ID, what it was given and when, and those who help run {app} can see that list. Either way, once you’ve used {app} the same public badge shows, but not how you came by it.',
    '**Inviting friends:** an invite link carries your handle, and whoever opens it sees your name and picture. If they join and say you invited them, that is a public record in their account. Bringing friends can earn you time as a supporter. To work that out, our server looks at when each of them accepted the terms, whether they’ve made a tracker, and on how many days they logged by hand, from the index of public records below. We keep who has counted for whom and when, and what it earned you. You can see who joined through your link and whether they count yet.',
    '**Index of public records:** to show feeds, friends, challenges, levels and notifications, we keep a copy of the public {app} records published on the network, including ones set to “Off your profile”, and when each one first reached us. Those stay out of feeds and off your profile, but they count toward your level and toward challenges you join. Nothing kept in a private space is in the index. When a record is deleted from an account, or the account itself is deleted, deactivated, suspended or taken down, we remove our copy once the network tells us, or within about six weeks if your account host stops answering us and the network has nothing new from your account.',
    '**Bluesky follows and blocks:** if you choose to count who you follow and block on Bluesky in {app} too, we keep a copy of those lists while the setting is on. They’re already public in your account, and they include people who don’t use {app}. Anyone here you follow is told that you do. Turning the setting off, or deleting your {app} data, deletes the copy.',
    '**How many people use {app}:** we keep the first and the last day your account opened the app, so we can count how many people use it in a day, a week and a month. The counts hold no account IDs, and we don’t keep which days you opened it. From the index of public records we also count what’s logged, and the people who run {app} can see which accounts logged the most in a day, a week or a month. Only they see any of this.',
    '**Server logs:** our hosting provider keeps standard request logs (such as IP addresses and times) to run and secure the service, and our own logs may include your account ID. The group host keeps its own logs of requests for up to 30 days, which may include account IDs.',
  ]],
  ['h', 'On your device'],
  ['p', 'The app keeps a copy of your data, your session token and changes waiting to sync in your browser’s storage, so it opens quickly and works offline. It also remembers whether you support {app}. Signing out removes the session token. Deleting your {app} data clears that account from the device you do it on, and from your other devices the next time they connect while signed in. On a device you’ve signed out of, forget the account in Accounts. Clearing your browser’s data for {app} removes the rest.'],
  ['p', '**Accounts on this device.** The browser also lists the accounts you’ve signed in with on it (each one’s handle, name and picture, all public, and when it was last used there), so you can switch between them or sign back in with one press. An account you sign out of stays listed until you forget it in Accounts.'],
  ['p', '**Pictures.** In a browser, the app also keeps public pictures it has shown there, such as photos, covers and profile pictures, for up to 30 days, so they open quickly and offline. They’re cleared when an account on that browser signs out, is forgotten or is deleted. A picture its owner has since deleted can stay on a device that showed it until then.'],
  ['p', '**Check-in times are never public.** In a browser, the clock times and any random window are kept on your device and in your private space, if your account host offers them. In the iPhone and iPad app they stay on the device, and in any backup of it. We keep them only if you turn on reminders in a browser (see What our server keeps). “Later” always stays on your device.'],
  ['p', '**On iPhone and iPad,** the app keeps all this in its own storage on the device, and a session token for each account in the device’s Keychain. Signing out removes that account’s token and the device’s copy of its data, except changes that haven’t synced yet and a few small notes, such as which milestones were posted to Bluesky. The account stays listed until you forget it in Accounts. Deleting the app removes what’s left, but the device may keep a session token in its Keychain, so sign out first.'],
  ['p', 'What the app reads from Apple Health is kept on that device alone, never in iCloud or a device backup, unless you copy it into your account. Signing out removes it for that account, except copies waiting to sync and, while another account on the device uses Apple Health, a list of what was saved there, without the figures.'],
  ['p', 'The names and descriptions of your trackers, and the names of your check-ins, areas and challenges, are given to the device’s own search, Siri and Shortcuts, so you can find them there. So that the device can suggest what you do often, it’s also told what you log by hand in the app: which tracker, the amount for a number tracker, and a timer’s category, but not a note’s words or a workout’s figures. This includes trackers in a private space. When you ask Siri or run a shortcut, it’s given what you asked for, such as a streak, today’s progress, a challenge’s standing or a file of your data. The tracker or check-in you have open can be offered to your other Apple devices, so you can carry on there. Suggestions by Apple Intelligence are worked out on the device, and what they read isn’t sent to us or to Apple’s servers.'],
  ['p', 'A backup you make of the device, to iCloud or a computer, holds the app’s settings and a few small things kept with them, such as your check-in times, the names of your private spaces, the accounts listed here, a timer that’s running, a note you’ve just posted on a challenge and a report you haven’t sent. If it includes your Keychain, it also holds your session tokens. It doesn’t hold your entries, or anything read from Apple Health.'],
  ['h', 'Services we rely on'],
  ['ul', [
    '**Your account host** (for example Bluesky) stores your records. The app reads your own public records straight from it, which means it can see your IP address when it does.',
    '**Vercel** hosts the app and our server. In a browser, it also counts visits for us with Vercel Web Analytics, which sets no cookies. For each page you open, it’s told the kind of page, such as “a profile” or “Settings”, and never the page’s address, so not whose profile or which tracker. It also learns the site you came from, roughly where you are (worked out from your IP address) and your kind of device and browser. We don’t give it your account ID. To tell one visitor from another, it uses a code worked out from the request that lasts a day at most, so it can’t follow you from day to day or to other sites. The iPhone and iPad app counts nothing.',
    '**Supabase** hosts our database, including our index of public records.',
    '**DigitalOcean** hosts our group host, with daily backups, and the server that keeps our index of public records up to date.',
    '**Stripe** handles payments, only if you support {app}.',
    '**Apple’s App Store** handles payments made in the iOS app, only if you support {app} there.',
    '**Patreon** handles payments if you support {app} there.',
    '**Resend** sends our emails. When we email you, it gets your address and the email’s contents, and keeps a record of the email for a limited time.',
    '**Apple Health** on your iPhone or iPad, only if you link a tracker to it (see Apple Health). Apple’s privacy policy covers what it keeps.',
    '**Your browser’s push service** (Google, Apple or Mozilla, depending on your browser) delivers reminders, only if you turn them on. The message is encrypted for your browser.',
    '**Group hosts:** if you join, start or run an Atmosphere Group, our server passes what you do there to that group’s host. For a group at groups.ethogram.app, that host is ours.',
    '**typeahead.waow.tech,** a community-run search of Atmosphere accounts: when you look for someone by name or handle, or type your handle to sign in, the words you type go to it, and to Bluesky’s search when it finds nobody or doesn’t answer, which means they can see your IP address when it does.',
    '**Bluesky’s public services, the PLC directory and Google Public DNS:** the app looks up profiles and checks handles through these, and loads from Bluesky’s the profile pictures and, where Bluesky hosts the account, small copies of the covers of its books and films, which means they can see your IP address when it does.',
    '**Bluesky posts:** when you share something to Bluesky, it becomes a public Bluesky post in your account. If you take a post to another Bluesky app to write it there, that app gets its words. Nothing is sent to any of those apps until you open one.',
    '**Microcosm:** the feedback board is put together from public records in many accounts. To find them, the app asks two public services run by microcosm.blue, an index of which records link to which (Constellation) and a cache of records (Slingshot), which means they can see your IP address when you open the board. They are told the board’s address and the pieces of feedback on it, and nothing about you. If you make a tracker that counts other people’s records that name you, such as new Bluesky followers or mentions, the app asks Constellation which records those are, each time it opens and when you set the tracker up. It is told which account is yours and the kind of record, and can see your IP address. Without such a tracker it is never asked about you. What it answers is public already, and the app keeps only the count for each day, as entries in your account.',
    '**Updates about {app} and community challenges:** the news about the app, and the challenges {app} hosts for everyone, are kept in {app}’s own account. The app reads them straight from that account’s host (pds.atpota.to), which means that host can see your IP address when the app looks for something new. It’s told nothing about you. Joining one of those challenges is public, as joining any public challenge is.',
    '**Bookhive and Wikidata:** when you look for a book or a film, the words you type go to Bookhive’s or Wikidata’s search, and a book’s cover is loaded from where Bookhive keeps it (such as Goodreads’ image servers), which means they can see your IP address when it does.',
  ]],
  ['h', 'Your choices'],
  ['ul', [
    'Delete any tracker or entry in the app, or delete records with your account host.',
    'Delete your {app} data in Settings, under [[Delete account|/settings/delete-account]]: your records, what our server keeps under your account, and the copy on your device. The same page opens your account host’s own, where you can delete the whole account.',
    'Leave an Atmosphere Group on its page. Deleting your {app} data doesn’t take you out of a group or delete a group you started, so leave or delete it first.',
    'Sign out to delete your sign-in sessions and reminder subscriptions from our server.',
    'Turn reminders off for a check-in at any time.',
    'Turn the newsletter and email notifications on or off in Settings, or with the unsubscribe link in those emails. To have us stop keeping your address at all, ask through the [[Contact page|/contact]]: we delete it and don’t keep it again.',
    'Manage or cancel support from Settings, or, for support through the App Store, in your Apple Account’s subscription settings, and for support on Patreon, on Patreon.',
    'Ask us what we hold about you, or to delete any one thing we keep, through the [[Contact page|/contact]].',
  ]],
  ['h', 'How long we keep data'],
  ['ul', [
    '**Your records:** they stay in your account until you delete them. We never remove records from your account on our own, except entries a tracker filled in by itself, from Apple Health or another app’s records, which the app may change or delete when what they came from does, and anything left in your private space from a tracker or area you deleted.',
    '**Our index of public records:** we keep a copy only while the original exists. When you delete a record or your account, we remove our copy once the network tells us.',
    '**Sign-in sessions:** until you sign out, or 30 days for a session token. When you delete your {app} data we take your account ID off them, and keep a mark that they ended for a year, so your other devices can clear themselves.',
    '**That you accepted the terms:** until you delete your {app} data. Signing out doesn’t remove it.',
    '**The first and last day you opened {app}:** until you delete your {app} data. The counts they went into stay, and don’t say who was in them.',
    '**Reminders:** until you turn them off or sign out.',
    '**Email address and email choices:** until you ask us to delete them, delete your {app} data, or your account no longer has an address. Signing out doesn’t remove them.',
    '**Groups we host:** until the people who run a group delete it. Your place in a group goes when you leave it or are removed.',
    '**Supporter records:** we keep them after your support ends, marked as ended, along with the log of updates for App Store support. When you delete your {app} data we take your account ID off them. Stripe, Apple and Patreon keep their own billing records.',
    '**Invited friends:** until the person who invited them deletes their {app} data. If a friend deletes theirs, we keep that they were counted and take off who they were. The time it earned you goes when you delete your {app} data.',
    '**Full access we gave you:** we keep it after it ends, marked as ended, until you delete your {app} data. Your Anisota membership is Anisota’s to keep.',
    '**The App Store random ID:** until you delete your {app} data, whether or not you went on to support {app}, because a purchase made with it later must still find your account.',
    '**Reports:** as long as we need them to review and act on them. Those you sent go when you delete your {app} data.',
    '**Accounts that are gone:** if your account host tells us it no longer has your account, we delete what our server keeps under it, within about two weeks. If the account is deactivated, suspended or taken down, we remove our copy of its public records and its reminders, keep your account ID and check with your host once a day, and delete the rest after 90 days.',
    '**Backups and logs:** copies in backups and server logs expire in the normal course of operations. The group host is backed up daily and its backups are kept for up to three weeks, so a deleted group can stay in one that long.',
  ]],
  ['h', 'Your rights'],
  ['p', 'Depending on where you live, you may have the right to see the personal data we hold about you, correct it, delete it, get a copy of it, or object to or limit how we use it. Since most of your {app} data is in your own account, you can already see, export and delete it with any Atmosphere app or tool. To ask us about anything on our server, email contact@atpota.to. We’ll confirm the request comes from you, usually by checking that you control the account it’s about, and reply within 30 days or sooner if the law requires.'],
  ['p', '**California and other US states:** we don’t sell your personal data, share it for targeted advertising, or use it for profiling, so there’s nothing to opt out of. We won’t treat you differently for using your rights. If we turn down a request, you can appeal by replying to our answer, and if we turn down the appeal, you can contact your state attorney general.'],
  ['p', '**Europe, the UK and Switzerland:** atpotato, LLC is the data controller. We use your data to provide the service you ask for (signing you in, saving and showing your records), for our legitimate interest in running and securing {app}, which includes being able to write to you about your account and counting visits, and to meet legal duties such as tax records. Where we rely on your consent, such as reminders, the newsletter and email notifications, you can withdraw it at any time. We haven’t appointed a representative in the EU or UK, so please contact us directly. You can also complain to your local data protection authority.'],
  ['h', 'Data sent to the United States'],
  ['p', 'We run {app} from the United States, and our service providers may process data in other countries. Where the law requires, we rely on safeguards such as Standard Contractual Clauses. Public records in the Atmosphere are copied across the network worldwide, independent of us.'],
  ['h', 'If there’s a breach'],
  ['p', 'If a breach affects data on our servers, we’ll look into it promptly, contain it, and tell affected people and the authorities as the law requires. We can’t monitor account hosts we don’t run.'],
  ['h', 'Do Not Track'],
  ['p', 'We don’t respond to Do Not Track signals, but we don’t track you across sites or sell your data to advertisers.'],
  ['h', 'Children'],
  ['p', 'You must be 18 or older to use {app}. If you believe someone under 18 is using it, please contact us at contact@atpota.to.'],
  ['h', 'Changes'],
  ['p', 'We’ll update the date at the top when this policy changes, and tell you in the app or by email before a change that affects how we use your data.'],
]

export const TERMS = [
  ['h', 'Agreement'],
  ['p', '{app} is run by atpotato, LLC (“we” or “us”), a Delaware limited liability company. By accepting them in the app, or by using {app}, you agree to these terms and to our [[privacy policy|/privacy]], and you confirm you’re 18 or older. If you don’t agree, please don’t use the app.'],
  ['h', 'The service'],
  ['p', '{app} helps you track habits, goals and other data, and saves what you track in your own Atmosphere account. We may change, add or remove features, and the app may sometimes be unavailable.'],
  ['h', 'Your account'],
  ['p', 'You sign in with an account from another provider, such as Bluesky, so that provider’s terms apply to your account too. You’re responsible for keeping that account secure.'],
  ['h', 'Your content'],
  ['p', 'What you create belongs to you, and it’s saved in your account. You give us permission to read, display, index and process it to run {app}, including keeping a copy of your public records and showing them to other people in the app. What you save is public unless you keep it in a private space, as the [[privacy policy|/privacy]] explains.'],
  ['h', 'Using {app} well'],
  ['p', 'Please don’t:'],
  ['ul', [
    'harass, threaten or impersonate anyone',
    'post spam or misleading content',
    'post anything illegal or that breaks someone else’s rights',
    'try to get into other people’s accounts or data, or interfere with the service, for example by overloading it',
  ]],
  ['h', 'Moderation'],
  ['p', 'Anyone can report an account or post from inside the app. We may hide content or accounts from {app}’s feeds and stop serving an account that breaks these terms. We can’t delete records from your account, because your account host holds them, but we can stop showing them in {app}. A group kept on our group host is different: we can take down a group that breaks these terms.'],
  ['h', 'Supporting {app}'],
  ['p', 'Support is optional, through a monthly or yearly subscription handled by Stripe, or by Apple’s App Store in the iOS app, or through a membership on Patreon, which Patreon bills, cancels and refunds under its own terms. A subscription renews until you cancel, which you can do at any time from Settings, or for the App Store in your Apple Account’s subscription settings, and for Patreon on Patreon. Cancelling stops future charges. Supporters get a public badge, and the limits below don’t apply to them.'],
  ['p', '**Limits without support:** if you don’t support {app}, it may limit how many active trackers and custom boards you can use at once. Support the app in Settings shows what the limits are now, and we may change them. We also limit how many groups you can start on our group host, and how soon; supporters can start more, straight away. If your support ends, the limits on trackers and boards apply again 30 days later, and the groups you started carry on. Whatever is over a limit stays in your account, and you can still see it, export it and delete it in {app}.'],
  ['p', '**Support you earn:** inviting friends can earn you time as a supporter. Invite friends shows what it earns now, and we may change or end that. We can take back time earned with accounts that were made only to earn it.'],
  ['p', '**Refunds:** payments are generally final, and cancelling doesn’t refund the current period. If a problem on our side keeps you from using what you paid for, contact us within 7 days and we’ll look at it case by case. Please contact us before disputing a charge with your bank. For support through the App Store, Apple bills, cancels and refunds under its own terms, so ask Apple for a refund there, and for support on Patreon, ask Patreon. None of this limits refund rights the law gives you.'],
  ['h', 'Not medical advice'],
  ['p', '{app} is a personal tracking tool. Nothing in it is medical, health or professional advice.'],
  ['h', 'Other services'],
  ['p', '{app} works with services we don’t run, such as your account host, Bluesky, Bookhive and Popfeed. We aren’t responsible for them, and their own terms apply.'],
  ['h', 'No guarantees'],
  ['p', '{app} is provided as it is, without warranties. We work to keep your data safe, but your records live in your account, so please keep your own backups of anything important.'],
  ['h', 'Limits on our liability'],
  ['p', 'To the extent the law allows, we aren’t liable for indirect, incidental or consequential losses, including lost data, outages, or problems caused by your account host, Bluesky or other services. Our total liability for any claim is limited to the greater of what you paid us in the 12 months before the claim, or $50. Some places don’t allow these limits, so they may not all apply to you. Nothing here limits liability for fraud, gross negligence or anything else the law doesn’t allow us to limit.'],
  ['h', 'Covering our costs'],
  ['p', 'If someone makes a claim against us because of how you used {app}, content you created, or your breaking these terms or the law, you agree to cover our resulting costs, including reasonable legal fees.'],
  ['h', 'Ending'],
  ['p', 'You can stop using {app} at any time: sign out, or delete your data in Settings under Delete account. Support bought through the App Store or Patreon goes on until you cancel it there. We may suspend or end the service, or your use of it, if you break these terms or if we shut {app} down.'],
  ['h', 'Governing law'],
  ['p', 'These terms are governed by the laws of the State of Delaware, except that the Federal Arbitration Act governs the arbitration section below. Where a court case is allowed, it goes to the state or federal courts in Delaware. Nothing here takes away the consumer protection laws of the place you live.'],
  ['h', 'Settling disputes'],
  ['ul', [
    '**Talk to us first:** before any formal claim, email contact@atpota.to and give us 30 days to try to sort it out.',
    '**Arbitration:** if we can’t, you and we agree to settle the dispute by binding individual arbitration with the American Arbitration Association under its Consumer Arbitration Rules, instead of in court. We pay the fees those rules require us to pay. It can be held by phone or video, or in the county where you live. Either of us can take a qualifying claim to small claims court instead, and either of us can go to court over intellectual property or unauthorized access.',
    '**Opting out:** you can opt out of arbitration by emailing contact@atpota.to within 30 days of first accepting these terms, with your handle. The rest of these terms still apply.',
    '**No class actions:** disputes are handled one person at a time, not as a class or group action.',
  ]],
  ['h', 'Changes'],
  ['p', 'We may update these terms, and we’ll change the date at the top when we do. For an important change, the app asks you to accept the new terms before you carry on. Using {app} after any other change means you accept it.'],
]

export const CONTACT = [
  ['p', 'Questions about {app}, your privacy or these terms? We’d like to hear from you.'],
  ['ul', [
    '**General questions and privacy requests:** contact@atpota.to',
    '**Reporting an account or post:** use Report on that account or post in the app. It reaches the people who moderate {app} directly.',
    '**Privacy requests:** include your handle so we can find your data. We’ll reply within 30 days.',
  ]],
  ['p', '{app} is run by atpotato, LLC, a Delaware limited liability company, at 8595 Pelham Road, Suite 400 #747, Greenville, SC 29615, USA.'],
]
