// Accepting the terms (D-40), and what that step says about the account's
// email address (D-41): the rules and every word the step says, pure, so
// scripts/check-terms.mjs holds them.
//
// The terms. An account is asked once per TERMS_VERSION (constants/legal.js),
// at launch, before first run and before the app. The server keeps each
// acceptance (sql/034) and says the newest in the session answer; the gate
// (app/gate.js) asks only on what this launch's own session check said, so
// an unknown (offline, a backend with nowhere to keep acceptances, a failed
// read) never holds anyone, and nothing comes up over a page already drawn.
// A launch that opened on the saved session (hooks/useAuth.js#opensAhead) has
// its page up when the answer comes, so terms due after all are asked for at
// the next launch.
//
// The email. Where the backend asks for it (ENABLE_EMAIL), the account's
// host is asked at sign-in to let the app read the account's address, and
// the server keeps it for notices about the account and the terms. The
// newsletter and email notifications go only to someone who turned them on:
// the newsletter by the tick here, both in Settings (utils/youSettings.js,
// hooks/useEmailChoices.js), and each starts off.
import { APP_NAME } from '../constants/app.js'
import { POLICY_DATE, PRIVACY_PATH, TERMS_PATH, TERMS_VERSION } from '../constants/legalFacts.js'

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
 * backend keeps addresses (useAuth().contact.offered), so the screen says
 * so; `held`: it keeps one for this account (contact.held), so there is
 * somewhere to send the newsletter and the screen offers its tick. `read` is
 * drawn with TERMS_LINKS in the two `{…}` places.
 */
export function termsWords({ accepted = 0, email = false, held = false } = {}) {
  const changed = termsChanged(accepted)
  return {
    title: changed ? 'Updated terms and privacy' : 'Terms and privacy',
    read: changed
      ? `The {terms} and the {privacy} changed on ${POLICY_DATE}. Please read them before you go on.`
      : `${APP_NAME} has {terms} and a {privacy}. Please read them before you go on.`,
    publicRecords: 'What you track is saved as public records in your Atmosphere account, unless you keep it in a private space.',
    email: email ? `${APP_NAME} keeps the email address your account host shares with it, to reach you about your account and about changes to these terms.` : null,
    news: email && held ? `Also email me the newsletter: tips and news about ${APP_NAME}` : null,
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
