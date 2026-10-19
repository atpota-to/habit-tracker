// The frame of the sign-in pages (/sign-in, any deep link while signed out,
// /create-account): one centred column, the way back, the app's mark, the
// page's h1, its content. The landing at / has its own frame
// (screens/landing). `data-shell="signin"` marks a signed-out page for the
// preview harness (data-map §10.2). The browser tab reads "<title> ·
// [App name]".
import { useId } from 'react'
import { useRouteFocus } from '../../app/useRouteFocus.js'
import SkipLink from '../../app/SkipLink.jsx'
import { Screen } from '../../app/Screen.jsx'
import Brand, { APP_NAME } from './Brand.jsx'
import { useDocumentTitle } from './useDocumentTitle.js'
import s from './Auth.module.css'

export default function AuthFrame({ name, title, lede, top, children }) {
  const titleId = useId()
  useRouteFocus()
  useDocumentTitle(`${title} · ${APP_NAME}`)
  return (
    <div className={s.frame} data-shell="signin">
      <SkipLink />
      <Screen name={name} labelledBy={titleId} className={s.screen}>
        <div className={s.column}>
          {top && <div className={s.top}>{top}</div>}
          <Brand />
          <div className={s.head}>
            <h1 id={titleId} className={s.title}>
              {title}
            </h1>
            {lede && <p className={s.lede}>{lede}</p>}
          </div>
          {children}
        </div>
      </Screen>
    </div>
  )
}
