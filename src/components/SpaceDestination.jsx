import { useState } from 'react'
import Field from './grain/Field.jsx'
import OptionList from './grain/OptionList.jsx'
import { useSpaces, ensurePersonalSpace } from '../state/spaceStore.js'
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
export default function SpaceDestination({ value, onChange, label = 'Where it’s saved', groupsOnly = false }) {
  const { supported, personal, groups, labelsBySpace } = useSpaces()
  const [working, setWorking] = useState(false)

  if (!supported) return null

  const options = [
    ...(groupsOnly
      ? []
      : [
          { value: '', label: SPACE_COPY.publicLabel, sub: SPACE_COPY.publicSub },
          { value: 'personal', label: SPACE_COPY.personalLabel, sub: SPACE_COPY.personalSub },
        ]),
    ...groups.map((g) => ({
      value: g.uri,
      label: labelsBySpace[g.uri] || shortSpaceLabel(g.uri),
      sub: SPACE_COPY.groupSub,
    })),
  ]

  // groupsOnly with no groups yet: nothing to choose between.
  if (!options.length) return null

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

  return (
    <Field
      label={label}
      hint={working ? 'Creating your private space…' : SPACE_COPY.notEncrypted}
    >
      <OptionList value={current} onChange={pick} options={options} ariaLabel={label} />
    </Field>
  )
}
