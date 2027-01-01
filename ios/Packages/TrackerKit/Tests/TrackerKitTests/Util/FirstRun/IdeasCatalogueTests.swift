// The ideas catalogue (D-60): a goal for the year, each idea's note, first
// run's chips and groups, New tracker's idea lines and the area templates,
// against the web's own answers, written by
// `ios/Tools/export-trackerkit-data.mjs` into `ideas.json`
// (check-presets.mjs, check-welcome.mjs, check-areas.mjs).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct IdeasCatalogueTests {
    static let fixture: JSONObject = (try? TrackerJSON.decode(Fixtures.data("ideas.json")).objectValue) ?? [:]
    static func rows(_ key: String) -> [JSONObject] { (fixture[key]?.arrayValue ?? []).compactMap(\.objectValue) }
    static func strings(_ value: JSONValue?) -> [String] { (value?.arrayValue ?? []).compactMap(\.stringValue) }

    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let us = Locale(identifier: "en_US")
    static let systems: [(name: String, system: UnitSystem)] = [("metric", .metric), ("imperial", .imperial)]
    static func viewer(_ system: UnitSystem) -> UnitsViewer { UnitsViewer(system: system, did: StoreVectors.me) }
    static func at(_ iso: JSONValue?) -> Date { JSDate.parse(iso?.stringValue, cal: cal) ?? .distantPast }

    // MARK: A goal for the year

    @Test func theFixtureIsWhole() {
        #expect(Self.rows("days").count == 15 && Self.rows("goals").count == 35 && Self.rows("chips").count == 15)
        #expect(Self.rows("groups").count == 23 && Self.rows("templates").count == 25 && Self.rows("kinds").count == 13)
        #expect((Self.fixture["notes"]?.objectValue ?? [:]).count == OnboardingPresets.order.count)
    }

    @Test func thePlanOfADay() {
        for row in Self.rows("days") {
            let plan = YearGoal.plan(now: Self.at(row["now"]), cal: Self.cal)
            let want = row["plan"]?.objectValue ?? [:]
            let where_ = Comment(rawValue: row["nowLocal"]?.stringValue ?? "")
            #expect(plan.year == want["year"]?.intValue && plan.start == want["start"]?.stringValue, where_)
            #expect(plan.end == want["end"]?.stringValue && .bool(plan.next) == want["next"], where_)
            #expect(plan.share == jsNumber(want["share"]), where_)
            let stamps = YearGoal.stamps(plan), wanted = row["stamps"]?.objectValue ?? [:]
            #expect(stamps.startDate == wanted["startDate"]?.stringValue && stamps.deadline == wanted["deadline"]?.stringValue, where_)
            for pair in (row["figures"]?.arrayValue ?? []).compactMap(\.arrayValue) {
                #expect(YearGoal.figure(jsNumber(pair[0]), plan: plan) == jsNumber(pair[1]), where_)
            }
        }
    }

    @Test func aFigureAsSomeoneWouldSetIt() {
        let pairs = (Self.fixture["round"]?.arrayValue ?? []).compactMap(\.arrayValue)
        #expect(pairs.count == 22)
        for pair in pairs { #expect(YearGoal.roundFigure(jsNumber(pair[0])) == jsNumber(pair[1]), "\(pair[0])") }
        #expect(YearGoal.roundFigure(.nan) == 1 && YearGoal.roundFigure(-3) == 1 && YearGoal.roundFigure(.infinity) == 1)
    }

    @Test(arguments: rows("goals").map { $0["id"]?.stringValue ?? "" }) func aYearlyGoalOnFourDays(_ id: String) throws {
        let row = try #require(Self.rows("goals").first { $0["id"]?.stringValue == id })
        let preset = try #require(OnboardingPresets.preset(id))
        let days = (row["on"]?.arrayValue ?? []).compactMap(\.objectValue)
        #expect(days.count == 4)
        for day in days {
            for (name, system) in Self.systems {
                let fields = try #require(Drafts.presetFields(preset, now: Self.at(day["now"]), system: system, cal: Self.cal))
                #expect(fields["goal"] == day[name], "\(id) \(name) \(day["now"]?.stringValue ?? "")")
            }
        }
    }

    // MARK: The chip's second line

    @Test func everyIdeasNote() {
        let notes = Self.fixture["notes"]?.objectValue ?? [:]
        for id in OnboardingPresets.order {
            for (name, system) in Self.systems {
                #expect(PresetNotes.note(OnboardingPresets.preset(id), system: system, locale: Self.us)
                    == notes[id]?.objectValue?[name]?.stringValue, "\(id) \(name)")
            }
        }
        #expect(PresetNotes.countsItself == Self.fixture["countsItself"]?.stringValue)
        #expect(PresetNotes.note(nil, system: .metric, locale: Self.us) == "")
    }

    @Test func theChips() {
        let rows = Self.rows("chips"), ideas = FirstRunIdeas.ideas
        #expect(ideas.map(\.id) == rows.map { $0["id"]?.stringValue })
        let presets = Self.fixture["ideaPresets"]?.objectValue ?? [:]
        for (idea, js) in zip(ideas, rows) {
            #expect([idea.label, idea.presetId, idea.prompt, idea.slot.rawValue]
                == ["label", "presetId", "prompt", "slot"].map { js[$0]?.stringValue }, "\(idea.id)")
            #expect(.bool(idea.asked) == js["asked"] && !idea.isCustom && idea.suggestion == nil, "\(idea.id)")
            #expect(.object(idea.preset.raw) == js["preset"], "\(idea.id)")
            #expect(Areas.presetIdOfIdea(idea.id) == presets[idea.id]?.stringValue && idea.presetId == presets[idea.id]?.stringValue)
            for (name, system) in Self.systems {
                let want = js["note"]?.objectValue?[name]?.stringValue ?? ""
                #expect(idea.note(system: system, locale: Self.us) == (want.isEmpty ? nil : want), "\(idea.id) \(name)")
            }
        }
        // A typed idea has no note; one another app suggests keeps its own.
        #expect(FirstRunIdeas.customIdea("knitting")?.note(system: .metric, locale: Self.us) == nil)
    }

    @Test func theGroups() {
        let rows = Self.rows("groups"), groups = FirstRunIdeas.ideaGroups()
        #expect(groups.map(\.id) == rows.map { $0["id"]?.stringValue })
        for (group, js) in zip(groups, rows) {
            #expect(group.label == js["label"]?.stringValue && group.emoji == js["emoji"]?.stringValue)
            let want = (js["ideas"]?.arrayValue ?? []).compactMap(\.objectValue)
            #expect(group.ideas.map(\.id) == want.map { $0["id"]?.stringValue }, "\(group.id)")
            for (idea, row) in zip(group.ideas, want) {
                #expect([idea.label, idea.presetId, idea.slot.rawValue] == ["label", "presetId", "slot"].map { row[$0]?.stringValue })
                #expect(.bool(idea.asked) == row["asked"], "\(idea.id)")
            }
        }
        // A chip's preset is the chip's own idea in its group: one pick.
        let chips = Set(FirstRunIdeas.ideas.map(\.id))
        #expect(groups.flatMap(\.ideas).filter { chips.contains($0.id) }.allSatisfy { idea in FirstRunIdeas.ideas.contains(idea) })
        let picked = Self.strings(Self.fixture["picked"]), counts = Self.fixture["counts"]?.objectValue ?? [:]
        for group in groups { #expect(group.pickedCount(picked) == counts[group.id]?.intValue, "\(group.id)") }
    }

    // MARK: New tracker's ideas

    @Test func anIdeasLine() throws {
        let lines = Self.fixture["lines"]?.objectValue ?? [:]
        #expect(lines.count == OnboardingPresets.searchPresets.count)
        for preset in OnboardingPresets.searchPresets {
            for day in (lines[preset.id]?.arrayValue ?? []).compactMap(\.objectValue) {
                for (name, system) in Self.systems {
                    let want = Self.strings(day[name])
                    let got = [true, false].map {
                        TrackerForm.ideaLine(preset, now: Self.at(day["now"]), kind: $0, viewer: Self.viewer(system), cal: Self.cal,
                                             locale: Self.us)
                    }
                    #expect(got == want, "\(preset.id) \(name) \(day["now"]?.stringValue ?? "")")
                }
            }
        }
        let chips = Self.fixture["chipLines"]?.objectValue ?? [:]
        let now = Self.at(Self.rows("days")[5]["now"])
        for idea in FirstRunIdeas.ideas {
            for (name, system) in Self.systems {
                #expect(TrackerForm.ideaLine(idea.preset, now: now, kind: false, viewer: Self.viewer(system), cal: Self.cal, locale: Self.us)
                    == chips[idea.id]?.objectValue?[name]?.stringValue, "\(idea.id) \(name)")
            }
        }
        #expect(TrackerForm.ideaLine(nil, now: now, viewer: Self.viewer(.metric), cal: Self.cal, locale: Self.us) == "")
    }

    @Test func aKindsIdeas() {
        for row in Self.rows("kinds") {
            let kind = KindID(rawValue: row["id"]?.stringValue ?? "")
            #expect(kind.flatMap { TrackerForm.kind(byId: $0.rawValue) }?.sub == row["sub"]?.stringValue)
            #expect(TrackerForm.kindIdeasTitle(kind) == row["title"]?.stringValue)
            #expect(TrackerForm.ideasForKind(kind, OnboardingPresets.searchPresets).map(\.id) == Self.strings(row["ideas"]))
        }
        #expect(TrackerForm.kindIdeasTitle(nil) == "Ideas" && TrackerForm.ideasForKind(nil, OnboardingPresets.searchPresets).isEmpty)
        #expect(TrackerForm.ideasShown == Self.fixture["shown"]?.intValue)
        #expect([1, 6, 12].map(TrackerForm.moreIdeasWords) == Self.strings(Self.fixture["more"]))
    }

    // MARK: The area templates

    @Test func theTemplatesAndTheirTicks() {
        let rows = Self.rows("templates")
        #expect(AreaTemplates.all.map(\.id) == rows.map { $0["id"]?.stringValue })
        for (template, js) in zip(AreaTemplates.all, rows) {
            #expect([template.name, template.blurb, template.persona] == ["name", "blurb", "persona"].map { js[$0]?.stringValue })
            #expect(template.presetIds == Self.strings(js["presetIds"]) && template.starter == js["starter"]?.intValue)
            let ticked = Areas.templateDraft(template).filter(\.checked).map(\.presetId)
            #expect(ticked == Self.strings(js["ticked"]), "\(template.id)")
        }
    }

    @Test func firstRunsAreas() {
        let rows = Self.rows("kept")
        #expect(rows.count == 5)
        for row in rows {
            let kept = Self.strings(row["kept"]), areas = Areas.firstRunAreas(kept)
            let want = (row["areas"]?.arrayValue ?? []).compactMap(\.objectValue)
            #expect(areas.map(\.templateId) == want.map { $0["templateId"]?.stringValue })
            for (area, js) in zip(areas, want) {
                #expect(area.name == js["name"]?.stringValue)
                #expect(area.presetIds == Self.strings(js["presetIds"]) && area.ideaIds == Self.strings(js["ideaIds"]))
            }
            #expect(Areas.firstRunAreasLine(areas, kept: kept) == row["line"]?.stringValue)
        }
    }
}
