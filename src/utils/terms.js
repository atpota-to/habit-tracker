// Accepting the terms (D-39) and the account's email address (D-40): the
// rules and every word the two surfaces say, pure, so
// scripts/check-terms.mjs holds them.
//
// The terms. An account is asked once per TERMS_VERSION (constants/legal.js),
// at launch, before first run and before the app. The server keeps each
// acceptance (sql/034) and says the newest in the session answer; the gate
// (app/gate.js) asks only on what this launch's own session check said, so
// an unknown (offline, a backend with nowhere to keep acceptances, a failed
// read) never holds anyone, and nothing comes up over a page already drawn.
//
// The email. Where the backend asks for it (ENABLE_EMAIL), the account's
// host is asked at sign-in to let the app read the account's address, and
// the server keeps it for notices about the account and the terms. Anything
// else by email (tips, news) goes only to someone who said yes, here or in
// Settings, and the choice starts as no. The address is never kept on the
// device: the sheet reads it each time it opens.
import { APP_NAME } from '../constants/app.js'
import { POLICY_DATE, PRIVACY_PATH, TERMS_PATH, TERMS_VERSION } from '../constants/legal.js'

/**
 * Is the account asked to accept the terms? `accepted`: the newest version
 * it had accepted when this launch asked (useAuth().termsAccepted), 0 for
 * none; anything but a whole number is unknown, and never due.
 */
export function termsDue(accepted, version = TERMS_VERSION) {
  return Number.isInteger(accepted) && accepted >= 0 && accepted < version
}

/** Has the account accepted an earlier version (so the words say they changed)? */
export const termsChanged = (accepted) => Number.isInteger(accepted) && accepted > 0

// The two pages, as the screen links them.
export const TERMS_LINKS = Object.freeze([
  Object.freeze({ id: 'terms', label: 'Terms of use', href: TERMS_PATH }),
  Object.freeze({ id: 'privacy', label: 'Privacy policy', href: PRIVACY_PATH }),
])

/**
 * The terms screen's words. `accepted` as termsDue takes it; `email`: this
 * backend keeps addresses (useAuth().contact.offered), so the screen says so
 * and offers the news choice. `read` is drawn with TERMS_LINKS in the two
 * `{…}` places.
 */
export function termsWords({ accepted = 0, email = false } = {}) {
  const changed = termsChanged(accepted)
  return {
    title: changed ? 'Updated terms and privacy' : 'Terms and privacy',
    read: changed
      ? `The {terms} and the {privacy} changed on ${POLICY_DATE}. Please read them before you go on.`
      : `${APP_NAME} has {terms} and a {privacy}. Please read them before you go on.`,
    publicRecords: 'What you track is saved as public records in your Atmosphere account, unless you keep it in a private space.',
    email: email ? `${APP_NAME} keeps the email address your account host shares with it, to reach you about your account and about changes to these terms.` : null,
    news: email ? `Also email me tips and news about ${APP_NAME}` : null,
    agree: 'By choosing Agree and continue, you agree to both, and confirm you’re 18 or older.',
    submit: 'Agree and continue',
    saving: 'Saving…',
  }
}

/** What the screen says when an acceptance wasn't kept (useAuth().acceptTerms's reason). */
export function termsFailure(reason) {
  return reason === 'offline'
    ? 'That didn’t reach the server. Check your connection and try again.'
    : 'That wasn’t saved. Try again.'
}

/** The Email row's value in Settings: `contact` is useAuth().contact. */
export function emailRowValue(contact) {
  if (!contact?.held) return 'No address yet'
  return contact.news ? 'Notices and news' : 'Notices only'
}

/**
 * The host's name for the sheet: the server the account signs in at
 * (the session's issuer), without its scheme, or null.
 */
export function hostName(issuer) {
  if (typeof issuer !== 'string' || !issuer) return null
  try {
    return new URL(issuer).host || null
  } catch {
    return null
  }
}

/**
 * The Email sheet's words for what loadEmail() answered (`email`: `{ address,
 * confirmed, news, granted }`) and the account's host (`issuer`).
 *   address    the address, or null
 *   lines      what to say under it, in order
 *   newsLabel  the one choice
 *   newsNote   under it while there is no address to send to, else null
 */
export function emailSheetWords(email, issuer) {
  const host = hostName(issuer)
  const lines = []
  if (email?.address) {
    lines.push(host ? `From your account at ${host}. Change it there.` : 'From your account’s host. Change it there.')
    if (email.confirmed === false) lines.push('Your host says this address isn’t confirmed yet.')
    lines.push(`${APP_NAME} uses it for notices about your account and about changes to its terms.`)
  } else if (email?.granted === false) {
    lines.push(`${APP_NAME} reads your address when you sign in. Sign out and in again to share it.`)
  } else if (email?.granted === true) {
    lines.push(host ? `${host} gave ${APP_NAME} no address for your account.` : `Your account’s host gave ${APP_NAME} no address.`)
  } else {
    lines.push(`${APP_NAME} has no address for your account yet.`)
  }
  return {
    address: email?.address || null,
    lines,
    newsLabel: `Email me tips and news about ${APP_NAME}`,
    newsNote: email?.address ? null : `Nothing is sent until ${APP_NAME} has your address.`,
  }
}

export const EMAIL_WORDS = Object.freeze({
  title: 'Email',
  checkingLabel: 'Checking your email settings',
  failed: 'Your email settings didn’t load.',
  offline: 'You’re offline. Your email settings load when you’re back online.',
  newsLegend: 'Email you get',
  newsFailed: 'That wasn’t saved. Try again.',
})
