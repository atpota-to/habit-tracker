// Trackers suggested from the account's other apps (D-45) and a private space
// on first run's last step: `AppSuggestions` and `FirstRun` against
// `src/utils/appSuggestions.js`'s and `firstRun.js`'s own answers, written by
// `ios/Tools/export-trackerkit-data.mjs` into `first-run.json`
// (check-app-suggestions.mjs, check-welcome.mjs).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AppSuggestionsTests {
    static let fixture: JSONObject = (try? TrackerJSON.decode(Fixtures.data("first-run.json")).objectValue) ?? [:]
    static func rows(_ key: String) -> [JSONObject] { (fixture[key]?.arrayValue ?? []).compactMap(\.objectValue) }
    static func strings(_ value: JSONValue?) -> [String] { (value?.arrayValue ?? []).compactMap(\.stringValue) }

    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let now = JSDate.parse(fixture["now"]?.stringValue, cal: cal) ?? .distantPast
    static let us = Locale(identifier: "en-US")

    static func reads(_ value: JSONValue?) -> [String: OtherAppRead] {
        (value?.objectValue ?? [:]).mapValues {
            OtherAppRead(records: $0.objectValue?["records"]?.arrayValue ?? [], capped: $0.objectValue?["capped"] == true)
        }
    }

    static func suggestions(_ reads: [String: OtherAppRead]) -> [FirstRunIdea] {
        AppSuggestions.suggestions(reads, now: now, cal: cal, locale: us)
    }

    /// Everything in use at once: six suggestions.
    static let list = suggestions(reads(rows("scenarios").first?["reads"]))
    static func of(_ key: AppSuggestion.Key) -> FirstRunIdea { list.first { $0.suggestion?.key == key }! }
    static let water = FirstRunIdeas.ideas.first { $0.id == "idea:water" }!
    static func idea(_ id: String) -> FirstRunIdea { (list + FirstRunIdeas.ideas).first { $0.id == id }! }
    static func ideas(_ value: JSONValue?) -> [FirstRunIdea] { strings(value).map(idea) }

    // MARK: What is read, and what it suggests

    @Test func whatIsRead() {
        let rows = Self.rows("collections")
        #expect(rows.count == 4)
        for row in rows {
            let want = (row["reads"]?.arrayValue ?? []).compactMap(\.objectValue).map {
                AppSuggestions.Read(collection: $0["collection"]?.stringValue ?? "", pages: $0["pages"]?.intValue ?? 0)
            }
            #expect(AppSuggestions.reads(Self.strings(row["has"])) == want)
        }
    }

    @Test(arguments: rows("scenarios").map { $0["name"]?.stringValue ?? "" }) func whatItSuggests(_ name: String) throws {
        let row = try #require(Self.rows("scenarios").first { $0["name"]?.stringValue == name })
        let want = (row["suggestions"]?.arrayValue ?? []).compactMap(\.objectValue)
        let got = Self.suggestions(Self.reads(row["reads"]))
        #expect(got.map(\.id) == want.map { $0["id"]?.stringValue })
        for (idea, js) in zip(got, want) {
            let s = try #require(idea.suggestion)
            #expect([idea.label, idea.note, s.key.rawValue, s.app, s.collection, s.description]
                == ["label", "note", "key", "app", "collection", "description"].map { js[$0]?.stringValue })
            #expect(s.count == js["count"]?.intValue && s.window == js["window"]?.intValue && .bool(s.more) == js["more"])
            #expect(s.library?.rawValue == js["library"]?.stringValue)
            #expect((s.past == .all ? "all" : .int(AppSuggestions.pastDays)) == js["past"])
            #expect(idea.slot.rawValue == js["slot"]?.stringValue && !idea.asked && js["asked"] == false && !idea.isCustom)
            #expect(.object(idea.preset.raw) == js["preset"])
        }
    }

    @Test func theWords() {
        let words = Self.fixture["words"]?.objectValue ?? [:]
        #expect(AppSuggestions.title == words["title"]?.stringValue && AppSuggestions.note == words["note"]?.stringValue)
        #expect(AppSuggestions.shownAtFirst == words["shown"]?.intValue && AppSuggestions.pastDays == words["pastDays"]?.intValue)
        #expect([1, 2, 3].map(AppSuggestions.moreWords) == Self.strings(words["more"]))
        #expect(FirstRun.spaceMeans == words["spaceMeans"]?.stringValue)
    }

    @Test func whatIsCountedAlready() throws {
        let rows = Self.rows("tracked")
        #expect(rows.count == 10)
        for row in rows {
            let tracker = try #require(row["tracker"]?.objectValue)
            let ref = PageBench.record("number", tracker["uri"]?.stringValue ?? "", tracker["value"]?.objectValue ?? [:], did: PageBench.me)
            #expect(Self.list.filter { AppSuggestions.tracked($0, [ref]) != nil }.compactMap { $0.suggestion?.key.rawValue }
                == Self.strings(row["counts"]), "\(row["name"]?.stringValue ?? "")")
        }
        #expect(AppSuggestions.tracked(Self.water, []) == nil && AppSuggestions.tracked(nil, []) == nil)
    }

    @Test func threeThenTheRest() {
        for row in Self.rows("shown") {
            let got = AppSuggestions.shown(Self.list, all: row["all"] == true, picked: Self.strings(row["picked"]))
            #expect(got.shown.compactMap { $0.suggestion?.key.rawValue } == Self.strings(row["shown"]) && got.hidden == row["hidden"]?.intValue)
        }
    }

    @Test func howFarBack() {
        for row in Self.rows("pastLines") { #expect(AppSuggestions.pastLine(Self.ideas(row["ideas"])) == row["line"]?.stringValue) }
        for row in Self.rows("past") {
            let want: SeedPast? = switch row["past"]?.stringValue {
            case nil: nil
            case "all"?: .all
            case let day?: .from(day)
            }
            #expect(AppSuggestions.past(of: Self.idea(row["idea"]?.stringValue ?? ""), now: Self.now, cal: Self.cal) == want)
        }
    }

    @Test func typedWordsFindThem() {
        let index = FirstRunIdeas.ideaIndex(lead: Self.list)
        let want = Self.fixture["index"]?.objectValue ?? [:]
        #expect(index.ideas.prefix(8).map(\.id) == Self.strings(want["order"]))
        for row in want["named"]?.arrayValue ?? [] {
            let (text, found, without) = (row.arrayValue?[0].stringValue, row.arrayValue?[1].stringValue, row.arrayValue?[2].stringValue)
            #expect(FirstRunIdeas.findIdea(text ?? "", index)?.id == found)
            #expect(FirstRunIdeas.findIdea(text ?? "", FirstRunIdeas.ideaIndex())?.id == without)
        }
    }

    // MARK: New tracker's draft

    private static func words(_ draft: TrackerDraft?) -> JSONValue? {
        guard let draft else { return .null }
        var connection = draft.connection?.raw ?? [:]
        // A condition's row id is its own.
        connection["filters"] = .array((connection["filters"]?.arrayValue ?? []).map { filter in
            .object((filter.objectValue ?? [:]).filter { $0.key != "id" && $0.key != "_id" })
        })
        return .object(["name": .string(draft.name), "icon": .string(draft.icon), "unit": draft.config.unit.map(JSONValue.string) ?? .null,
                        "connection": .object(connection)])
    }

    @Test func whatAPickFillsIn() throws {
        let want = Self.fixture["drafts"]?.objectValue ?? [:]
        var empty = TrackerDraft()
        (empty.substrate, empty.inputMethod) = (.number, .value)
        empty.connection = ConnectionForm.editableConnection(nil).config
        for row in (want["empty"]?.arrayValue ?? []).compactMap(\.objectValue) {
            let key = try #require(row["key"]?.stringValue.flatMap(AppSuggestion.Key.init(rawValue:)))
            #expect(Self.same(AppSuggestions.draft(empty, with: Self.of(key)), row["draft"]), "\(key)")
        }
        var mine = empty
        (mine.name, mine.icon, mine.config.unit) = ("Listening", "\u{1F3A7}", "songs")
        #expect(Self.same(AppSuggestions.draft(mine, with: Self.of(.music)), want["mine"]))

        let first = try #require(AppSuggestions.draft(empty, with: Self.of(.music)))
        #expect(AppSuggestions.matches(first, Self.of(.music)) && !AppSuggestions.matches(first, Self.of(.links)))
        let second = try #require(AppSuggestions.draft(first, with: Self.of(.links), before: Self.of(.music)))
        #expect(Self.same(second, want["then"]) && AppSuggestions.matches(second, Self.of(.links)))
        var renamed = first
        renamed.name = "My plays"
        #expect(Self.same(AppSuggestions.draft(renamed, with: Self.of(.links), before: Self.of(.music)), want["renamed"]))
        var edited = second
        edited.connection?.raw["filters"] = .array([])
        #expect(!AppSuggestions.matches(edited, Self.of(.links)) && !AppSuggestions.matches(empty, Self.of(.music)))
        #expect(!AppSuggestions.matches(first, Self.water) && AppSuggestions.draft(empty, with: Self.water) == nil)
    }

    /// The same name, emoji and unit, and a connection that counts the same.
    private static func same(_ draft: TrackerDraft?, _ js: JSONValue?) -> Bool {
        guard let draft else { return js == .null }
        guard let js = js?.objectValue else { return false }
        return draft.name == js["name"]?.stringValue && draft.icon == js["icon"]?.stringValue && draft.config.unit == js["unit"]?.stringValue
            && !ConnectionForm.definitionChanged(draft.connection, js["connection"]?.objectValue.map(ConnectionConfig.init(raw:)))
    }

    // MARK: First run

    @Test func whoJoinsWhat() {
        let rows = Self.rows("joins")
        #expect(rows.count == 160)
        for row in rows {
            let ideas = Self.ideas(row["ideas"]), times = row["times"]?.objectValue ?? [:]
            let plan = FirstRun.planCheckins(ideas, times: StartTimes(evening: .init(on: times["evening"] == true, time: "21:00"),
                                                                     morning: .init(on: times["morning"] == true, time: "08:00")),
                                             inSpace: Set(Self.strings(row["inSpace"])))
            #expect(plan.checkins.map { $0.id.rawValue } == (row["checkins"]?.arrayValue ?? []).map { $0.objectValue?["id"]?.stringValue })
            #expect(plan.checkins.map { $0.ideas.map(\.id) } == (row["checkins"]?.arrayValue ?? []).map { Self.strings($0.objectValue?["ideas"]) })
            #expect(plan.left.map(\.id) == Self.strings(row["left"]) && plan.apart.map(\.id) == Self.strings(row["apart"]))
            #expect(FirstRun.joinSentence(plan) == row["sentence"]?.stringValue, "\(row["ideas"] ?? .null) \(times) \(row["inSpace"] ?? .null)")
            // Said only with a check-in to make or add to.
            #expect(FirstRun.checkinsLine(plan) == row["line"]?.stringValue, "\(row["ideas"] ?? .null) \(times) \(row["inSpace"] ?? .null)")
            #expect(FirstRun.checkinsLine(plan).isEmpty == plan.checkins.isEmpty)
        }
        #expect(Set(rows.compactMap { $0["line"]?.stringValue }) == ["", CheckinSetup.privacyLine])
        #expect(FirstRun.checkinsLine(nil) == "")
    }

    /// Books and Films say why their menu has two words.
    @Test func whyNoPrivateSpace() {
        let rows = Self.rows("locks")
        #expect(rows.count == 16)
        for row in rows {
            #expect(FirstRun.libraryLockLine(Self.ideas(row["ideas"]), spaces: row["spaces"] == true) == row["line"]?.stringValue,
                    "\(row["ideas"] ?? .null) \(row["spaces"] ?? .null)")
        }
        #expect(FirstRun.libraryLockLine([Self.of(.books)], spaces: true)
            == "Books can’t go in a private space: it’s kept in Bookhive, where anyone can see it.")
        #expect(FirstRun.libraryLockLine([Self.of(.books), Self.water, Self.of(.films), nil], spaces: true)
            == "Books and Films can’t go in a private space: they’re kept in Bookhive and Popfeed, where anyone can see them.")
        #expect(FirstRun.libraryLockLine([Self.of(.books)], spaces: false) == "" && FirstRun.libraryLockLine([Self.water], spaces: true) == "")
    }

    @Test func whoCanSeeIt() {
        let rows = Self.rows("who")
        #expect(rows.count == 84)
        for row in rows {
            let idea = Self.idea(row["idea"]?.stringValue ?? ""), spaces = row["spaces"] == true
            let start = TrackerVisibility(rawValue: row["default"]?.stringValue ?? "") ?? .public
            #expect(FirstRun.whoChoices(idea, spaces: spaces).map(\.rawValue) == Self.strings(row["choices"]))
            let want = row["visibility"]?.objectValue ?? [:]
            for choice in [nil] + IdeaVisibility.allCases.map(Optional.some) {
                #expect(FirstRun.visibility(for: idea, choice: choice, accountDefault: start, spaces: spaces)?.rawValue
                    == want[choice?.rawValue ?? "none"]?.stringValue, "\(idea.id), \(choice?.rawValue ?? "none"), \(spaces)")
            }
        }
        #expect(FirstRun.whoChoices(nil, spaces: true) == [.public, .unlisted])
    }

    /// Chosen private, one is never made in the public repo.
    @Test func whereTheyAreMade() {
        let all = FirstRunIdeas.ideas + Self.list, me = "at:space/did:plc:me"
        let want = Self.fixture["seeded"]?.objectValue ?? [:]
        for (key, space) in [("personal", "\(me)/app.ethogram.personal/self"), ("none", nil), ("group", "\(me)/app.ethogram.group/3k")] as [(String, String?)] {
            let made = FirstRun.seedItems(all, visibility: Dictionary(uniqueKeysWithValues: all.map { ($0.id, .space) }), space: space,
                                          now: Self.now, system: .metric, cal: Self.cal)
            let rows = (want[key]?.arrayValue ?? []).compactMap(\.objectValue)
            #expect(made.map(\.id) == rows.map { $0["id"]?.stringValue }, "\(key)")
            #expect(made.map(\.space) == rows.map { $0["space"]?.stringValue })
            #expect(made.map { $0.fields["visibility"]?.stringValue } == rows.map { $0["visibility"]?.stringValue })
            #expect(made.map { item -> String? in
                switch item.past {
                case nil: nil
                case .all?: "all"
                case .from(let day)?: day
                }
            } == rows.map { $0["past"]?.stringValue })
        }
    }
}

