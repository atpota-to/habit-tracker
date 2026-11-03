// Metrics (D-26, P8.2): a tracker's settings section after Goal, the
// figures it works out from its own entries ("This week’s distance",
// "Longest run", "Pace"), each with an optional target. Offered for a number
// amount or counter, a time tracker and a form (utils/metricForm.js
// #metricsSectionOffered); the editor is settings/MetricsEditor.jsx. Its
// edits wait for the page's one Save, like every section. New tracker's one
// page offers none in P8.2.
import { SECTION_TITLES, SectionWrap } from './Sections.jsx'
import MetricsEditor from './MetricsEditor.jsx'

/**
 * @param {{ metrics: object[], onChange: (metrics: object[]) => void, spec: object,
 *   entries: object[], bare?: boolean, headingLevel?: number }} props
 *   `spec`: the tracker as Save would leave it (its uri kept, so the owner's
 *   pin reads as theirs); `entries`: the tracker's own
 */
export default function MetricsSection({ metrics, onChange, spec, entries, bare = false, headingLevel = 2 }) {
  return (
    <SectionWrap bare={bare} title={SECTION_TITLES.metrics} meta="Optional" headingLevel={headingLevel}>
      <MetricsEditor metrics={metrics} onChange={onChange} spec={spec} entries={entries} headingLevel={bare ? 2 : headingLevel + 1} />
    </SectionWrap>
  )
}
