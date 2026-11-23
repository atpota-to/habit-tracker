import Foundation
import Testing
import TrackerKit

/// Reads `js-model-enums.json`: the lists the web's own code has for the
/// enums no lexicon declares, and `kinds.js#hasActiveGoal` and
/// `images.js#imageCid` of whole and broken values, written by
/// `ios/Tools/trackerkit-data/enums.mjs` (Fixtures/README.md). Not a suite;
/// `EnumsTests` and `DefLensTests` read it.
struct JSEnumsFixture: Decodable {
    var substrateOrder: [String]
    var inputMethods: [String: [String]]
    var inputMethodMeta: [String]
    var goalTypes: [String]
    var goalsOffered: [String]
    var reachAggs: [String]
    var shareTriggers: [String]
    var destinations: [String]
    var widgetTypes: [String]
    var widgetPeriods: [String]
    var widgetStats: [String]
    var widgetAggregations: [String]
    var widgetBases: [String]
    var engagementModes: [String]
    var scheduleKinds: [String]
    var activeGoal: [ActiveGoal]
    var blobCid: [Blob]
    var coerced: [Coerced]

    /// `hasActiveGoal({ value })` for a tracker's `value`.
    struct ActiveGoal: Decodable {
        var value: JSONObject
        var active: Bool
    }

    /// `imageCid({ image: blob })`, where it is null or the text the ref
    /// holds.
    struct Blob: Decodable {
        var blob: JSONValue
        var cid: String?
    }

    /// A blob whose ref is truthy and is not a CID: `js` is what the JS
    /// made of it.
    struct Coerced: Decodable {
        var blob: JSONValue
        var js: JSONValue
    }

    static func load() throws -> JSEnumsFixture {
        try JSCoreFixture.load("js-model-enums")
    }
}
