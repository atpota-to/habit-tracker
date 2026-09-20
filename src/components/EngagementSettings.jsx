import Row, { Section } from './mt/Row.jsx'
import Words from './mt/Words.jsx'
import { Field } from './mt/Field.jsx'
import { useTrackers, setTrackerEngagement, setVisibility, getDefaultEngagement, spaceOf } from '../state/trackerStore.js'
import { ENGAGEMENT_OPTIONS, engagementLabel } from '../utils/engagement.js'
import { SPACE_COPY, SPACE_TYPES } from '../constants/spaces.js'
import { parseSpaceUri } from '../utils/spaceUri.js'

/**
 * SOCIAL — where this track shows up, and who may respond to it.
 *
 * Settings.dc.html puts both flags in one section, under the note "a
 * discoverability flag, not encryption", because they are the same KIND of
 * thing: advisory surface rules, never privacy. Everything logged is
 * world-readable on the network either way; visibility only keeps a track off
 * the feed and the profile, and engagement only decides who may like or reply
 * HERE. The copy says both out loud (§I).
 *
 * "Account default" clears the per-track engagement field so it inherits
 * `preferences.defaultEngagement`.
 *
 * MULTITRACK: both enums are rows of WORDS with the consequence printed under
 * them (§C.5), not lists of cards.
 */
const VISIBILITY = [
  { id: 'unlisted', label: 'Unlisted' },
  { id: 'public', label: 'Public' },
]

export default function EngagementSettings({ tracker }) {
  const { trackers } = useTrackers()
  const cur = trackers.find((t) => t.uri === tracker.uri) || tracker
  const own = cur.value?.engagement || 'default'
  const def = getDefaultEngagement()
  const chosen = ENGAGEMENT_OPTIONS.find((o) => o.value === own)

  const options = [
    { id: 'default', label: 'Account default' },
    ...ENGAGEMENT_OPTIONS.map((o) => ({ id: o.value, label: o.label })),
  ]

  // A track saved in a permissioned space settles both questions by membership,
  // not by a flag: it never reaches the firehose, the feed, a public profile or
  // the AppView, so visibility has nothing to decide, and a note written on it
  // is saved into the same space (trackerStore.inferSpace routes `comment`
  // there). Rule 5: print the reason and the word LOCKED rather than offer two
  // controls that cannot act. The destination itself is fixed at create.
  const space = spaceOf(cur)
  if (space) {
    const group = parseSpaceUri(space)?.type === SPACE_TYPES.group
    return (
      <Section label="Social" note="settled by the space, not by a flag">
        <div className="mt-group mt-tset-group">
          <Row
            k="Visibility"
            v="Unlisted"
            lock
            note="A space never reaches the firehose, the feed or a public profile, so there is nothing here for visibility to decide."
          />
          <Row
            k="Who can reply"
            v={group ? 'Members of the group' : 'Only you'}
            lock
            note={
              group
                ? 'A note written on this track is saved into the group too, so the member list is the answer.'
                : 'Nobody else can read this track, so there is nobody to reply.'
            }
          />
        </div>
        <div className="mt-note">{SPACE_COPY.notEncrypted}</div>
      </Section>
    )
  }

  const note =
    own === 'default'
      ? `Follows your account-wide setting, which is ${engagementLabel(def).toLowerCase()} right now. Every record stays public on the network — this only decides who may respond here.`
      : `${chosen?.help || ''} Every record stays public on the network — this only decides who may respond here.`

  return (
    <Section label="Social" note="a discoverability flag, not encryption">
      <div className="mt-group mt-tset-group">
        <Field
          k="Visibility"
          as="div"
          top
          note="Every record is public on the network either way. Unlisted only keeps this track off the feed and your profile."
        >
          <Words
            ariaLabel="Visibility"
            value={cur.value?.visibility === 'public' ? 'public' : 'unlisted'}
            onChange={(id) => setVisibility(cur, id)}
            options={VISIBILITY}
          />
        </Field>

        <Field k="Who can reply" as="div" top note={note}>
          <Words
            ariaLabel="Who can reply"
            value={own}
            onChange={(v) => setTrackerEngagement(cur, v === 'default' ? '' : v)}
            options={options}
          />
        </Field>
      </div>
    </Section>
  )
}
