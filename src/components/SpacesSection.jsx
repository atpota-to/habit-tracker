import { useEffect } from 'react'
import Section from './grain/Section.jsx'
import Row, { Group } from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
import Badge from './grain/Badge.jsx'
import { useSpaces, ensurePersonalSpace, refreshSpaces, loadSpaceLabel } from '../state/spaceStore.js'
import { useTrackers } from '../state/trackerStore.js'
import { openSpaceMembers, openCreateGroup } from '../state/uiStore.js'
import { SPACE_COPY } from '../constants/spaces.js'
import { shortSpaceLabel } from '../utils/spaceUri.js'

// PRIVATE SPACES (atproto Spaces / permissioned data).
//
// The section is always present, because "can I keep things off the public
// network?" is a question worth answering even when the answer is "not yet on
// your host". What changes is which answer it gives.
//
// The honesty rule matters more here than anywhere else in the app: a space is
// an access perimeter, not encryption. Every string below has to stay true of a
// system where the PDS and any app the user signs in to read the data in clear.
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

  const privateCount = trackers.filter((t) => t.space).length

  if (status === 'checking') {
    return (
      <Section label="Private spaces">
        <p className="g-lede">Checking whether your PDS supports spaces…</p>
      </Section>
    )
  }

  if (!supported) {
    return (
      <Section label="Private spaces">
        <p className="g-lede">
          {reason === 'backend'
            ? 'Spaces aren’t switched on for this deployment yet. Everything works on the public network in the meantime.'
            : SPACE_COPY.unsupported}
        </p>
        <Group className="g-mt-4">
          <Row
            label="Check again"
            sub="Re-ask your PDS whether it serves spaces"
            onPress={() => refreshSpaces({ force: true })}
          />
        </Group>
      </Section>
    )
  }

  return (
    <>
      <Section label="Private spaces" action={<Badge tone="accent">Alpha</Badge>}>
        <p className="g-lede">
          A space keeps trackers off the public firehose: instead of your public repo they go to a permissioned repo,
          which your PDS only hands to people you’ve let in. {SPACE_COPY.notEncrypted}
        </p>

        <Group className="g-mt-4">
          <Row
            label="Your private space"
            sub={
              personal
                ? privateCount > 0
                  ? `${privateCount} tracker${privateCount === 1 ? '' : 's'} saved here`
                  : 'Ready — choose it when you create a tracker'
                : 'Not created yet. New trackers go to the public network.'
            }
            value={personal ? 'On' : null}
            tone="quiet"
            onPress={personal ? undefined : ensurePersonalSpace}
            disabled={busy || !!personal}
          />
        </Group>

        <p className="g-lede g-mt-4">{SPACE_COPY.alpha}</p>
      </Section>

      <Section
        label="Groups"
        action={
          <Btn size="sm" variant="quiet" onClick={openCreateGroup}>
            New group
          </Btn>
        }
      >
        {groups.length === 0 ? (
          <p className="g-lede">
            A group is a space several people share. Trackers and challenges inside one are visible to its members and
            nobody else — not the feed, and not this app’s own AppView, which can’t index permissioned data at all.
          </p>
        ) : (
          <Group>
            {groups.map((g) => (
              <Row
                key={g.uri}
                label={labelsBySpace[g.uri] || shortSpaceLabel(g.uri)}
                sub={g.mine ? 'You run this group' : 'You’re a member'}
                chevron
                onPress={() => openSpaceMembers(g.uri)}
              />
            ))}
          </Group>
        )}
      </Section>
    </>
  )
}
