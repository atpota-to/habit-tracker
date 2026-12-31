// Terms and privacy (D-40): the step every account passes once for each
// version of the terms (constants/legal.js#TERMS_VERSION). Not a route: the
// gate draws it in FocusLayout (app/gate.js's 'terms'), before first run and
// before the app, at every address but the legal pages', which open beside
// it so they can be read and lead back here.
//
// One centred column, as the sign-in pages: the two pages to read, the
// public-records sentence, what is kept to reach the account where the
// backend keeps addresses (D-41), the newsletter's tick where it keeps one
// for this account, off until ticked, and Agree and continue. Agreeing is
// kept by the server (useAuth().acceptTerms,
// sql/034), and the gate lets the app through once it answers; a failure
// says so and stays here. Sign out is the way out.
//
// Every word is utils/terms.js's.
import { useEffect, useId, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { AlertIcon, Button, Checkbox, PrivacyNote } from '../../ui'
import { Screen } from '../../app/Screen.jsx'
import { useAuth } from '../../hooks/useAuth.js'
import { useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import Brand, { APP_NAME } from '../auth/Brand.jsx'
import SignOut from '../settings/SignOut.jsx'
import { TERMS_LINKS, termsFailure, termsWords } from '../../utils/terms.js'
import auth from '../auth/Auth.module.css'
import s from './AcceptTerms.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

// The newsletter's tick, kept while the page is away for one of the two it links
// (the legal pages take its place, and Back returns here): per account.
const ticked = new Set()

// A sentence with the two pages linked where it names them.
function Linked({ text }) {
  return text.split(/(\{terms\}|\{privacy\})/).map((part, i) => {
    const link = TERMS_LINKS.find((l) => part === `{${l.id}}`)
    return link ? (
      <Link key={i} to={link.href}>
        {link.label}
      </Link>
    ) : (
      part
    )
  })
}

export default function AcceptTerms() {
  const { session, termsAccepted, contact, acceptTerms } = useAuth()
  const words = termsWords({ accepted: termsAccepted ?? 0, email: contact.offered, held: contact.held })
  const titleId = useId()
  const agreeId = useId()
  const heading = useRef(null)
  const did = session?.did || ''
  const [news, setNewsState] = useState(() => ticked.has(did))
  const setNews = (yes) => {
    if (yes) ticked.add(did)
    else ticked.delete(did)
    setNewsState(yes)
  }
  const [saving, setSaving] = useState(false)
  const [failure, setFailure] = useState(null)
  useDocumentTitle(`${words.title} · ${APP_NAME}`)

  useEffect(() => {
    window.scrollTo(0, 0)
    heading.current?.focus({ preventScroll: true })
  }, [])

  const agree = async () => {
    if (saving) return
    setSaving(true)
    setFailure(null)
    const r = await acceptTerms(words.news && news ? { news: true } : {})
    // Kept: the gate takes this screen away. Not kept: say so, and stay.
    if (r.ok) ticked.delete(did)
    else {
      setSaving(false)
      setFailure(termsFailure(r.reason))
    }
  }

  return (
    <div className={auth.frame}>
      <Screen name="accept-terms" labelledBy={titleId} className={auth.screen}>
        <div className={auth.column}>
          <Brand className={auth.inset} />
          <div className={cx(auth.head, auth.inset)}>
            <h1 id={titleId} ref={heading} tabIndex={-1} className={auth.title}>
              {words.title}
            </h1>
            {session?.handle && <p className={auth.lede}>@{session.handle}</p>}
          </div>

          <div className={cx(s.words, auth.inset)}>
            <p className={s.line}>
              <Linked text={words.read} />
            </p>
            <PrivacyNote kind="public" size="md">
              {words.publicRecords}
            </PrivacyNote>
            {words.email && <p className={s.line}>{words.email}</p>}
          </div>

          {words.news && <Checkbox className={s.news} label={words.news} checked={news} disabled={saving} onChange={(e) => setNews(e.target.checked)} />}

          {failure && (
            <div className={auth.alert} role="alert">
              <AlertIcon />
              <span>{failure}</span>
            </div>
          )}

          <div className={s.agree}>
            <p id={agreeId} className={auth.small}>
              {words.agree}
            </p>
            <Button full onClick={agree} busy={saving} busyLabel={words.saving} aria-describedby={agreeId}>
              {words.submit}
            </Button>
          </div>

          <div className={s.out}>
            <SignOut handleInHead />
          </div>
        </div>
      </Screen>
    </div>
  )
}
