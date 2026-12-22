// Check-ins, the pure model (docs/ios/port/04-utils-core.md §3.11;
// `src/utils/checkin.js`). So far the two values the device store holds
// (00 §9 C-37): what one check-in keeps on this device alone.

import Foundation

/// A random check-in's window, as `HH:MM` times: `{ from, to }`. The model's
/// `{ start, end }` spelling is read too.
public struct CheckinWindow: Sendable, Hashable, Codable {
    public var from: String?
    /// Earlier than `from`: the window runs past midnight.
    public var to: String?

    public init(from: String?, to: String?) {
        self.from = from
        self.to = to
    }

    private enum Key: String, CodingKey { case from, to, start, end }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        let start = try c.decodeIfPresent(String.self, forKey: .from) ?? c.decodeIfPresent(String.self, forKey: .start)
        let end = try c.decodeIfPresent(String.self, forKey: .to) ?? c.decodeIfPresent(String.self, forKey: .end)
        self.init(from: start, to: end)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encodeIfPresent(from, forKey: .from)
        try c.encodeIfPresent(to, forKey: .to)
    }
}

/// One check-in's settings on this device (`state/checkinDevice.js`): its
/// clock times, its random window, and whether this device reminds you.
public struct CheckinDevice: Sendable, Hashable, Codable {
    public var times: [String]?
    public var window: CheckinWindow?
    public var remind: Bool?

    public init(times: [String]? = nil, window: CheckinWindow? = nil, remind: Bool? = nil) {
        self.times = times
        self.window = window
        self.remind = remind
    }
}