/// The same, on first run's pages.
@Suite struct FirstRunSuggestionsTests {
    typealias A = AppSuggestionsTests
    typealias S = FirstRunStateTests

    @Test func placedOnce() {
        var s = S.begin()
        #expect(s.suggestions.isEmpty && s.shownSuggestions.shown.isEmpty)
        s.suggest([])
        s.suggest(A.list)
        #expect(s.suggestionsAt == .top && s.suggestions == A.list)
        #expect(s.shownSuggestions.shown.map(\.id) == ["app:music", "app:books", "app:films"] && s.shownSuggestions.hidden == 3)
        s.pick(A.of(.links), true)
        #expect(s.shownSuggestions.shown.last?.id == "app:links" && s.shownSuggestions.hidden == 2, "a pick is never folded away")
        s.showAllSuggestions()
        #expect(s.shownSuggestions.shown == A.list && s.shownSuggestions.hidden == 0)
        // Read again, it stays as first offered.
        s.suggest([A.of(.music)])
        #expect(s.suggestions == A.list)
    }

    @Test func belowOncePickingBegan() {
        var s = S.begin(picks: "water")
        s.suggest(A.list)
        #expect(s.suggestionsAt == .below)
        s = S.begin()
        s.type("pot")
        s.suggest(A.list)
        #expect(s.suggestionsAt == .below)
        // On a later page nothing is under a finger.
        s = S.begin(picks: "water")
        _ = s.next()
        s.suggest(A.list)
        #expect(s.suggestionsAt == .top)
    }

