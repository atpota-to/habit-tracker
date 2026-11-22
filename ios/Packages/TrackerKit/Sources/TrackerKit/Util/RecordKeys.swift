// The record keys that are worked out, not drawn (01 §3.3, §4.12):
// utils/tid.js#deterministicEntryRkey and #deterministicRkey, and
// utils/checkin.js#occurrenceRkey and #isValidCheckinId. A TID is `TID.swift`.

// MARK: - Hashed keys

/// tid.js#deterministicRkey: the first 13 characters (65 bits) of the
/// lowercase base32 of SHA-256 of `input`'s UTF-8. Writing the same logical
/// record again lands on the same key, so it replaces and never duplicates.
///
/// The bytes are the string's own: two spellings of one letter ("é" and
/// "e" + U+0301) are two keys, as in the JS. The JS is async only because
/// WebCrypto is.
public func deterministicRkey(_ input: String) -> String {
    String(Base32.encodeLower(SHA256.hash(Array(input.utf8))).prefix(13))
}

/// tid.js#deterministicEntryRkey: the key of a number tracker's entry for
/// one day, `deterministicRkey("<trackerUri>|<date>")`. One entry a tracker
/// a day: logging the day again writes over it.
///
/// For a tracker in a space, `trackerUri` is its space-form URI. Time, list,
/// dataset and game entries never use this: they append with a TID.
public func deterministicEntryRkey(trackerUri: String, date: String) -> String {
    deterministicRkey("\(trackerUri)|\(date)")
}

/// A follow's key, `deterministicRkey("<myDid>|<subjectDid>")`: one follow
/// per person (trackerStore.js#followUser).
public func followRkey(myDid: String, subjectDid: String) -> String {
    deterministicRkey("\(myDid)|\(subjectDid)")
}

/// A block's key: the same formula as a follow's, in its own collection
/// (trackerStore.js#blockUser).
public func blockRkey(myDid: String, subjectDid: String) -> String {
    deterministicRkey("\(myDid)|\(subjectDid)")
}

/// A like's key, `deterministicRkey("<myDid>|<subjectUri>")`: one like per
/// record (trackerStore.js#likeSubject).
public func likeRkey(myDid: String, subjectUri: String) -> String {
    deterministicRkey("\(myDid)|\(subjectUri)")
}

/// A challenge participant's key, `deterministicRkey("<myDid>|<challengeUri>")`:
/// joining again replaces the record (trackerStore.js#joinChallenge).
public func participantRkey(myDid: String, challengeUri: String) -> String {
    deterministicRkey("\(myDid)|\(challengeUri)")
}

// MARK: - Check-in occurrences

/// checkin.js#isValidCheckinId, JS `/^[a-z0-9][a-z0-9-]{0,31}$/`: 1 to 32 of
/// a-z, 0-9 and `-`, not starting with `-`. A check-in's id is the start of
/// every key its occurrences have.
public func isValidCheckinId(_ id: String) -> Bool {
    let bytes = id.utf8
    guard (1...32).contains(bytes.count) else { return false }
    for (i, byte) in bytes.enumerated() {
        let letterOrDigit = (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "z")) || JSTime.isDigit(byte)
        guard letterOrDigit || (i > 0 && byte == UInt8(ascii: "-")) else { return false }
    }
    return true
}

/// checkin.js#occurrenceRkey: `<checkinId>-<date>-<n>`, the key of one
/// occurrence of a check-in. Nil when a part is not valid, so a key that
/// could not be read back is never written: the id by `isValidCheckinId`,
/// `date` a real `YYYY-MM-DD` day (`2026-02-30` is not one), `n` 1...99.
///
/// The same rule as the server's (backend/lib/push-schedule.js). The store's
/// `startOccurrence` checks the date's shape only (`LocalDay.isValid`), so
/// it does not go through this.
public func occurrenceRkey(checkinId: String, date: String, n: Int) -> String? {
    guard isValidCheckinId(checkinId), isCalendarDay(date), (1...99).contains(n) else { return nil }
    return "\(checkinId)-\(date)-\(n)"
}

/// checkin.js#isDay without its time zone: `YYYY-MM-DD` in ASCII digits
/// that names a day the calendar has.
///
/// The JS builds `new Date(y, m, d, 12)` and reads it back. A year below 100
/// comes back as 19xx there, so no day before the year 100 passes. Noon is
/// never skipped by a change of clocks, so the zone only matters for a day
/// a zone left out whole (30 December 2011 in Apia), which is a day here.
func isCalendarDay(_ day: String) -> Bool {
    guard LocalDay.isValid(day) else { return false }
    let bytes = Array(day.utf8)
    guard let year = JSTime.number(bytes, 0, 4), let month = JSTime.number(bytes, 5, 2),
          let dayOfMonth = JSTime.number(bytes, 8, 2)
    else { return false }
    return year >= 100 && (1...12).contains(month) && dayOfMonth >= 1 && dayOfMonth <= JSTime.daysInMonth(year, month)
}
