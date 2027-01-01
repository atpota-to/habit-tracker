// What a supporter badge means, and whose it is (D-47): opened by a press on
// the badge (screens/you/SupporterBadge.jsx) through app/overlays.js#
// openSupporter. It only says, so it opens signed out too (a public profile);
// the way to the Support sheet is offered only to someone signed in who isn't
// a supporter, where support is set up. Every word is utils/supportPitch.js's.
import { Button, Icons, ResponsiveSheet } from '../../ui'
import { openSupport } from '../../app/overlays.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { useSupportPlaces } from '../../hooks/useSupportPitch.js'
import { supporterSheetWords } from '../../utils/supportPitch.js'
import s from './SupporterSheet.module.css'

export default function SupporterSheet({ open, name = '', own = false, onClose }) {
  const places = useSupportPlaces()
  const signedOut = useSignedOut()
  const words = supporterSheetWords({ name, own, via: places.via, viewerSupports: places.supporter, offered: !signedOut && places.card })
  // The Support sheet opens over this one as it goes.
  const on = () => {
    onClose()
    openSupport()
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={words.title}
      footer={
        words.action === 'support' ? (
          <Button full onClick={on}>
            {words.actionLabel}
          </Button>
        ) : words.action === 'yours' ? (
          <>
            <Button variant="secondary" onClick={onClose}>
              Done
            </Button>
            <Button variant="secondary" full onClick={on}>
              {words.actionLabel}
            </Button>
          </>
        ) : (
          <Button variant="secondary" full onClick={onClose}>
            Done
          </Button>
        )
      }
    >
      <div className={s.body}>
        <span className={s.mark} aria-hidden="true">
          <Icons.supporter size={44} />
        </span>
        <div className={s.words}>
          <p className={s.lede}>{words.lede}</p>
          <p className={s.line}>{words.line}</p>
        </div>
      </div>
    </ResponsiveSheet>
  )
}
