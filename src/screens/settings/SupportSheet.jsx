// Support the app: what it lifts (D-43) and the ways to do it, or, once you
// are a supporter, where to change it. An app overlay
// (app/overlays.js#openSupport), since the row in Settings opens it and so does
// every place a free limit is met.
import { useRef } from 'react'
import { Button, ResponsiveSheet } from '../../ui'
import { supportSheetChoice, useSupportInfo } from '../../hooks/useSupportInfo.js'
import { useLimitsState } from '../../state/limitsStore.js'
import { useSync } from '../../state/syncStore.js'
import { withoutSupportWords, supportWords } from '../../utils/limits.js'
import s from './Settings.module.css'

export default function SupportSheet({ open, onClose }) {
  const support = useSupportInfo()
  const { reading } = useLimitsState()
  const { online } = useSync()
  const first = useRef(null)
  // Patreon's own page, the Apple Account line, or Stripe's portal (a Stripe
  // plan that counts keeps Manage your support while Stripe is offered).
  const { manageOnPatreon, appStoreOnly, manageStripe, actions } = supportSheetChoice(support)
  const without = support.isSupporter ? '' : withoutSupportWords(reading, Date.now())
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Support the app"
      description={support.isSupporter ? 'You’re a supporter. Thank you.' : supportWords(reading?.limits)}
      // A disabled button can't take focus: offline, focus starts on the sheet itself.
      initialFocus={online && actions ? first : undefined}
      // Not "Close" again: the sheet's × has that name.
      footer={
        <Button variant="secondary" full onClick={onClose}>
          {support.isSupporter ? 'Done' : 'Not now'}
        </Button>
      }
    >
      <div className={s.sheetExtra}>
        {without && <p className={s.sheetNote}>{without}</p>}
        {support.isSupporter ? (
          manageOnPatreon ? (
            <div className={s.actions}>
              <Button ref={first} variant="secondary" size="sm" href={support.patreonUrl} target="_blank" rel="noopener noreferrer">
                Manage on Patreon
              </Button>
            </div>
          ) : appStoreOnly ? (
            <p className={s.sheetNote}>You support the app through the App Store. You can change it in your Apple Account settings.</p>
          ) : (
            manageStripe && (
              <div className={s.actions}>
                <Button ref={first} variant="secondary" size="sm" onClick={support.manage} disabled={!online}>
                  Manage your support
                </Button>
              </div>
            )
          )
        ) : (
          <>
            <div className={s.actions}>
              {support.showStripe && (
                <>
                  <Button ref={first} size="sm" onClick={() => support.support('monthly')} busy={support.starting} busyLabel="Opening checkout" disabled={!online}>
                    Monthly
                  </Button>
                  <Button variant="secondary" size="sm" onClick={() => support.support('yearly')} disabled={!online || support.starting}>
                    Yearly
                  </Button>
                </>
              )}
              {support.patreonUrl && (
                <Button ref={support.showStripe ? undefined : first} variant="secondary" size="sm" href={support.patreonUrl} target="_blank" rel="noopener noreferrer">
                  On Patreon
                </Button>
              )}
            </div>
            {support.showStripe && <p className={s.sheetNote}>Checkout shows the price before you pay, and you can stop any time.</p>}
          </>
        )}
        {!online && actions && <p className={s.sheetNote}>You’re offline. Supporting needs a connection.</p>}
      </div>
    </ResponsiveSheet>
  )
}
