# Updates

The news about the app (D-68, plan Phase 42, spec §6 "Updates" and §10.80):
new features and changes, written in the app, read at `/updates`, and in
everyone's Notifications. This page says what it is made of, how to set it
up, how to write one, and what nobody has seen working yet.

## What it is made of

Two kinds of record, both [standard.site](https://standard.site)'s, unchanged,
in the repo of the app's own account, `ethogram.app`. Nothing of ours stores
an update: no table, no lexicon of ours, no server in between.

| What | Record | Key |
|---|---|---|
| The publication | `site.standard.publication`, its `url` `https://ethogram.app/updates` | `NEWS_PUBLICATION_RKEY` (`3n64nzjig2246`), fixed, so updates can name it before it is read |
| An update | `site.standard.document`: `site` is the publication, `path` is `/<its key>`, the text is Markdown (`at.markpub.markdown`) with the same words plain in `textContent` | a TID |

An update signed by a person names them in `contributors`; one signed by the
app names nobody. Both are saved in the app's account all the same.

The constants are `src/constants/news.js`. A copy of each lexicon is in
`scripts/fixtures/standard/`, which `check-news` holds every record the app
builds to. In the code this is "news", since an "update" there is a new build
of the app.

All of it is public, and any app that reads standard.site documents can show
it. A document the same account publishes somewhere else, under another
publication, is not an update here.

## Setting it up (the owner's, not done yet)

1. **Deploy the backend**, then the web app. The backend's client metadata
   has to declare the two scopes (`backend/lib/scopes.js`'
   `INTEGRATIONS.standard`) before an account can be asked for them, and a
   host keeps that metadata for about ten minutes.
2. **Sign in as `@ethogram.app`** and open Settings → **Updates**.
3. Press **Set up updates**. The account's server asks first whether
   Ethogram may write these records (**Continue**); it comes back to the same
   page. Press Set up updates again if it isn't done. That writes the
   publication, with the app's icon.
4. To write under your own name, sign in to your own account on the same
   device too (Settings → Accounts → Add an account).

Nothing else is needed: no environment variable, no SQL, no list of who may
write.

## Who may write one

Whoever has `@ethogram.app` signed in on the device they are using, from that
account or from any other one signed in there. The app writes with that
account's own sign-in, so there is no list to keep, and taking someone off is
signing that account out on their device.

What that means: an account that is a moderator, or has full access, can't
write an update by that alone, and someone given the app's account can do
everything else with it too.

## Writing one

- **Write an update** is on `/updates`, and under Updates in Settings.
- **From** says who signs it: the app, or you. It is there only where both
  are signed in on the device, and starts as the account in use.
- The text is Markdown: headings, bold, italics, links, lists, quotes, code
  and rules. Write | Preview shows it as it will read. A picture in the
  text reads as a link to it, and HTML as it was typed. A link to a page of the app opens inside it.
- **Picture** is one, over the text, and the picture of the link's card in
  apps that show documents. It can't carry a description, so say in the text
  what it shows.
- What you write is kept on the device until it is published or discarded;
  the picture isn't.
- **Publish** makes it public at once. There is no draft on the server and no
  schedule. A document dated in the future by another tool shows here when
  its time comes.
- Afterwards the toast offers **Share to Bluesky**, and the update's own page
  has Share, Edit and Delete. An edit says "Edited" beside the date and
  notifies nobody. Deleting one takes it out of everyone's notifications.

## How people see it

- **`/updates`**, from Settings, the landing's foot and Search and commands.
  It is public signed out, and so is each update.
- **Notifications**, as "Ethogram posted an update" with its title, counted in
  the unread dot. Each device works it out by itself: it reads the newest ten
  updates from the account's host a few seconds after a launch, once an hour
  at most, and shows the ones from after the account finished first run. The
  app's own account gets none, and nobody gets one they signed.
- **No push and no email.** Someone who doesn't open the app hears nothing.
  The newsletter is a separate thing, sent by hand (`docs/EMAIL.md`).
- **Not in the iOS app** (iOS spec 00, I-171).

## How another app checks it is ours

standard.site asks the address to vouch for the records, and the records for
the address. Three things here do:

- `https://ethogram.app/.well-known/site.standard.publication/updates`
  answers the publication's AT-URI as plain text. It is a file in the web app
  (`public/.well-known/site.standard.publication/updates`), held to the
  constants by `check-news`.
- An update's page carries `<link rel="site.standard.document"
  href="at://…">`, and the list's `<link rel="site.standard.publication" …>`,
  in the tags link readers get (`og/tags.js`, `docs/OG.md`).
- The app is a page drawn in the browser, so those tags are only there for
  whoever isn't one. `vercel.json` sends a request for `/updates…` to
  `api/page.js` when its `User-Agent` is a link reader's, as for every public
  page, and also when it has no `sec-fetch-dest` header, which every current
  browser sends and other programs don't. An old browser that doesn't send it
  gets the same app with the tags in it.

## Not seen yet

- **No real record has been written.** Everything was run over a fake host
  (`check-news`, the harness's `--news`).
- **No real host has been asked** for permission to write these two
  collections.
- **The tags' `rel` names** are from other people's write-ups and search
  results; standard.site itself couldn't be opened while this was built.
- **The well-known file and the header rule on Vercel.** After the deploy,
  both can be looked at with `curl`:

  ```
  curl -i https://ethogram.app/.well-known/site.standard.publication/updates
  curl -s https://ethogram.app/updates | grep site.standard
  ```

- **Nobody else's app** has been seen showing one.

## Changing something

- **Another account** (a staging deployment): `VITE_NEWS_OWNER_DID` at build.
  The well-known file names the real one, so such a deployment isn't vouched
  for.
- **The publication's name or description**: edit the record with any tool.
  Set up updates is only offered while there is none, and keeps what it finds.
- **Its key or its address**: the constants, the well-known file and every
  update's `site` and `path` go together. Don't, once there are updates.

Check: `node scripts/check-news.mjs`. Preview: `--news [mode]`
(`scripts/preview/README.md`).
