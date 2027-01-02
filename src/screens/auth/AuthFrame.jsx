// The frame of the sign-in pages (/sign-in, any deep link while signed out,
// /create-account): one centred column, the way back, the app's mark, the
// page's h1, its content. On a phone the words (the mark, the h1 and lede,
// the small notes) sit at 22px, as the landing's and first run's do (spec
// 3.5), and as the host rows' text does; fields, buttons and the alert boxes
// keep the 16px gutter. The landing at / has its own frame
// (screens/landing). Under the mark, who invited you, where an invite was
// opened (D-78). `data-shell="signin"` marks a signed-out page for the
// preview harness (data-map §10.2). The browser tab reads "<title> ·
// Ethogram".
//
// A page in steps (Sign in: your accounts, your handle, "Is this you?")
// passes `step`, a key for the one on show: the h1 and what follows it are
// the step (data-step, so app/viewTransitions.js#stepTransition slides
// them), and a new step takes focus on its h1, from the top, as first run's
// do.
import { useEffect, useId, useRef } from 'react'
import { useRouteFocus } from '../../app/useRouteFocus.js'
import SkipLink from '../../app/SkipLink.jsx'
import { Screen } from '../../app/Screen.jsx'
import Brand, { APP_NAME } from './Brand.jsx'
import InvitedBy from '../invite/InvitedBy.jsx'
import { useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import s from './Auth.module.css'

export default function AuthFrame({ name, title, lede, top, step, children }) {
  const titleId = useId()
  const titleRef = useRef(null)
  useRouteFocus()
  useDocumentTitle(`${title} · ${APP_NAME}`)
  const shown = useRef(step)
  useEffect(() => {
    if (shown.current === step) return
    shown.current = step
    window.scrollTo(0, 0)
    titleRef.current?.focus({ preventScroll: true })
  }, [step])
  return (
    <div className={s.frame} data-shell="signin">
      <SkipLink />
      <Screen name={name} labelledBy={titleId} className={s.screen}>
        <div className={s.column}>
          {top && <div className={s.top}>{top}</div>}
          <Brand className={s.inset} />
          <InvitedBy className={s.inset} />
          <div className={s.step} data-step={step === undefined ? undefined : ''}>
            <div className={`${s.head} ${s.inset}`}>
              <h1 id={titleId} ref={titleRef} tabIndex={step === undefined ? undefined : -1} className={s.title}>
                {title}
              </h1>
              {lede && <p className={s.lede}>{lede}</p>}
            </div>
            {children}
          </div>
        </div>
      </Screen>
    </div>
  )
}
