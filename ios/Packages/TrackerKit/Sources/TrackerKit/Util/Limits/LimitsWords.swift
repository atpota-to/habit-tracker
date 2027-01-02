// Every sentence about the free limits (D-43; `src/utils/limits.js`, "the
// words"), held to the web's by `Fixtures/limits.json`. None names a price or a
// way to pay: the Support sheet has those (24 §8).

import Foundation

public enum LimitsWords {
    private static func many(_ n: Int, _ one: String) -> String { "\(n) \(n == 1 ? one : one + "s")" }

    /// The button beside each, which opens the Support sheet.
    public static let support = SupportWords.title

    /// "Read only": what a tile says where its short text goes.
    public static let readOnlyShort = "Read only"

    /// `readOnlyWords`: under a tracker past the limit, and what is said when
    /// something would log to it.
    ///
    /// - Parameter name: where the screen isn't the tracker's own.
    public static func readOnly(_ n: Int, name: String? = nil) -> String {
        let name = JSText.trim(name ?? "")
        return "\(name.isEmpty ? "Read only" : "\(name) is read only"). You can keep \(many(n, "active tracker")) without supporting the app, "
            + "the oldest first. Archive older ones to use this one."
    }

    /// `trackersFullWords`: where a tracker would be made, or made active again,
    /// and there is no room.
    public static func trackersFull(_ room: LimitsRoom) -> String {
        let limit = room.limits?.trackers ?? 0
        let keep = "You can keep \(many(limit, "active tracker")) without supporting the app"
        return room.past > 0 ? "\(keep), and you have \(limit + room.past). Archive \(room.past + 1) to make room."
            : "\(keep). Archive one to make room."
    }

    /// `pastLimitWords`: at the top of Trackers while some are past the limit:
    /// how many, why, and the way out that costs nothing; "" with none.
    public static func pastLimit(_ room: LimitsRoom) -> String {
        guard let limits = room.limits, room.past > 0 else { return "" }
        let one = room.past == 1
        return "\(many(room.past, "tracker")) \(one ? "is" : "are") read only. You can keep \(many(limits.trackers ?? 0, "active tracker")) "
            + "without supporting the app, the oldest first. Archive \(one ? "an older one to use it" : "older ones to use them")."
    }

    /// `roomWords`: room for some, but not for all that was picked.
    static func room(_ left: Int) -> String {
        left > 0 ? "You can add \(left) more \(left == 1 ? "tracker" : "trackers") without supporting the app."
            : "You can’t add more trackers without supporting the app."
    }

    /// `roomNote`: said before anything is filled in when little is left, else "".
    public static func roomNote(_ left: Int?) -> String {
        guard let left, (1 ... 3).contains(left) else { return "" }
        return room(left)
    }

    /// `tooManyWords`: more picked than there is room for (first run, a new area).
    static func tooMany(_ picked: Int, left: Int) -> String {
        "You picked \(many(picked, "new tracker")). \(room(left))"
    }

    /// `tooManyWords` where `picked` new trackers don't fit `room`, else nil.
    public static func over(_ picked: Int, _ room: LimitsRoom) -> String? {
        guard let left = room.trackers, picked > left else { return nil }
        return tooMany(picked, left: left)
    }

    /// `boardsFullWords`: where a custom board would be made and there is no room.
    public static func boardsFull(_ n: Int) -> String {
        n > 0 ? "You can keep \(many(n, "custom board")) without supporting the app." : "Custom boards come with supporting the app."
    }

    /// `boardReadOnlyWords`: on a custom board past the limit.
    public static func boardReadOnly(_ n: Int) -> String { "View only. \(boardsFull(n))" }

    /// `supportWords`: what supporting gives, on the Support sheet.
    public static func pitch(_ limits: FreeLimits?) -> String {
        guard let limits else { return SupportWords.pitch }
        let more = [limits.trackers == nil ? nil : "active trackers", limits.boards == nil ? nil : "custom boards"].compactMap(\.self)
        return "Support pays for running the app. You can keep as many \(more.joined(separator: " and ")) as you like, "
            + "and a supporter badge shows beside your name."
    }

    /// `withoutSupportWords`: what there is without it, on the same sheet, and
    /// from when for support that ended lately; "" when nothing is limited.
    ///
    /// - Parameter day: prints the day the limits come back ("1 July").
    public static func without(_ reading: SupportReading?, now: Date, day: (Date) -> String) -> String {
        guard let reading, let limits = reading.limits, !reading.active else { return "" }
        let has = [
            limits.trackers.map { many($0, "active tracker") },
            limits.boards.map { $0 > 0 ? many($0, "custom board") : "no custom boards" },
        ].compactMap(\.self).joined(separator: " and ")
        guard let until = reading.graceEnds, now < until else { return "Without it you can keep \(has)." }
        return "\(ended(reading.via)) From \(day(until)) you can keep \(has), and the rest will be read only."
    }

    /// `endedWords`: what ended, support or what stood for it without paying.
    public static func ended(_ via: SupportReading.Via?) -> String {
        switch via {
        case .anisota: "Your Anisota membership has ended."
        case .grant: "Your full access has ended."
        case .invites: "The time you earned as a supporter has ended."
        case nil: "Your support has ended."
        }
    }
}
