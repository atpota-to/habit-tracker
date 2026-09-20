import { useState, useEffect } from 'react'
import Row, { Group, Section } from './mt/Row.jsx'
import { useSpaces, ensurePersonalSpace, loadSpaceLabel } from '../state/spaceStore.js'
import { SPACE_COPY } from '../constants/spaces.js'
import { shortSpaceLabel } from '../utils/spaceUri.js'

// WHERE A TRACKER IS SAVED — the public repo (default) or a permissioned space.
//
// Renders nothing when spaces aren't available, which is the common case today:
// the option would be a promise the PDS can't keep. Settings explains why in
// one place; the create flow shouldn't carry that explanation on every use.
//
// `value` is null for the public network, or a space URI. `onChange(uri|null)`.
// Picking the private space CREATES it if this is the account's first one, so
// the failure shows here rather than at save time.
//
// MULTITRACK: a run of rows, the chosen one wearing `on` and the word CHOSEN
// (§B.3 `mt-row--on`) — no radio circles, no option cards. The honest sentence
// about what a space is and isn't sits under them as the section's note, and
// it is SPACE_COPY.notEncrypted verbatim: the app never says "encrypted" and
// never says "private from your host".
export default function SpaceDestination({ value, onChange, label = 'Where it’s saved', groupsOnly = false }) {
  const { supported, personal, groups, labelsBySpace } = useSpaces()
  const [working, setWorking] = useState(false)

  // Hooks run before the early return below, unconditionally.
  useEffect(() => {
    if (!supported) return
    for (const g of groups) {
      if (labelsBySpace[g.uri] === undefined) loadSpaceLabel(g.uri)
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [supported, groups.map((g) => g.uri).join(',')])

  if (!supported) return null

  // `short` is what fits a row's value column; `sub` is the full sentence,
  // which is read out under the run for whichever row is chosen (a row value
  // that ellipses is a sentence nobody gets to finish).
  const options = [
    // The public option is always present, in both modes: without it there is
    // no way back to the default once a space has been picked.
    groupsOnly
      ? { value: '', label: 'Anyone', short: 'The whole network', sub: 'Open to the whole network, like every other league.' }
      : { value: '', label: SPACE_COPY.publicLabel, short: 'On the firehose', sub: SPACE_COPY.publicSub },
    ...(groupsOnly
      ? []
      : [{ value: 'personal', label: SPACE_COPY.personalLabel, short: 'Off the firehose', sub: SPACE_COPY.personalSub }]),
    ...groups.map((g) => ({
      value: g.uri,
      label: labelsBySpace[g.uri] || shortSpaceLabel(g.uri),
      short: 'Members only',
      sub: SPACE_COPY.groupSub,
    })),
  ]

  // groupsOnly with no groups yet: a lone "Anyone" row is not a choice.
  if (options.length < 2) return null

  const current = value === null || value === undefined ? '' : value === personal ? 'personal' : value

  const pick = async (next) => {
    if (next === 'personal') {
      // The personal space is created lazily, on the first tracker that needs it.
      setWorking(true)
      const uri = await ensurePersonalSpace()
      setWorking(false)
      onChange(uri || null)
      return
    }
    onChange(next || null)
  }

  const chosen = options.find((o) => o.value === current)

  return (
    <Section label={label}>
      <Group>
        {options.map((o) => {
          const on = current === o.value
          return (
            <Row
              key={o.value || 'public'}
              k={o.label}
              v={o.short}
              t={on ? 'Chosen' : ''}
              on={on}
              onClick={() => pick(o.value)}
              disabled={working}
              ariaLabel={`Save it to ${o.label}`}
            />
          )
        })}
      </Group>
      {/* The chosen row's full sentence, then the one sentence that has to
          appear wherever a space is offered at all — verbatim, never
          paraphrased (docs/SPACES.md). Only the transient "creating…" is
          announced: the explanation is read by following the row. */}
      <div className="mt-note">
        {chosen ? `${chosen.sub} ` : ''}
        {SPACE_COPY.notEncrypted}
      </div>
      <div className="mt-note" aria-live="polite">
        {working ? 'Creating your private space…' : ''}
      </div>
    </Section>
  )
}
