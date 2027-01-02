import { Select } from '../../ui'

/**
 * Which of your other trackers counts a yes or no won on days (D-66): inside
 * the card that holds them, in the Join sheet and in Start something together.
 * `option` is utils/groups.js' (`others`), `value` the address picked.
 */
export default function DayTrackers({ option, value, onChange }) {
  return (
    <div>
      <Select label="Which tracker" look="outline" value={value} options={option.others.map(({ value: v, label }) => ({ value: v, label }))} onChange={onChange} />
    </div>
  )
}
