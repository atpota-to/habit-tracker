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
// - ScreenBody: the content column (ui/PageBody: the phone gutter, the main
//   padding and the 1120px measure from 1000px).
// - Page: all three, for a tab page or a sub-page with a PageHeader.
//   `tabbar` is the <main>'s data-tabbar (app/usePageFoot.js#useNoTabBar).
import { useId } from 'react'
import { PageBody, PageHeader } from '../ui'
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

export function ScreenHeader({ actions, backActions, back, sync: withSync = true, className, ...props }) {
  // On a phone the sync status (spec §10.5) gets its own line, so a long
  // reading ("Offline · 3 changes to sync") never squeezes the title: in the
  // back row on a sub-page, under the title on a tab page. Hidden on desktop,
  // where it sits under the account in the sidebar.
  const sync = withSync ? (
    <span className={s.phoneOnly}>
      <SyncStatus layout="phone" />
    </span>
  ) : null
  return (
    <div className={cx(s.head, className)}>
      <PageHeader
        {...props}
        back={back}
        actions={actions}
        backActions={
          back ? (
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

export function Page({ name, title, kicker, description, back, actions, backActions, wide, className, tabbar, children }) {
  const titleId = useId()
  return (
    <Screen name={name} labelledBy={titleId} className={className} data-tabbar={tabbar}>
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