    @Test func typedWordsPressOne() {
        var s = S.begin()
        s.suggest(A.list)
        s.type("songs  played")
        s.add()
        #expect(s.picked == ["app:music"] && s.custom.isEmpty)
        s.type("pottery")
        s.add()
        s.type("Books")
        s.add()
        #expect(s.ideas.map(\.label) == ["Songs played", "Pottery", "Books"], "the index keeps both")
        #expect(s.pastLine == "Books starts with everything already there, Songs played with your last 30 days.")
    }

    @Test func offeredOnce() {
        var s = S.begin()
        let groups = FirstRunIdeas.ideaGroups()
        #expect(s.moreIdeas(groups) == groups)
        s.suggest(A.list)
        let labels = s.moreIdeas(groups).flatMap(\.ideas).map { $0.label.lowercased() }
        #expect(groups.flatMap(\.ideas).contains { $0.label == "Songs played" } && !labels.contains("songs played"))
    }

    /// One the account already counts isn't offered, and stays picked once
    /// Finish has made it.
    @Test func trackedAlready() {
        func counting(_ idea: FirstRunIdea, _ rkey: String) -> TrackerRef {
            PageBench.record("number", rkey, ["name": "Listening", "connection": idea.preset.raw["connection"] ?? .null], did: PageBench.me)
        }
        let music = A.of(.music), held = counting(music, "m")
        var s = S.begin(.init(trackers: [held]))
        s.suggest(A.list)
        #expect(s.isTracked(music) && !s.suggestions.contains(music) && s.suggestions.count == 5)
        s = S.begin()
        s.suggest(A.list)
        s.pick(music, true)
        s.made(music, uri: held.uri)
        s.update(.init(trackers: [held]))
        #expect(s.ideas == [music] && s.toMake.isEmpty && s.pastLine.isEmpty)
    }

