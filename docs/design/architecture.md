# Concept D: front-end architecture

How the new UI is put together in code. `spec.md` says what it looks like and
how it behaves; this file says where things live and the rules every file
follows. `data-map.md` lists the store, service and util calls a screen makes.

## Layout

```
src/
  main.jsx              boot: ?ref= capture, theme, the data router; nothing visual
  app/                  the shell and app-wide behaviour
    routes.jsx          the one route table (createBrowserRouter)
    AppRoot.jsx         the root route: the app-wide effects, then the gate
                        (html[data-app] = booting | signed-out | onboarding | ready)
    screens.jsx         every screen as a React.lazy chunk, and the Suspense wrapper
    Shell.jsx           the four places: TabBar (phone) or Sidebar (desktop), the outlet
    FocusLayout.jsx     the layout for flows (check-in, create, first run), FocusScreen
    Screen.jsx          Screen (<main id="main" data-screen>), ScreenHeader, ScreenBody, Page
    RecordRoute.jsx     the record permalinks: a tracker, a challenge or an entry
    SyncStatus.jsx  RunningClock.jsx  BootScreen.jsx  RouteError.jsx  SkipLink.jsx
    OverlayHost.jsx     draws app/overlays.js (the composer preview today)
    effects/            global side effects the root mounts (one file each)
    nav.js              paths and navigation helpers (the replacements for uiStore open*)
    overlays.js         app-wide sheet/dialog state (the composer; the log sheet next)
    keyboard.js         the shortcut layer (its on/off setting is state/checkinDevice.js)
    useRouteFocus.js    focus <main> after a route change; on a POP (Back, Esc
                        out of a flow) the control that opened the page left
                        takes it back, else <main>
    theme.js            System/Light/Dark: resolve, apply, persist
  ui/                   presentational primitives; no imports from state/ or services/
    tokens.css          every colour, size and font token, light and dark
    base.css            reset, fonts, focus ring, reduced motion
    <Name>.jsx + <Name>.module.css
    index.js            barrel export
    README.md           the primitives' props, states and a11y notes
  screens/              one folder per place or flow
    home/ checkin/ trackers/ tracker/ create/ checkins/ friends/ profile/
    groups/ you/ settings/ onboarding/ auth/ ...
  hooks/                kept hooks plus new view hooks (useCheckins, useHomeModel, ...)
  utils/                kept pure logic plus new pure models (checkin.js, ...)
  state/ services/ constants/   kept data layer
```

The legacy UI (`src/components/**`, `src/styles/main/`, `public/theme.css`,
`chromeStore`, `useChrome`, `PageFrame`, `sheetRoutes`, `timelineStore`, the
timeline engine) was deleted at the swap (plan P2.11). Nothing in `app/`,
`ui/` or `screens/` brings any of it back, ever.

## Rules

1. **Primitives are presentational.** `src/ui/` never imports from `state/`,
   `services/` or `app/`. It takes props and calls callbacks.
2. **Screens own data access.** A screen reads the store with its hooks
   (`useTrackers()` and friends) and calls store actions and services. Pure
   derivations that are more than a few lines go in `src/utils/<name>.js`
   (testable with a check script) or a hook in `src/hooks/`.
3. **No hex outside `tokens.css`.** Components use `var(--token)`. A tracker's
   colour comes from its label id via `utils/labels.js#labelOf`, applied as
   `data-label="<id>"` on the element; `tokens.css` maps `[data-label=…]` to
   `--l-solid`, `--l-tint`, `--l-ink`, `--l-dot` so components write
   `background: var(--l-tint)`.
4. **CSS Modules.** Each component has `Name.module.css` beside it. Global CSS
   is only `tokens.css` and `base.css`. No inline style objects except for
   computed geometry (a bar's width, a chart's points).
5. **Both themes, always.** Never branch on the theme in JS. Every screen is
   shot in light and dark.
6. **Accessibility is part of done.** Spec §8. Native elements first; 44px
   targets; `:focus-visible`; one `h1` per screen; `aria-current`; dialogs
   trap focus and restore it; visual-only marks carry text.
7. **Copy follows spec §7.** Plain, sentence case, no em dashes in UI copy, the
   three visibility words exactly, one privacy sentence per screen.
8. **Offline stays offline.** Use the store's optimistic actions. Anything that
   needs the network (image upload, AppView reads, Bluesky posts) says so in
   the UI when offline instead of failing silently.
9. **A failed load is never read as none.** An own record or list the store
   doesn't hold is gone, empty or "not yours" only after a whole load this
   session (`utils/trackerPage.js#missingState`, `hooks/useOwnRecords`,
   data-map §1.2 and §1.3); until then the screen waits, or says it didn't
   load. States as built: spec §10.5.

## Theme

- `tokens.css` declares light values on `:root` and dark values on
  `:root[data-theme="dark"]`.
- `app/theme.js` resolves System/Light/Dark (System follows
  `prefers-color-scheme` and listens for changes), sets `data-theme` on
  `<html>`, updates `<meta name="theme-color">`, and caches the choice in
  local storage. The synced source of truth is `preferences.theme`. While the
  check-in's dark page is up, `FocusScreen` points the meta at
  `--checkin-page` (`setChromeColor`), so the browser chrome matches it.
- `index.html` carries a tiny inline script that reads the cached choice and
  sets `data-theme` before first paint, so there is no flash.

## Routing and navigation

- The data router (`createBrowserRouter`) lives in `main.jsx`; the table is
  `app/routes.jsx`. Routes in spec §6. Public permalinks keep their paths:
  `/profile/:actor`, `/profile/:actor/:nsid/:rkey` (and its `/space/…` form),
  `/activity/:did/:rkey`, `/trackers/new`, the `/s` share route (served by
  `api/share.js`), `?ref=` capture and the OAuth callback paths.
- `app/nav.js` exports navigation helpers. Where kept code (the store) calls
  a legacy `uiStore` `open*` helper, `nav.js` provides the same name so the
  store does not change shape; the helper navigates or opens an overlay.
- Flows (the check-in, creating a tracker, first run) use `FocusLayout`.
  Everything else uses `Shell`.
- The DOM contract the preview harness relies on: `<html data-app>` says
  which side of the gate is showing; every screen's root is one
  `<main id="main" data-screen="<route-key>" tabIndex={-1}>` holding exactly
  one `h1` (`app/Screen.jsx` and `FocusScreen` render it); `[data-shell="app"]`
  marks Shell and FocusLayout, `[data-shell="signin"]` the signed-out pages;
  a screen still loading is `data-screen="loading"`.
- Each screen is its own lazy chunk under a per-layout `errorElement`, so one
  broken screen shows an error inside the layout and the rest keeps working.

## Overlays

Sheets (phone) and dialogs (desktop) are real overlays rendered in a portal
(`ui/Sheet`, `ui/Dialog`), not routes. App-wide ones (the log sheet, the Bluesky
composer preview) are opened through `app/overlays.js`; local ones are local
state in their screen. Toasts go through the kept `state/toastStore.js`.

## Verification

- `npm run build` must pass.
- `node scripts/check-checkin.mjs` (new, Phase 1) and the other check scripts
  pass.
- `node scripts/design/check-tokens.mjs` (new, P2.1): contrast of every token
  pair in both themes, and no hex outside `tokens.css`.
- The preview harness (`scripts/preview/shoot.mjs`) shoots each screen at phone
  and desktop sizes in light and dark; compare with `docs/design/artboards/png/`.
