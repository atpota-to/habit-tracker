// docs/ios/port/05-utils-trackers.md §5.3, who can see a form's column (D-26):
// what a column offers and says, what a choice stores, and which columns
// follow the tracker. `scripts/check-tracker-form.mjs`'s "private fields"
// groups, computed by Node 22, `TZ=Europe/London`, en-US. A metric's reading
// line and its first target are in `MetricFormTests`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerFormColumnsTests {
    typealias X = FormsFixture
    typealias F = TrackerForm

    private static let hr = FieldDraftRow(js: ["id": "r", "key": "hr", "label": "Heart rate", "type": "number"])
    private func row(_ v: FieldVisibility?) -> FieldDraftRow {
        var out = Self.hr
        out.visibility = v?.rawValue
        return out
    }
    private func fields(_ o: JSONObject?) -> [JSONObject] { o?["fields"]?.arrayValue?.compactMap(\.objectValue) ?? [] }

    // MARK: - What a Save writes

    @Test func aFormKeepsItsColumnsVisibility() {
        let ride = X.rideOf(), d = X.draft(ride)
        #expect(d.config.fields?.map(\.visibility) == [nil, nil, "private", "unlisted"])
        #expect(X.built(d)["fields"] == ride.value["fields"])
        #expect(X.patch(d, d, ride, count: 5) == RecordPatch())
        // In a space every column is private already; a game's rounds have none.
        var inSpace = d
        inSpace.space = StoreVectors.personal
        #expect(fields(X.built(inSpace)).allSatisfy { $0["visibility"] == nil })
        let game = TrackerDraft(#"{"substrate":"game","inputMethod":"scorecard","name":"Darts","config":{"format":"versus","roundFields":[{"id":"g","key":"","label":"Score","type":"number","visibility":"private"}]}}"#)
        #expect(X.built(game)["roundFields"]?.arrayValue?.first?.objectValue?["visibility"] == nil)
        // A new form writes the two that aren't Public.
        let made = X.pick(.form).with("""
        {"name":"Ride","config":{"fields":[{"id":"a","key":"","label":"Distance","type":"number","visibility":"public"},
          {"id":"b","key":"","label":"Heart rate","type":"number","visibility":"private"},{"id":"c","key":"","label":"Calories","type":"number","visibility":"unlisted"}]}}
        """)
        #expect(fields(X.built(made)).map { $0["visibility"] } == [nil, "private", "unlisted"])
        let plain = X.rideOf([:])
        #expect(X.built(X.draft(plain))["fields"] == plain.value["fields"])
        for id in OnboardingPresets.order {
            let record = Drafts.presetFields(OnboardingPresets.preset(id), now: X.nowM, system: .metric, cal: X.cal)
            #expect(fields(record).allSatisfy { $0["visibility"] == nil }, "\(id)")
        }
    }

    @Test func aLoggedColumnsVisibilityStaysOpen() {
        let ride = X.rideOf(), d = X.draft(ride)
        #expect(F.locks(for: ride, count: 7).fieldKeys.contains("hr"))
        var edited = d
        edited.config.fields = d.config.fields?.map {
            switch $0.key {
            case "hr": F.withColumnVisibility($0, .public)
            case "distance": F.withColumnVisibility($0, .unlisted)
            default: $0
            }
        }
        let patch = X.patch(d, edited, ride, count: 7)
        #expect(patch.values["fields"] == X.rideOf(["distance": "unlisted", "kcal": "unlisted"]).value["fields"])
        #expect(F.draftChanged(d, edited, system: .metric))
        #expect(F.previewTracker(ride, edited, fields: patch).value["fields"] == patch.values["fields"])
        var hidden = d
        hidden.config.fields = d.config.fields?.map { $0.key == "moving" ? F.withColumnVisibility($0, .private) : $0 }
        #expect(fields(X.patch(d, hidden, ride, count: 7).values).first { $0["key"] == "moving" }?["visibility"] == "private")
    }

    // MARK: - What a column offers

    private func choice(_ v: FieldVisibility?, _ tracker: TrackerVisibility?, inSpace: Bool = false, offered: Bool = true,
                        stored: FieldVisibility? = nil) -> ColumnChoice? {
        F.columnVisibilityChoice(row(v), visibility: tracker, inSpace: inSpace, privateOffered: offered, stored: stored)
    }

    @Test func whatAColumnOffers() throws {
        let three: [FieldVisibility] = [.public, .unlisted, .private]
        let open = try #require(choice(nil, .public))
        #expect(open.options.map(\.id) == three && open.value == .public && !open.unavailable)
        #expect(open.options.map(\.word) == ["Public", "Off your profile", "A private space"])
        let noSpaces = choice(nil, .public, offered: false)
        #expect(noSpaces?.options.map(\.id) == [.public, .unlisted] && noSpaces?.value == .public)
        // Never more visible than its tracker, and one choice is no choice.
        let off = choice(nil, .unlisted)
        #expect(off?.options.map(\.id) == [.unlisted, .private] && off?.value == .unlisted)
        #expect(choice(nil, .unlisted, offered: false) == nil && choice(nil, nil, offered: false) == nil)
        // Stored private where spaces don't work: kept, unavailable.
        let held = try #require(choice(.private, .public, offered: false))
        #expect(held.options.map(\.id) == three && held.value == .private && held.unavailable && held.options[2].unavailable)
        let moved = choice(nil, .public, offered: false, stored: .private)
        #expect(moved?.options.map(\.id) == three && moved?.value == .public && moved?.unavailable == false)
        #expect(choice(.private, .public, inSpace: true) == nil && choice(nil, nil, inSpace: true) == nil)
        #expect(choice(.unlisted, .public)?.value == .unlisted)
        let kept = choice(.private, .unlisted)
        #expect(kept?.value == .private && kept?.options.map(\.id) == [.unlisted, .private])
        #expect(F.columnVisibilityChoice(nil, visibility: .public, privateOffered: true) == nil)
    }

    @Test func aChoiceMade() {
        let r = Self.hr, p = F.withColumnVisibility(r, .private)
        #expect(p.visibility == "private" && F.withColumnVisibility(r, .unlisted).visibility == "unlisted")
        #expect(F.withColumnVisibility(r, .public) == r && F.withColumnVisibility(p, .public) == r && F.withColumnVisibility(p, .private) == p)
        // There and back in settings leaves nothing to save.
        func pick(_ row: FieldDraftRow, _ v: FieldVisibility, _ tracker: TrackerVisibility, stored: FieldVisibility?) -> FieldDraftRow {
            F.pickColumnVisibility(row, v, visibility: tracker, privateOffered: true, stored: stored)
        }
        #expect(pick(r, .private, .unlisted, stored: .public) == p)
        #expect(pick(p, .unlisted, .unlisted, stored: .public) == r)
        #expect(pick(r, .unlisted, .unlisted, stored: nil).visibility == "unlisted")
        #expect(pick(r, .unlisted, .public, stored: .public).visibility == "unlisted")
        #expect(pick(p, .public, .public, stored: .public) == r)
    }

    // MARK: - What it says

    @Test func aColumnsWords() throws {
        let words = F.columnVisibility
        #expect(words.count == 3 && words[.public]?.title == "Public" && words[.unlisted]?.title == "Off your profile")
        let hidden = try #require(words[.private]), unlisted = try #require(words[.unlisted])
        #expect(hidden.title == "A private space" && words[.public]?.description == F.visibility["public"]?.description)
        #expect(unlisted.description.contains("still in the public record"))
        #expect(hidden.description.contains("Its name and goal stay in the public record."))
        for w in words.values { #expect(!"\(w.title) \(w.description)".contains("\u{2014}") && !w.description.lowercased().contains("encrypt")) }

        #expect(F.columnChoiceWords(.public, chosen: true) == "" && F.columnChoiceWords(.public) == "")
        #expect(F.columnChoiceWords(.unlisted, chosen: true) == unlisted.description && F.columnChoiceWords(.unlisted) == "")
        #expect(F.columnChoiceWords(.private, chosen: true) == "\(hidden.description) \(SpaceCopy.notEncrypted)")
        #expect(F.columnChoiceWords(.private) == SpaceCopy.notEncrypted)
        #expect(F.columnUnavailableNote == "Private spaces aren’t available here, so its values can’t be logged on this device.")
    }

    @Test func whatStaysWhereItWas() {
        func note(_ from: FieldVisibility?, _ to: FieldVisibility, _ rows: Int = 0, _ name: String = "") -> String {
            F.columnMovedNote(from: from, to: to, rows: rows, name: name)
        }
        let into = "The 15 rows already logged keep their Distance in the public record. Editing a row moves its Distance to your private space."
        #expect(note(.public, .private, 15, "Distance") == into && note(.unlisted, .private, 15, "  Distance  ") == into)
        let out = "The 15 rows already logged keep their Heart rate in your private space. Editing a row puts its Heart rate in the public record."
        #expect(note(.private, .public, 15, "Heart rate") == out && note(.private, .unlisted, 15, "Heart rate") == out)
        #expect(note(.public, .private, 1, "Distance")
            == "The row already logged keeps its Distance in the public record. Editing it moves its Distance to your private space.")
        #expect(note(.private, .public, 1, "Heart rate")
            == "The row already logged keeps its Heart rate in your private space. Editing it puts its Heart rate in the public record.")
        #expect(note(.private, .unlisted, 1)
            == "The row already logged keeps its value in your private space. Editing it puts its value in the public record.")
        #expect(note(.public, .private, 0, "Distance")
            == "Rows already logged keep their Distance in the public record. Editing a row moves its Distance to your private space.")
        #expect(note(.public, .private, 15)
            == "The 15 rows already logged keep their values in the public record. Editing a row moves its value to your private space.")
        #expect(note(.public, .private, 1)
            == "The row already logged keeps its value in the public record. Editing it moves its value to your private space.")
        #expect(note(.public, .unlisted, 15, "Calories") == "Rows already logged keep their values where they are.")
        #expect(note(.unlisted, .public, 15) == F.columnMovedNote)
        #expect(note(nil, .unlisted, 15) == "Rows already logged keep their values where they are until you edit one.")
        #expect(note(nil, .private).hasPrefix("Rows already logged keep their values in the public record."))
        #expect(note(nil, .public) == F.columnMovedUnknown && note(.private, .private) == F.columnMovedUnknown)
    }

    // MARK: - Private columns, and those that follow

    @Test func aDraftsPrivateColumns() {
        func keys(_ d: TrackerDraft) -> [JSONValue?] { F.privateColumns(d, system: .metric).map { $0["key"] } }
        let d = X.draft(X.rideOf())
        #expect(keys(d) == ["hr"])
        var inSpace = d
        inSpace.space = StoreVectors.personal
        #expect(keys(inSpace).isEmpty && keys(X.draft(X.rideOf([:]))).isEmpty && keys(.empty).isEmpty)
        #expect(keys(X.pick(.game).with(#"{"config":{"roundFields":[{"id":"x","label":"S","type":"number","visibility":"private"}]}}"#)).isEmpty)
        // A row without a name is no column.
        var blank = d
        blank.config.fields?.append(FieldDraftRow(js: ["id": "n", "key": "", "label": "", "type": "number", "visibility": "private"]))
        #expect(keys(blank) == ["hr"])
    }

    @Test func theColumnsThatFollowTheTracker() {
        let calories = FieldDraftRow(js: ["id": "b", "key": "cal", "label": "Calories", "type": "number", "visibility": "unlisted"])
        let power = FieldDraftRow(js: ["id": "c", "key": "pw", "label": "Power", "type": "number", "visibility": "private"])
        let blank = FieldDraftRow(js: ["id": "d", "key": "", "label": "  ", "type": "number"])
        func follow(_ rows: [FieldDraftRow], _ v: TrackerVisibility?, inSpace: Bool = false, offered: Bool = true) -> [String] {
            F.columnsFollowingTracker(rows, visibility: v, inSpace: inSpace, privateOffered: offered)
        }
        #expect(follow([Self.hr, calories, power, blank], .unlisted) == ["Heart rate"])
        #expect(follow([Self.hr, F.withColumnVisibility(calories, .public)], .unlisted) == ["Heart rate", "Calories"])
        #expect(follow([Self.hr], .unlisted, offered: false) == [] && follow([Self.hr], .public) == [])
        #expect(follow([Self.hr], .unlisted, inSpace: true) == [] && follow([Self.hr], nil) == ["Heart rate"] && follow([], .unlisted) == [])
        // One moved to Off your profile has a choice of its own.
        let moved = F.pickColumnVisibility(F.withColumnVisibility(Self.hr, .private), .unlisted, visibility: .unlisted, privateOffered: true, stored: .private)
        #expect(follow([moved], .unlisted) == [])

        func words(_ names: [String], _ v: TrackerVisibility? = .public) -> String { F.columnsFollowWords(names, visibility: v) }
        #expect(words(["Heart rate"]) == "Heart rate will be public too.")
        #expect(words(["Heart rate", "Calories"]) == "Heart rate and Calories will be public too.")
        #expect(words(["A", "B", "C"]) == "A, B and C will be public too." && words(["A", "B", "C", "D"]) == "Four columns will be public too.")
        #expect(words(["A"], .unlisted) == "" && words(["A"], nil) == "" && words([]) == "")
    }
}
