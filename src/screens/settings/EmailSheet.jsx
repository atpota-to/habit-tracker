// Settings → Email (D-40; only where the backend keeps addresses): the
// address the account's host gave at sign-in, read again each time this
// opens, where to change it, what it is used for, and the one choice, news by
// email, which applies at once and starts off. Every word is utils/terms.js's.
import { Button, Checkbox, CheckboxList, Loading, ResponsiveSheet, SkeletonRow } from '../../ui'
import { useAuth } from '../../hooks/useAuth.js'
import { useEmailSettings } from '../../hooks/useEmailSettings.js'
import { useSync } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { EMAIL_WORDS, emailSheetWords } from '../../utils/terms.js'
import s from './Settings.module.css'

export default function EmailSheet({ open, onClose }) {
  const { oauthClient } = useAuth()
  const { online } = useSync()
  const { status, email, retry, setNews, saving } = useEmailSettings(open)
  const words = emailSheetWords(email, oauthClient?.issuer)
  const change = async (yes) => {
    if (!(await setNews(yes))) pushToast(EMAIL_WORDS.newsFailed, 'error')
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={EMAIL_WORDS.title}
      footer={
        <Button full onClick={onClose}>
          Done
        </Button>
      }
    >
      <div className={s.sheetBody}>
        {status === 'checking' ? (
          <Loading label={EMAIL_WORDS.checkingLabel}>
            <SkeletonRow />
            <SkeletonRow />
          </Loading>
        ) : status === 'failed' ? (
          <div className={s.sheetExtra}>
            <p className={s.sheetNote} role="status">
              {online === false ? EMAIL_WORDS.offline : EMAIL_WORDS.failed}
            </p>
            {online !== false && (
              <div>
                <Button variant="secondary" size="sm" onClick={retry}>
                  Try again
                </Button>
              </div>
            )}
          </div>
        ) : (
          <>
            <div className={s.sheetExtra}>
              {words.address && <p className={s.sheetAddress}>{words.address}</p>}
              {words.lines.map((line) => (
                <p key={line} className={s.sheetNote}>
                  {line}
                </p>
              ))}
            </div>
            <CheckboxList legend={EMAIL_WORDS.newsLegend} hideLegend>
              <Checkbox row label={words.newsLabel} description={words.newsNote || undefined} checked={email.news} disabled={saving} onChange={(e) => change(e.target.checked)} />
            </CheckboxList>
          </>
        )}
      </div>
    </ResponsiveSheet>
  )
}