    // MARK: A private space

    private static func setup(spaces: Bool, _ picks: FirstRunIdea...) -> FirstRunState {
        var s = S.begin(.init(hasProfile: true, spaces: spaces))
        s.suggest(A.list)
        for idea in picks { s.pick(idea, true) }
        _ = s.next()
        return s
    }

    @Test func keptInAPrivateSpace() {
        let (water, mood, books) = (S.idea("water"), S.idea("mood"), A.of(.books))
        var s = Self.setup(spaces: true, water, mood, books)
        #expect(s.offersSpace && !s.needsPrivateSpace)
        #expect(s.whoChoices(water) == [.public, .unlisted, .space] && s.whoChoices(books) == [.public, .unlisted])
        #expect(s.stillToPick == [mood])
        s.setVisibility(mood, .space)
        #expect(s.visibility(of: mood) == .space && s.needsPrivateSpace && s.stillToPick.isEmpty)
        #expect(s.plan.apart == [mood] && !s.plan.checkins.contains { $0.ideas.contains(mood) })
        #expect(s.joinSentence.hasSuffix("Mood stays on Trackers: a public check-in can’t ask about a private tracker."))
        // Made there, it is still apart, and nothing more needs the space.
        let space = "at:space/did:plc:me/app.ethogram.personal/self", uri = "\(space)/did:plc:me/app.ethogram.number/m"
        s.made(mood, uri: uri)
        s.update(.init(trackers: [RepoRecord(uri: uri, rkey: "m", collection: "app.ethogram.number", space: space, value: ["name": "Mood"])], hasProfile: true, spaces: true))
        #expect(!s.needsPrivateSpace && s.plan.apart == [mood])
    }

    /// Spaces stopped working once it was chosen: it is asked again, never
    /// made public because that is where it would have started.
    @Test func whenSpacesStopWorking() {
        let water = S.idea("water")
        var s = Self.setup(spaces: true, water)
        s.setVisibility(water, .space)
        let went1 = s.begin(.home)
        #expect(went1)
        s.update(.init(hasProfile: true))
        s.stopped()
        #expect(s.busy == nil && s.stillToPick == [water] && s.whoNote == "Pick who can see Water to go on." && !s.offersSpace)
        let went2 = s.begin(.home)
        #expect(!went2)
        s.setVisibility(water, .unlisted)
        let went3 = s.begin(.home)
        #expect(went3)
        // Stopped with nothing left to ask says nothing here.
        s.stopped()
        #expect(s.whoNote.isEmpty && s.busy == nil)
    }

    @Test func withoutSpaces() {
        let s = Self.setup(spaces: false, S.idea("water"))
        #expect(!s.offersSpace && s.whoChoices(S.idea("water")) == [.public, .unlisted])
    }
}
