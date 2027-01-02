// The few facts of the legal pages that the whole app asks for: their date,
// which terms an account is asked to accept and the pages' addresses
// (app/nav.js, utils/terms.js, hooks/useAuth.js). The pages' words are in
// constants/legal.js, which hands these on: an import of it from the shell
// brought every one of them into the app's first file, 40 KB.

// The date the pages take effect, printed at the top of Privacy and Terms:
// the day they went live. Move it on with every change to their words.
export const POLICY_DATE = 'January 6, 2027'

// Which terms an account is asked to accept (D-40): the app asks once, and
// the server keeps the version and POLICY_DATE with the acceptance
// (sql/034). Raise it only for a change people must agree to again (what
// they owe or give up, a new use of their data): everyone is then asked at
// their next launch. A rewording, or a change the pages only need to say,
// moves POLICY_DATE alone.
export const TERMS_VERSION = 1

export const PRIVACY_PATH = '/privacy'
export const TERMS_PATH = '/terms'
export const CONTACT_PATH = '/contact'
