// A challenge row's line under its name (D12: "Most km in October · 13 days
// left"; utils/groups.js#rowLine's words). D12 draws one line; a rule too
// long for it wraps rather than cutting off the time (WCAG 1.4.10), which
// goes to the next line whole ("13 days left", never "13 days…"), and the
// dot between them never hangs at the first line's end (ui/DotLine). It
// reads as rowLine's `words`.
import { DotLine } from '../../ui'
import { rowLine } from '../../utils/groups.js'

export default function ChallengeLine({ value, now }) {
  const { words } = rowLine(value, now)
  return <DotLine text={words} />
}
