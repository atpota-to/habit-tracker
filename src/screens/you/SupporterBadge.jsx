// The supporter badge (plan P6.15; data-map §6.10, §6.12): D15's Supporter
// chip from a profile's head, the heart and the word, wherever a supporter's
// name is printed. It is a display chip, not a control, and never coloured
// (spec 2.3, 2.5): people are neutral, and the heart is ink, not a like's
// brick.
//
//   <SupporterBadge />            28px, the profile head's chip (D15's level chip size): You's head
//   <SupporterBadge size="xs" />  22px, beside a name in a line of text: feed
//                                 cards, replies, leaderboard rows
//
// 'xs' sits in running text: a real space before it (not a margin), so when a
// long name pushes it onto a line of its own the space falls away at the
// break and it lines up under the name; and it doesn't make its line taller
// than the text's (a reply's 20px lines stay even). On a highlighted row
// (aria-current, the leaderboard's "You") its pill takes the surface, since
// --fill-3 all but vanishes on --fill-on.
//
// Its words are its accessible name ("Supporter"). Beside a name ('xs') a
// hidden " · " keeps a heading or a row that holds it reading "Mira Okafor
// · Supporter": a hidden span is a block of its own, so a comma would read
// "Mira Okafor , Supporter". You's 'sm' chip sits outside the heading and
// reads "Supporter".
import { Chip, Icons } from '../../ui'
import s from './SupporterBadge.module.css'

export default function SupporterBadge({ size = 'sm', className }) {
  const xs = size === 'xs'
  const badge = (
    <span className={[s.badge, xs && s.xs, className].filter(Boolean).join(' ')} data-supporter="">
      {xs && <span className="sr"> · </span>}
      <Chip tone={xs ? 'badge' : 'neutral'} size="sm" icon={<Icons.heart size={xs ? 12 : 14} />} className={xs ? s.chipXs : s.chip}>
        Supporter
      </Chip>
    </span>
  )
  if (!xs) return badge
  return (
    <>
      <span className={s.space}>{' '}</span>
      {badge}
    </>
  )
}
