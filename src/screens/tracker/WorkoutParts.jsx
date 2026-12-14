// A workout's own part of its page (P8.5, D-28): its Best, the longest and
// the fastest (a ride's speed), each with its day. There is no artboard for
// a workout's page: it is the form's (TrackerBody's DatasetParts) drawn with
// the same primitives, Section, List and ListRow. A workout has no "Last
// session" section: History's first rows say it, each read as one line
// ("10.2 km · 52:10 · 5:07 /km"). A best a shown metric tile already prints
// ("Longest run") is left out, and the section goes when nothing is left
// (utils/trackerPage.js#workoutBestRows: one fact, one place).
import { List, ListRow, Section } from '../../ui'
import { workoutBestRows } from '../../utils/trackerPage.js'

/** @param {{ tracker, entries, headingLevel?: 2|3, tiles, ctx }} props */
export default function WorkoutParts({ tracker, entries, headingLevel = 2, tiles, ctx }) {
  const rows = workoutBestRows(tracker, entries, { tiles, ctx })
  if (!rows.length) return null
  return (
    <Section title="Best" headingLevel={headingLevel}>
      <List label="Best so far">
        {rows.map((b) => (
          <ListRow key={b.key} size="md" title={b.label} subtitle={b.meta || undefined} value={b.value} />
        ))}
      </List>
    </Section>
  )
}
