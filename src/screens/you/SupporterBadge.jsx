// The supporter badge (plan P6.15; data-map §6.10, §6.12): D15's Supporter
// chip from a profile's head, the heart and the word, wherever a supporter's
// name is printed. It is a display chip, not a control, and never coloured
// (spec 2.3, 2.5): people are neutral, and the heart is ink, not a like's
// brick.
//
//   <SupporterBadge />            28px, the profile head's chip (D15's level chip size): You's head
//   <SupporterBadge size="xs" />  22px, beside a name in a row: feed cards,
//                                 replies, leaderboard rows
//
// Its words are its accessible name ("Supporter"); a hidden comma keeps a
// heading that holds it reading "Mira Okafor, Supporter".
import { Chip, Icons } from '../../ui'
import s from './SupporterBadge.module.css'

export default function SupporterBadge({ size = 'sm', className }) {
  const xs = size === 'xs'
  return (
    <span className={[s.badge, xs && s.xs, className].filter(Boolean).join(' ')} data-supporter="">
      <span className="sr">, </span>
      <Chip tone={xs ? 'badge' : 'neutral'} size="sm" icon={<Icons.heart size={xs ? 12 : 14} />} className={xs ? s.chipXs : s.chip}>
        Supporter
      </Chip>
    </span>
  )
}
