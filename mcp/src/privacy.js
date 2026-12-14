// Private and off-your-profile columns (D-26, P8.3), as this server reads
// them. A dataset column's #field may carry `visibility`: 'public' |
// 'unlisted' | 'private' (absent or unknown = public, as the app reads it in
// src/utils/fieldPrivacy.js#ownFieldVisibility).
//
//   UNLISTED  the value is in the public entry, only kept off the app's
//             broadcast surfaces: logged and read here as usual.
//   PRIVATE   the app keeps the value in a separate record in the user's
//             private space (atproto Spaces), never in the public entry.
//             This server reads and writes only the public repo, so it can't
//             log a private value (`log_row` refuses one rather than make it
//             public) and never returns one (`get_entries` holds only what
//             the public entry holds, and names the columns it can't read).
//
// Dependency-free on purpose: scripts/check-you.mjs imports it without
// mcp/node_modules.

/** Is this #field kept in the user's private space? */
export function isPrivateColumn(def) {
  return def?.visibility === 'private'
}

/** What list_trackers adds to a column: `{ visibility: 'private', loggable: false }`, `{ visibility: 'unlisted' }`, or `{}` (public). */
export function columnPrivacy(def) {
  if (isPrivateColumn(def)) return { visibility: 'private', loggable: false }
  if (def?.visibility === 'unlisted') return { visibility: 'unlisted' }
  return {}
}

/** Throws when `def` is a private column: log_row never writes its value into the public entry. */
export function refusePrivateColumn(def, key, trackerName) {
  if (!isPrivateColumn(def)) return
  throw new Error(
    `Field "${key}" on "${trackerName}" is private: its values are kept in the user's private space, which this server can't write. Leave it out; it can be logged in the app.`,
  )
}

/** The keys of a dataset's private columns, in schema order ([] when none). */
export function privateColumnKeys(fields) {
  return (Array.isArray(fields) ? fields : [])
    .filter((f) => f && typeof f.key === 'string' && f.key && isPrivateColumn(f))
    .map((f) => f.key)
}
