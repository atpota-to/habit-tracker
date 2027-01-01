// The supporter badge (plan P6.15, D-47; data-map §6.10, §6.12): a mark, not a
// word. A seal with a heart cut out of it (Icons.supporter), beside a
// supporter's name wherever it is printed. Never coloured (spec 2.3, 2.5):
// people are neutral, and the mark is ink, not a like's brick.
//
// A press opens what it means and whose it is (app/overlays.js#openSupporter,
// screens/you/SupporterSheet.jsx); a pointer resting on it reads "Supporter".
//
//   <SupporterBadge name="Mira Okafor" />             22px, beside the name in a
//                                                     head: You's, a profile's
//   <SupporterBadge own />                            your own badge
//   <SupporterBadge size="xs" name="Mira Okafor" />   16px, in a line of text:
//                                                     feed cards, replies
//   <SupporterBadge size="xs" still />                the mark alone, not a
//                                                     control: inside a link
//                                                     (a leaderboard row) or
//                                                     as decoration
//
//   <SupporterBadge name="Mira Okafor" inline />      22px, inside a head's
//                                                     heading, after the name
//
// In running text ('xs', or `inline`) a real space comes before it (not a
// margin), so when a long name pushes it onto a line of its own the space
// falls away at the break and it lines up under the name; and it doesn't
// make its line taller than the text's (a reply's 20px lines stay even). Its box is 24px (28px in
// a head) round the mark, and its press area 8px more on the three sides that
// have nothing to press.
//
// Its name is "Supporter". A hidden " · " before it keeps a heading or a row
// that holds it reading "Mira Okafor · Supporter": a hidden span is a block of
// its own, so a comma would read "Mira Okafor , Supporter".
import { Icons } from '../../ui'
import { openSupporter } from '../../app/overlays.js'
import { SUPPORTER_BADGE_NAME } from '../../utils/supportPitch.js'
import s from './SupporterBadge.module.css'

export default function SupporterBadge({ size = 'sm', name = '', own = false, still = false, inline = size === 'xs', className }) {
  const xs = size === 'xs'
  const mark = <Icons.supporter size={xs ? 16 : 22} />
  const cls = [s.badge, xs ? s.xs : s.sm, className].filter(Boolean).join(' ')
  return (
    <>
      {inline && <span className={s.space}>{' '}</span>}
      {still ? (
        <span className={cls} data-supporter="">
          <span className="sr"> · {SUPPORTER_BADGE_NAME}</span>
          {mark}
        </span>
      ) : (
        <>
          <span className="sr"> · </span>
          <button
            type="button"
            className={`${cls} ${s.press}`}
            data-supporter=""
            aria-label={SUPPORTER_BADGE_NAME}
            aria-haspopup="dialog"
            title={SUPPORTER_BADGE_NAME}
            onClick={(e) => {
              // A card or a row round it has its own press.
              e.stopPropagation()
              openSupporter({ name, own })
            }}
          >
            {mark}
          </button>
        </>
      )}
    </>
  )
}
