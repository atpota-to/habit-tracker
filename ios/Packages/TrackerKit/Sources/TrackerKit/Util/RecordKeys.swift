// Deterministic record keys (docs/ios/port/01-model.md §3.3, §4.12): the day
// rkey of a number entry and the one-per-subject rkeys of follows, likes,
// blocks and challenge participants (`src/utils/tid.js`), and a check-in
// occurrence's `<id>-<YYYY-MM-DD>-<n>` (`src/utils/checkin.js`). One home for
// 04's `CheckinModel.occurrenceRkey`/`isValidCheckinId` and 03's
// `ReminderMath.occurrenceRkey` (00-conventions §5).

import Foundation

/// `base32Lower(sha256(utf8("\(trackerUri)|\(date)"))).prefix(13)`: one number
/// entry per (tracker, day), so re-logging a day upserts. A space tracker's
/// entries hash its space-form URI.
public func deterministicEntryRkey(trackerUri: String, date: String) -> String {
    deterministicRkey("\(trackerUri)|\(date)")
}

/// `base32Lower(sha256(utf8(input))).prefix(13)`: the first 65 bits of the
/// digest, 13 characters of `[a-z2-7]`.
public func deterministicRkey(_ input: String) -> String {
    String(Base32.encodeLower(SHA256.hash(Array(input.utf8))).prefix(13))
}

/// A follow's rkey: `deterministicRkey("\(myDid)|\(subjectDid)")`. Unfollowing
/// uses the held record's own rkey when there is one (another client may have
/// written it under any rkey); this is the fallback.
public func followRkey(myDid: String, subjectDid: String) -> String {
    deterministicRkey("\(myDid)|\(subjectDid)")
}

/// A block's rkey: the follow's formula over the blocked DID.
public func blockRkey(myDid: String, subjectDid: String) -> String {
    deterministicRkey("\(myDid)|\(subjectDid)")
}

/// A like's rkey: `deterministicRkey("\(myDid)|\(subjectUri)")`.
public func likeRkey(myDid: String, subjectUri: String) -> String {
    deterministicRkey("\(myDid)|\(subjectUri)")
}

/// A challenge participant's rkey: `deterministicRkey("\(myDid)|\(challengeUri)")`,
/// so joining again upserts.
public func participantRkey(myDid: String, challengeUri: String) -> String {
    deterministicRkey("\(myDid)|\(challengeUri)")
}

/// `checkin.js#isValidCheckinId`: a string matching `^[a-z0-9][a-z0-9-]{0,31}$`
/// (ASCII only), the record-key-safe prefix of every occurrence rkey.
public func isValidCheckinId(_ id: String?) -> Bool {
    guard let id else { return false }
    let bytes = Array(id.utf8)
    guard (1 ... 32).contains(bytes.count) else { return false }
    for (i, b) in bytes.enumerated() {
        let lowerOrDigit = (0x61 ... 0x7a).contains(b) || (0x30 ... 0x39).contains(b)
        guard lowerOrDigit || (i > 0 && b == UInt8(ascii: "-")) else { return false }
    }
    return true
}

/// `checkin.js#occurrenceRkey`: `"\(checkinId)-\(date)-\(n)"`, or nil unless the
/// id is valid, `date` is a real `YYYY-MM-DD` day (`2026-02-30` is not) and `n`
/// is 1…99. The longest is 46 characters.
///
/// The real-day rule is checkin.js's (and the backend's `push-schedule.js`).
/// The store's `startOccurrence` (02) checks only the shape
/// `^\d{4}-\d{2}-\d{2}$` and builds the string inline, so an impossible day
/// such as `2026-02-30` passes there and is nil here.
public func occurrenceRkey(checkinId: String?, date: String?, n: Int?) -> String? {
    guard let checkinId, let date, let n, isValidCheckinId(checkinId), isRealDay(date), (1 ... 99).contains(n)
    else { return nil }
    return "\(checkinId)-\(date)-\(n)"
}

/// `checkin.js#isDay`: `YYYY-MM-DD` (ASCII digits) naming a real proleptic
/// Gregorian day. Years 0000–0099 are not days: JS `new Date(y, …)` reads a
/// year below 100 as 1900 + y, so the round trip fails there too.
/// `CheckinModel.isDay` is this.
func isRealDay(_ s: String) -> Bool {
    guard let (year, month, day) = JSEpoch.isoDay(s), year >= 100, (1 ... 12).contains(month), day >= 1
    else { return false }
    let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
    let days = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]
    return day <= days
}
