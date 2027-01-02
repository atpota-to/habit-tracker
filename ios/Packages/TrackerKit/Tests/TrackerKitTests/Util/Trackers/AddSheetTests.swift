// The sheet behind the tab bar's plus (web D-76): `AddSheet` against
// `src/utils/addSheet.js`'s own answers, written by
// `ios/Tools/export-trackerkit-data.mjs` into `add-sheet.json`
// (docs/ios/port/11-screens-home-checkin.md §2.20; check-add-sheet).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AddSheetTests {
    static let fixture: JSONObject = (try? TrackerJSON.decode(Fixtures.data("add-sheet.json")).objectValue) ?? [:]
    static let cal = PageBench.utc
    static let now = JSDate.parse(fixture["now"]?.stringValue, cal: cal) ?? .distantPast

    private static func rows(_ json: JSONValue?) -> [JSONObject] { (json?.arrayValue ?? []).compactMap(\.objectValue) }
    private static func strings(_ json: JSONValue?) -> [String] { (json?.arrayValue ?? []).compactMap(\.stringValue) }

    private static func tracker(_ key: String) throws -> TrackerRef {
        let o = try #require(fixture["trackers"]?.objectValue?[key]?.objectValue, "no tracker \(key)")
        let substrate = try #require(o["substrate"]?.stringValue)
        var t = PageBench.record(substrate, key, o["value"]?.objectValue ?? [:], did: "did:plc:me")
        #expect(t.uri == o["uri"]?.stringValue)
        t.overLimit = o["overLimit"]?.intValue
        return t
    }
    private static func entries(_ json: JSONValue?) -> [EntryRef] {
        rows(json).map { PageBench.entry($0["value"]?.objectValue ?? [:], rkey: $0["rkey"]?.stringValue ?? "") }
    }
    private static func tiles(_ trackers: [TrackerRef], _ entries: [String: [EntryRef]] = [:], config: CheckinsValue? = nil,
                              running: RunningClock? = nil, order: [String] = [], device: HealthDeviceEntry? = nil) -> [AddTile] {
        AddSheet.tiles(trackers: trackers, entriesByTracker: entries, config: config, running: running, order: order, now: now, cal: cal,
                       locale: PageBench.en, device: { _ in device })
    }
    private static func tile(_ key: String) throws -> AddTile { try #require(tiles([tracker(key)]).first, "no tile for \(key)") }

    /// A tile as the web's module says one.
    private static func json(_ tile: AddTile?) -> JSONValue {
        guard let tile else { return .null }
        let mark: JSONValue = switch tile.mark {
        case nil: .null
        case .text(let text)?: ["text": .string(text)]
        case .ring?: ["icon": "ring"]
        case .play?: ["icon": "play"]
        case .stop?: ["icon": "stop"]
        case .check?: ["icon": "check"]
        }
        var o: JSONObject = ["uri": .string(tile.uri), "name": .string(tile.name), "press": .string(tile.press.rawValue)]
        o["step"] = tile.step.map(JSONValue.int) ?? .null
        o["mark"] = mark
        o["label"] = .string(tile.label)
        o["settled"] = .bool(tile.settled)
        return .object(o)
    }

    // MARK: What a press does

    @Test func eachTrackerDoesWhatTheWebsDoes() throws {
        let rows = Self.rows(Self.fixture["presses"])
        #expect(rows.count == 110)
        for row in rows {
            let key = try #require(row["tracker"]?.stringValue), t = try Self.tracker(key)
            let running = try row["running"]?.stringValue.map { RunningClock(trackerUri: try Self.tracker($0).uri, startedAt: "2026-10-18T19:00:00.000Z") }
            let tile = Self.tiles([t], [t.uri: Self.entries(row["entries"])], running: running).first
            #expect(Self.json(tile) == row["tile"], "\(key) \(row["entries"] ?? .null) \(row["running"] ?? .null)")
            #expect((tile?.press.logsAtOnce ?? false) == row["atOnce"]?.boolValue)
        }
    }

    /// Every tile of the preview accounts, in order.
    @Test func wholeAccounts() throws {
        let accounts = try #require(Self.fixture["accounts"]?.objectValue)
        #expect(accounts.count == 6)
        for (variant, tiles) in accounts {
            let account = try PageAccount.load(variant)
            let mine = Self.tiles(account.trackers, account.entriesByTracker, config: account.config)
            #expect(mine.map { Self.json($0) } == tiles.arrayValue, "\(variant)")
            #expect(mine.allSatisfy { $0.label.contains($0.name) }, "a button's name holds the word under it")
        }
    }

    /// One Apple Health fills in takes nothing by hand (C-8).
    @Test func aTrackerHealthFillsInHasNone() throws {
        let water = try Self.tracker("water")
        let reads = HealthDeviceEntry(localLink: ["metric": "distanceWalkingRunning", "direction": "read"])
        #expect(Self.tiles([water]).count == 1)
        #expect(Self.tiles([water], device: reads).isEmpty)
    }

    // MARK: Their order

    @Test func theOrderHolds() throws {
        let orders = try #require(Self.fixture["orders"]?.objectValue)
        let trackers = try Self.strings(orders["trackers"]).map(Self.tracker)
        let logged = try #require(orders["entriesByTracker"]?.objectValue)
        let entries = Dictionary(uniqueKeysWithValues: logged.map { ($0, Self.entries($1)) })
        let config = CheckinsValue(raw: try #require(orders["config"]?.objectValue))
        let rows = Self.rows(orders["rows"])
        #expect(rows.count == 5)
        for row in rows {
            let order = try Self.strings(row["order"]).map { try Self.tracker($0).uri }
            let tiles = Self.tiles(trackers, row["logged"]?.boolValue == true ? entries : [:], config: row["checkins"]?.boolValue == true ? config : nil,
                                   order: order)
            #expect(tiles.map { String($0.uri.split(separator: "/").last ?? "") } == Self.strings(row["tiles"]), "\(row)")
            #expect(AddSheet.shown(tiles, more: true).count == row["withMore"]?.intValue)
            #expect(AddSheet.shown(tiles, more: false).count == row["without"]?.intValue)
        }
        #expect(Self.tiles([]).isEmpty)
    }

    // MARK: Words

    @Test func theWords() throws {
        let words = try #require(Self.fixture["words"]?.objectValue)
        #expect(words == ["open": .string(AddSheet.Words.open), "title": .string(AddSheet.Words.title), "start": .string(AddSheet.Words.start),
                          "more": .string(AddSheet.Words.more), "moreLabel": .string(AddSheet.Words.moreLabel), "undo": .string(AddSheet.Words.undo)])
        let starts = try #require(Self.fixture["starts"]?.objectValue)
        for (key, groups, own) in [("own", true, true), ("groups", true, false), ("none", false, false)] {
            #expect(AddSheet.starts(groups: groups).map { [$0.rawValue, $0.label(own: own)] } == (starts[key]?.arrayValue ?? []).map(Self.strings), "\(key)")
        }
    }

    @Test func whatALogAtOnceSays() throws {
        let rows = Self.rows(Self.fixture["logged"])
        #expect(rows.count == 21)
        for row in rows {
            let key = try #require(row["tracker"]?.stringValue)
            let said = try AddSheet.loggedWords(Self.tile(key), Self.tracker(key), total: row["total"]?.intValue, locale: PageBench.en)
            #expect(said == row["words"]?.stringValue, "\(key) \(row["total"] ?? .null)")
        }
        // A tracker that has gone meanwhile still reads.
        #expect(try AddSheet.loggedWords(Self.tile("water"), nil, total: 4, locale: PageBench.en) == "Added 1 to Water, 4 today")
    }

    // MARK: Undo

    @Test func whatUndoWrites() throws {
        let rows = Self.rows(Self.fixture["undo"])
        #expect(rows.count == 140)
        for row in rows {
            let key = try #require(row["tracker"]?.stringValue)
            let undo = AddSheet.undo(try Self.tile(key), before: row["before"]?.intValue, now: row["now"]?.intValue)
            let said: JSONValue = switch undo {
            case nil: .null
            case .clear?: ["action": "clear"]
            case .set(let value)?: ["action": "set", "value": .int(value)]
            case .step(let step)?: ["action": "step", "step": .int(step)]
            }
            #expect(said == row["undo"], "\(key) \(row["before"] ?? .null) \(row["now"] ?? .null)")
        }
    }
}
