import { useEffect } from 'react'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import { useSpaces, ensurePersonalSpace, refreshSpaces, loadSpaceLabel } from '../state/spaceStore.js'
import { useTrackers } from '../state/trackerStore.js'
import { openSpaceMembers, openCreateGroup } from '../state/uiStore.js'
import { SPACE_COPY } from '../constants/spaces.js'
import { shortSpaceLabel } from '../utils/spaceUri.js'

// PRIVATE SPACES (atproto Spaces / permissioned data) — a section of App
// settings, MULTITRACK §G ("App settings").
//
// The section is always present, because "can I keep things off the public
// network?" is a question worth answering even when the answer is "not yet on
// your host". What changes is which answer it gives.
//
// The honesty rule matters more here than anywhere else in the app: a space is
// an access perimeter, not encryption. Every string below is SPACE_COPY or has
// to stay true of a system where the PDS and any app the user signs in to read
// the data in clear. The word "encrypted" never appears.
export default function SpacesSection() {
  const { status, supported, reason, personal, groups, labelsBySpace, busy } = useSpaces()
  const { trackers } = useTrackers()

  // Groups you were invited to are named by a descriptor record in someone
  // else's repo, so the name costs a read. Fetch the missing ones once.
  useEffect(() => {
    if (!supported) return
    for (const g of groups) {
      if (labelsBySpace[g.uri] === undefined) loadSpaceLabel(g.uri)
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [supported, groups.map((g) => g.uri).join(',')])

  // Only the tracks in THIS space: a group's tracks are in a space too, and
  // counting them here would overstate what the private one holds.
  const privateCount = personal ? trackers.filter((t) => t.space === personal).length : 0

  if (status === 'checking') {
    return (
      <Section label="Private spaces">
        <p className="mt-copy mt-dim">Checking whether your PDS serves spaces…</p>
      </Section>
    )
  }

  if (!supported) {
    return (
      <Section label="Private spaces">
        <p className="mt-copy mt-dim">
          {reason === 'backend'
            ? 'Spaces aren’t switched on for this deployment yet. Everything works on the public network in the meantime.'
            : SPACE_COPY.unsupported}
        </p>
        <Group>
          {/* The value column is one line wide: a sentence put there ellipses,
              and a sentence nobody gets to finish is worse than no sentence.
              The reason is the paragraph above; the row is the verb. */}
          <Row
            k="Check again"
            v="Ask your host again"
            t="›"
            onClick={() => refreshSpaces({ force: true })}
            ariaLabel="Check again whether your PDS serves spaces"
          />
        </Group>
      </Section>
    )
  }

  return (
    <>
      {/* "ALPHA" is the section's note — a caps word, not a coloured badge
          (§J: there is no accent, and a pill is not a thing in this app). */}
      <Section label="Private spaces" note="ALPHA">
        <p className="mt-copy mt-dim">
          A space keeps tracks off the public firehose: instead of your public repo they go to a permissioned repo,
          which your PDS only hands to people you’ve let in. {SPACE_COPY.notEncrypted}
        </p>

        <Group>
          <Row
            k="Your private space"
            v={
              personal
                ? privateCount > 0
                  ? `${privateCount} track${privateCount === 1 ? '' : 's'} saved here`
                  : 'Ready — choose it when you make a track'
                : 'Not created yet. New tracks go to the public network.'
            }
            t={personal ? 'On' : 'Create it ›'}
            onClick={personal ? undefined : ensurePersonalSpace}
            disabled={busy || !!personal}
            ariaLabel={personal ? 'Your private space is ready' : 'Create your private space'}
          />
        </Group>

        <div className="mt-note">{SPACE_COPY.alpha}</div>
      </Section>

      <Section
        label="Groups"
        action={
          <Btn variant="text" size="s" onClick={openCreateGroup}>
            New group
          </Btn>
        }
      >
        {groups.length === 0 ? (
          <p className="mt-copy mt-dim">
            A group is a space several people share. Tracks and leagues inside one are readable by its members and
            nobody else — not the feed, and not this app’s own AppView, which can’t index permissioned data at all.
          </p>
        ) : (
          <Group as="ul">
            {groups.map((g) => (
              <li key={g.uri}>
                <Row
                  k={g.mine ? 'You run this' : 'Member'}
                  v={labelsBySpace[g.uri] || shortSpaceLabel(g.uri)}
                  t="›"
                  onClick={() => openSpaceMembers(g.uri)}
                  ariaLabel={`Members of ${labelsBySpace[g.uri] || shortSpaceLabel(g.uri)}`}
                />
              </li>
            ))}
          </Group>
        )}
      </Section>
    </>
  )
}
