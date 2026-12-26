// The app's name and the sentences that say what it is, for every surface
// that names the app outside a screen: the PWA manifest (vite.config.js),
// index.html's <title>, apple-mobile-web-app-title and description (written
// there as %APP_NAME% and %APP_DESCRIPTION%, which vite.config.js's appWords
// plugin fills in for dev and build: index.html can't import), the OG card's
// wordmark (api/og.js) and the share page (api/share.js). The screens read
// the name through src/screens/auth/Brand.jsx's APP_NAME, which re-exports
// this one.
//
// No imports and plain values only: Node, the Vite config and Vercel's edge
// bundle all import this file by a relative path.
//
// The name is the placeholder until decision D-14 picks one (spec §10.7,
// docs/design/decisions.md). Naming the app is an edit to this file:
// screens/auth/Brand.jsx, screens/auth/authWords.js and utils/shareText.js
// (composed posts, link cards) re-export this APP_NAME. The one copy left is
// ui/shell/Sidebar.jsx's appName default, since ui/ imports nothing outside
// itself; the shell passes it this name.

export const APP_NAME = '[App name]'

// The home-screen label under the icon (manifest short_name). Launchers cut
// it after about 12 characters; the same as the name while that fits.
export const APP_SHORT_NAME = APP_NAME

// The landing's headline and lede (src/screens/landing/Landing.jsx), the
// default line wherever a share has no subtitle of its own.
export const APP_TAGLINE = 'Check in once or twice a day. Track anything.'
export const APP_DESCRIPTION = `${APP_TAGLINE} Your data lives in your own account.`

// Where to write to us: the legal pages (constants/legal.js re-exports it)
// and what Delete account says when it can't go on.
export const CONTACT_EMAIL = 'contact@atpota.to'
