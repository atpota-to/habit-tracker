// The gallery's icon names for sections 10 to 14. They are the shared set in
// src/ui/icons.jsx (the one screens use); `I.arrow` is Icons.arrowRight and
// `I.pencil` the edit pencil the controls demos draw.
import { Icons } from '../icons.jsx'

export const I = { ...Icons, arrow: Icons.arrowRight, pencil: Icons.edit }

export function MoreDots({ size = 22 }) {
  return <Icons.dots size={size} />
}
