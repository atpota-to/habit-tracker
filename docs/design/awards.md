# Custom badges, awards and superlatives

Groups and challenges make their own badges (a name, a picture, what it is
for) and hand them to the people in them: "Early bird", "MVP of October",
"Most likely to run in the rain". Status: **proposed**. The lexicons and the
pure trust model are on disk (`lexicons/to.atpota.tracker.{badge,award,
badgeIssuers}.json`, `src/utils/awards.js`, `scripts/check-awards.mjs`); no
store actions, consumer, SQL or screens yet. Open decisions are D-24 to D-29
in `decisions.md`; build steps are plan item P6.20.

The built-in achievement badges (`utils/leveling.js#BADGES`: First Steps, On
Fire and the rest) stay as they are. They are derived from your own records
and are not records themselves. The UI calls those **achievements** and these
**awards** so the two never share a word.

## The shape: Bluesky verification

`app.bsky.graph.verification` is a record the *verifier* writes in their own
repo, naming the subject's DID and snapshotting their handle and display name.
Nobody has to accept it; the reader decides whether to believe it, by keeping
a list of trusted verifiers. Revoking is deleting the record.

Awards work the same way, with one change: the list of trusted issuers belongs
to the **context** (the challenge or group), not to the app.

| Bluesky verification | Here |
| --- | --- |
| verifier writes `verification` in their repo | issuer writes `award` in their repo |
| `subject` = DID | `subject` = DID |
| snapshots `handle`, `displayName` | snapshots the badge's `name` and `image` |
| AppView's trusted-verifier list | the context owner + their `badgeIssuers` record |
| delete to revoke | delete to revoke |

## Three records

**`to.atpota.tracker.badge`**, the definition, in the definer's repo:
`context` (a challenge URI or a group space URI), `name`, `description`,
`kind` (`badge` · `award` · `superlative`, open set), `image` (blob ≤1 MB),
`imageAlt`, `icon` (emoji fallback), `color` (label id), `archivedAt`.

**`to.atpota.tracker.award`**, giving one, in the giver's repo: `badge` (URI),
`context` (denormalized), `subject` (DID), `name` and `image` (snapshots: the
same blob ref as the definition, one repo, no re-upload), `icon`, `citation`
("42 km in the last week"), `period` (a superlative's stretch,
`YYYY-MM-DD/YYYY-MM-DD`).

**`to.atpota.tracker.badgeIssuers`**, the context's trusted issuers, in the
owner's repo: `context`, `issuers` (DIDs, up to 50). One per context; the rkey
is derived from the context URI (`awards.js#issuersRkey`), so saving it
upserts.

Kinds: a **badge** can be held by anyone who earns it, once per person; an
**award** is a one-off honour (same rule, different word on screen); a
**superlative** has one holder per `period`, the newest award in it.

## Trust (`utils/awards.js`)

- The **owner** of a context is the challenge record's author, or the group
  space's authority. The owner is always trusted.
- **Trusted issuers** = the owner + the `issuers` on the *owner's*
  `badgeIssuers` record for that context. A list written by anyone else is
  ignored (`trustedIssuers`).
- A **badge counts** when its author is trusted in its context
  (`badgeCounts`). So a co-organiser the owner lists can design badges too.
- An **award counts** (`awardCounts`) when its giver is trusted, its badge
  counts, both name the same context, the recipient is a **participant or
  member** of it, and it wasn't given after the badge was archived. Refusals
  carry a reason; the page can say "2 not shown" without saying why.
- Editing a badge doesn't rewrite history: an award shows its snapshot, and
  `changed` lets the page say "given as Early bird". Deleting the definition
  retires every award of it (`badge-missing`).

The member rule is the safety rule. Anyone can create a challenge and so be
its owner, so without it a stranger could make a challenge called anything
and "award" someone a cruel superlative that shows on their profile. An award
only shows when the recipient chose to be in the context, the recipient can
hide any award (D-25), blocks drop it both ways, and every award is
reportable through the existing report sheet.

## Privacy and the leak rule

- A **public challenge's** badges and awards are public records, on the
  firehose. The award sheet says so once, as the join sheet does.
- A **group's** badges, awards and issuer list are written **into the group
  space** (`placementFor`). A public record naming a space URI would publish
  the space, so these must never be public. Add `badge`, `award` and
  `badgeIssuers` to the `to.atpota.tracker.group` declaration and
  `SPACE_COLLECTIONS` together when building (that also widens the `space:`
  grant, so existing sessions sign in again). `SPACE_COPY.notEncrypted` sits
  beside every space surface as usual.
- **Pictures in a space**: a blob uploads to the public repo and is served by
  an unauthenticated `getBlob`, so a group badge's picture would be public by
  CID, exactly the "photos on private entries" gap in `docs/SPACES.md`.
  `buildBadgeRecord` drops `image` for a space context; such badges draw their
  emoji until space blobs exist (D-24).

## Where it shows

- **A challenge page and a group page**: an Awards section, each badge with
  its picture, name, kind and holders ("Alex · October"); a trusted issuer
  sees Make a badge and Give.
- **Make a badge** (a flow): picture (upload, downscaled with
  `utils/images.js#uploadBlobImage`; emoji only in a space), name, what it is
  for, kind.
- **Give** (a sheet): pick a badge, pick a member, an optional citation, a
  period for a superlative; the public sentence for a public challenge.
- **Issuers** (owner only, in the challenge or group's settings): the people
  who can make and give badges, picked from members.
- **Someone's profile and You**: the awards they hold from public contexts
  (group awards only to fellow members), each linking to its context; Hide
  on your own.
- **Notifications**: "Jonas gave you Early bird in October 10k" (consumer
  `notify()` for public; a group's arrive when its space is read).

Artboards for these don't exist yet; per the spec they're drawn before
building.

## AppView and consumer

Public contexts only. The consumer indexes `badge` → `trackerapp_badge_records`
and `award` → `trackerapp_award_records` (subject, context, badge promoted),
`badgeIssuers` → `trackerapp_badge_issuer_records`, and derives an `award`
notification for the subject. A view applies the same trust rule as
`awards.js` (the parity contract, like `trackerapp_levels`). Group awards are
read through `/spaces/read` and checked on-device; there is no firehose for
them.

## Not in scope here

- **XP from awards** (D-26): none. Awards are given by people, so they can be
  traded; XP stays derived from your own activity.
- **Votes** for superlatives (D-28): the issuer decides for now.
- **Automatic awards** from a challenge's result (the winner gets "Champion"):
  a natural follow-up once the boards are lit.
