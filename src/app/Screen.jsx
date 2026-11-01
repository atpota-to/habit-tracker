// The page structure every screen in the Shell uses (the DOM contract the
// preview harness relies on: one <main id="main" data-screen="<route-key>"
// tabIndex={-1}> per screen, holding exactly one h1).
//
//   <Page name="friends" title="Friends" actions={…}>…</Page>      the common case
//
//   <Screen name="tracker" labelledBy={titleId}>                   build your own
//     <SolidHero … titleId={titleId} />
//     <ScreenBody>…</ScreenBody>
//   </Screen>
//
// - Screen: the <main>. The shell moves focus to it after a route change.
// - ScreenHeader: PageHeader, plus the sync status on a phone (spec §10.5):
//   in the back row on a sub-page, on its own line under the title on a tab
//   page; on desktop it sits under the account in the sidebar. `sync={false}`
//   leaves it out where the page itself says it (the offline loading screen).
// - BackWithSync: the back slot with the sync words beside it, for a back row
//   (ScreenHeader's, a SolidHero's). The words sit at the row's right while
//   they fit whole beside the back link, else on a line of their own under
//   it, so they never push the row, or the page, wider than the screen.
// - ScreenBody: the content column (ui/PageBody: the phone gutter, the main
//   padding and the 1120px measure from 1000px).
// - Page: all three, for a tab page or a sub-page with a PageHeader.
import { useId } from 'react'
import { BackLink, PageBody, PageHeader } from '../ui'
import SyncStatus from './SyncStatus.jsx'
import s from './Screen.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

export function Screen({ name, labelledBy, label, className, children, ...rest }) {
  return (
    <main
      id="main"
      data-screen={name}
      tabIndex={-1}
      aria-labelledby={labelledBy}
      aria-label={labelledBy ? undefined : label}
      className={cx(s.screen, className)}
      {...rest}
    >
      {children}
    </main>
  )
}

/**
 * Can this back be drawn with the sync words beside it? A back object
 * (PageHeader's and SolidHero's `back`) other than a visitor's text link
 * (`link`, signed out, where the words are nothing): a node is the caller's.
 */
export const carriesSync = (back) => !!back && typeof back === 'object' && !('$$typeof' in back) && !back.link

/**
 * The back link and, beside it, the phone's sync words (spec §10.5: at the
 * right of a sub-page's back row, a tracker's hero too). It takes the row's
 * free width, so the words shrink with the screen rather than push the row
 * out: beside the link while they fit whole, else wrapped onto a line of
 * their own under it (a long held line wraps inside its pill there). The
 * page's own back actions stay at the row's end. Hidden from 1000px, where
 * the sidebar carries the words. `back` is a back object (carriesSync).
 */
export function BackWithSync({ back, surface }) {
  return (
    <span className={s.backLead}>
      <BackLink href={back.href} onClick={back.onClick} linkAs={back.linkAs} plain={!!back.plain} state={back.state}>
        {back.label}
      </BackLink>
      <span className={cx(s.backSync, s.phoneOnly)}>
        <SyncStatus layout="phone" surface={surface} />
      </span>
    </span>
  )
}

export function ScreenHeader({ actions, backActions, back, sync: withSync = true, className, ...props }) {
  // On a phone the sync status (spec §10.5) gets its own line, so a long
  // reading ("Offline · 3 changes to sync") never squeezes the title: in the
  // back row on a sub-page, under the title on a tab page. Hidden on desktop,
  // where it sits under the account in the sidebar. In the back row it rides
  // with the back link (BackWithSync), never in the row's end, which doesn't
  // shrink: there a held line ran the page off the screen's side.
  const lead = !!back && withSync && !props.flush && carriesSync(back)
  const sync =
    withSync && !lead ? (
      <span className={s.phoneOnly}>
        <SyncStatus layout="phone" />
      </span>
    ) : null
  return (
    <div className={cx(s.head, className)}>
      <PageHeader
        {...props}
        back={lead ? <BackWithSync back={back} /> : back}
        actions={actions}
        backActions={
          back && sync ? (
            <>
              {sync}
              {backActions}
            </>
          ) : (
            backActions
          )
        }
      />
      {!back && withSync && (
        <div className={s.syncRow}>
          <SyncStatus layout="phone" className={s.syncPill} />
        </div>
      )}
    </div>
  )
}

export function ScreenBody({ wide = false, className, children }) {
  return (
    <PageBody wide={wide} className={cx(s.body, className)}>
      {children}
    </PageBody>
  )
}

export function Page({ name, title, kicker, description, back, actions, backActions, wide, className, children }) {
  const titleId = useId()
  return (
    <Screen name={name} labelledBy={titleId} className={className}>
      <ScreenHeader
        title={title}
        kicker={kicker}
        description={description}
        back={back}
        actions={actions}
        backActions={backActions}
        titleId={titleId}
      />
      <ScreenBody wide={wide}>{children}</ScreenBody>
    </Screen>
  )
}

export default Page
