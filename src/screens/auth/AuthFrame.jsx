// The frame of the signed-out pages (P2.10's minimal sign-in; P6.1 builds
// the full landing): one centred column, the app's mark, the page's h1, its
// content. `data-shell="signin"` marks the signed-out page for the preview
// harness (data-map §10.2).
import { useId } from 'react'
import { useRouteFocus } from '../../app/useRouteFocus.js'
import SkipLink from '../../app/SkipLink.jsx'
import { Screen } from '../../app/Screen.jsx'
import s from './Auth.module.css'

export default function AuthFrame({ name, title, lede, top, children }) {
  const titleId = useId()
  useRouteFocus()
  return (
    <div className={s.frame} data-shell="signin">
      <SkipLink />
      <Screen name={name} labelledBy={titleId} className={s.screen}>
        <div className={s.column}>
          {top}
          <div className={s.brand} aria-hidden="true">
            <span className={s.mark}>
              <span className={s.markDot} />
            </span>
            <span className={s.appName}>[App name]</span>
          </div>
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
