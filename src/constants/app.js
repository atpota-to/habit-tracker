// The app's name and the sentences that say what it is, for every surface
// that names the app outside a screen: the PWA manifest (vite.config.js),
// index.html's <title>, apple-mobile-web-app-title, description and default
// link-preview tags (written there as %APP_NAME%, %APP_DESCRIPTION% and
// %APP_ORIGIN%, which vite.config.js's appWords plugin fills in for dev and
// build: index.html can't import), the link cards' wordmark (og/board.js), a
// page's tags (og/tags.js) and the share page (api/share.js). The screens read
// the name through src/screens/auth/Brand.jsx's APP_NAME, which re-exports
// this one.
//
// No imports and plain values only: Node, the Vite config and Vercel's edge
// bundle all import this file by a relative path.
//
// The name is decision D-14 (docs/design/decisions.md): Ethogram, at
// ethogram.app. screens/auth/Brand.jsx, screens/auth/authWords.js and
// utils/shareText.js (composed posts, link cards) re-export this APP_NAME.
// Three copies can't import it and are kept in step by hand: the backend's
// client_name (backend/lib/config.js, its own project), the iOS app's
// AppInfo.swift, and ui/shell/Sidebar.jsx's appName default (ui/ imports
// nothing outside itself; the shell passes it this name).

export const APP_NAME = 'Ethogram'

// The home-screen label under the icon (manifest short_name). Launchers cut
// it after about 12 characters; the same as the name while that fits.
export const APP_SHORT_NAME = APP_NAME

// How finished the app is, as a tag beside its name (screens/auth/Brand.jsx,
// the desktop sidebar) and a line in Settings' About section, the one place
// that says it on a phone once signed in, where the name isn't drawn. Empty
// takes both away. Never part of APP_NAME: the manifest, the link cards and
// what people share keep the plain name. The web only: the App Store turns
// down an app that calls itself a beta (docs/ios/app-review.md).
export const APP_STAGE = 'Beta'
export const APP_STAGE_LINE = APP_STAGE ? `${APP_NAME} is in beta, and parts of it may change.` : ''

// The landing's headline and lede (src/screens/landing/Landing.jsx), the
// default line wherever a share has no subtitle of its own.
export const APP_TAGLINE = 'Track anything in your life, alone or with friends.'
export const APP_DESCRIPTION = `${APP_TAGLINE} Your data lives in your own account.`

// The app's public address (D-14), for what has to name it in full with no
// request to read it from: index.html's default og:image (vite.config.js's
// appWords, where a build's VITE_APP_URL wins). No trailing slash.
export const APP_ORIGIN = 'https://ethogram.app'

// Where to write to us: the legal pages (constants/legal.js re-exports it)
// and what Delete account says when it can't go on.
export const CONTACT_EMAIL = 'contact@atpota.to'
