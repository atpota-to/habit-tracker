// The three legal pages: Privacy (/privacy), Terms (/terms) and Contact
// (/contact), whose words live in constants/legal.js. Public (nav.js#
// publicPageOf: 'legal'), so signed out Shell draws them in PublicLayout,
// and signed in they are sub-pages of Settings, whose About section links
// them; the landing's foot links them too.
//
// Each is one <main> with one h1 (the page's name), the effective date under
// it where the page has one, then the blocks: an h2 for each heading, a
// paragraph, a list. Prose in a 680px measure, as Settings.
import { Fragment, useId } from 'react'
import { Link } from 'react-router-dom'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { HOME_PATH, SETTINGS_PATH, useBack, usePublicBack } from '../../app/nav.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import { useDeletedNote, useDeletionFlag } from '../../state/deletionStore.js'
import { APP_NAME } from '../../constants/app.js'
import { CONTACT, CONTACT_PATH, POLICY_DATE, PRIVACY, PRIVACY_PATH, TERMS, TERMS_PATH } from '../../constants/legal.js'
import { termsDue } from '../../utils/terms.js'
import s from './LegalPage.module.css'

export const LEGAL_PAGES = {
  privacy: { name: 'privacy', title: 'Privacy policy', blocks: PRIVACY, dated: true },
  terms: { name: 'terms', title: 'Terms of use', blocks: TERMS, dated: true },
  contact: { name: 'contact', title: 'Contact', blocks: CONTACT, dated: false },
}

// The other two pages, at the foot of each.
const LINKS = [
  { id: 'privacy', label: 'Privacy policy', href: PRIVACY_PATH },
  { id: 'terms', label: 'Terms of use', href: TERMS_PATH },
  { id: 'contact', label: 'Contact', href: CONTACT_PATH },
]

// **bold**, [[words|/path]] and an email address, in that order of search.
const INLINE = /\*\*(.+?)\*\*|\[\[(.+?)\|(\/[^\]]*)\]\]|([A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,})/g

/** One block's text as React nodes: {app} named, the marks drawn. */
export function inline(text) {
  const words = String(text).replaceAll('{app}', APP_NAME)
  const out = []
  let last = 0
  for (const m of words.matchAll(INLINE)) {
    if (m.index > last) out.push(words.slice(last, m.index))
    const key = m.index
    if (m[1] != null) out.push(<strong key={key}>{inline(m[1])}</strong>)
    else if (m[2] != null)
      out.push(
        <Link key={key} to={m[3]}>
          {m[2]}
        </Link>,
      )
    else out.push(<a key={key} href={`mailto:${m[4]}`}>{m[4]}</a>)
    last = m.index + m[0].length
  }
  if (last < words.length) out.push(words.slice(last))
  return out
}

function Blocks({ blocks }) {
  return blocks.map(([kind, body], i) => {
    if (kind === 'h') return <h2 key={i} className={s.h2}>{inline(body)}</h2>
    if (kind === 'ul')
      return (
        <ul key={i} className={s.list}>
          {body.map((item, j) => (
            <li key={j}>{inline(item)}</li>
          ))}
        </ul>
      )
    return (
      <p key={i} className={s.p}>
        {inline(body)}
      </p>
    )
  })
}

export default function LegalPage({ page }) {
  const { name, title, blocks, dated } = LEGAL_PAGES[page]
  const titleId = useId()
  const { isAuthenticated, session, termsAccepted } = useAuth()
  // Opened from an account's deletion, its done page, or the step that asks
  // the account to accept the terms (app/gate.js's 'terms'): back is to that.
  const flagged = useDeletionFlag(session?.did)
  const deleting = !!useDeletedNote() || !!flagged || (isAuthenticated && termsDue(termsAccepted))
  // Signed in, a sub-page of Settings; signed out, a public page (a cold
  // visit on a phone leads to the landing).
  const inApp = useBack(SETTINGS_PATH, 'Settings')
  const toDeleting = useBack(HOME_PATH, 'Back')
  const outside = usePublicBack(null)
  useDocumentTitle(`${title} · ${APP_NAME}`)
  return (
    <Screen name={name} labelledBy={titleId}>
      <div className={s.column}>
        <ScreenHeader title={title} description={dated ? `Effective ${POLICY_DATE}` : undefined} back={deleting ? { ...toDeleting, plain: true } : isAuthenticated ? inApp : outside} titleId={titleId} />
        <ScreenBody>
          <article className={s.prose}>
            <Blocks blocks={blocks} />
          </article>
          <nav className={s.others} aria-label="Legal">
            {LINKS.filter((l) => l.id !== page).map((l, i) => (
              <Fragment key={l.id}>
                {i > 0 && <span aria-hidden="true"> · </span>}
                <Link to={l.href}>{l.label}</Link>
              </Fragment>
            ))}
          </nav>
        </ScreenBody>
      </div>
    </Screen>
  )
}
