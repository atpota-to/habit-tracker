// A badge as D16 draws it: a round icon on a label's tint, the icon in the
// label's ink (utils/youSettings.js#badgeLook picks both). A badge still to
// earn is the same circle in the neutral avatar grey; the words beside it
// say which it is, never the colour alone (spec 2.3).
//
//   <BadgeIcon id="onFire" />              34px, D16's stack
//   <BadgeIcon id="onFire" size={24} />    beside your name, and in a choice card's title
//   <BadgeIcon id="centurion" size={44} locked />
//   <BadgeStack ids={['firstSteps', 'onFire', 'centurion']} />
import { Icons, labelAttr } from '../../ui'
import { badgeLook } from '../../utils/youSettings.js'
import s from './You.module.css'

const SIZES = { 24: s.badge24, 34: s.badge34, 44: s.badge44 }
const GLYPH = { 24: 13, 34: 17, 44: 22 }

export function BadgeIcon({ id, size = 34, locked = false, className }) {
  const look = badgeLook(id)
  const Icon = Icons[look.icon] || Icons.star
  return (
    <span
      className={[s.badge, SIZES[size] || s.badge34, locked && s.locked, className].filter(Boolean).join(' ')}
      data-label={locked ? undefined : labelAttr(look.color, 'BadgeIcon')}
      aria-hidden="true"
    >
      <Icon size={GLYPH[size] || 17} />
    </span>
  )
}

/** Up to three earned badges, overlapping (D16 "12 badges"). */
export function BadgeStack({ ids = [], max = 3 }) {
  const shown = ids.slice(0, max)
  if (!shown.length) return null
  return (
    <span className={s.stack} aria-hidden="true">
      {shown.map((id) => (
        <BadgeIcon key={id} id={id} className={s.stacked} />
      ))}
    </span>
  )
}

export default BadgeIcon
