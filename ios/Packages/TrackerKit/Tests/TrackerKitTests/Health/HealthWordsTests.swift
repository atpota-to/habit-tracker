// What the app says about Apple Health (docs/ios/port/25-health-opt-in.md
// §9.6's Words table W1 to W22), with `HealthCase`'s context: this iPhone,
// en_US.

import Foundation
import Testing
@testable import TrackerKit

private typealias W = HealthWords
private typealias K = HealthCase

@Suite struct HealthWordsTests {
    static let settings = "Settings › Privacy & Security › Health"
    static let later = "You can change what the app does in the tracker’s settings, and what Apple Health allows in \(settings)."
    static let history = "It may then ask how much history to share. The tracker fills in only as far back as you allow."
    static let staysHere = "What the app reads stays on this iPhone."
    static let publicEntries = "Entries are public data: any app can read them, though they stay off your profile and the feed."

    @Test func copyCardsW1W2() {
        #expect(W.copyCard(K.preset("steps"), repo: .publicRepo)
            == "Each day’s steps becomes an entry in the tracker. Entries are public data, kept off your profile and the feed.")
        #expect(W.copyCard(K.preset("workouts"), repo: .personalSpace)
            == "Each workout becomes an entry in the tracker, in its private space.")
    }

    @Test func copyConfirmW3() {
        let water = K.preset("water")
        func confirm(_ p: HealthPreset, _ name: String, _ repo: HealthRepo, _ group: String? = nil, takeOver: Bool = false)
            -> HealthConfirmWords {
            W.copyConfirm(p, tracker: name, repo: repo, groupName: group, takeOver: takeOver, .iPhone)
        }
        #expect(confirm(water, "Water", .publicRepo) == HealthConfirmWords(
            title: "Copy your water into Water?",
            message: "From today, each day’s water from Apple Health becomes an entry in Water. \(Self.publicEntries)"))
        // §4.4's other columns.
        #expect(confirm(water, "Water", .personalSpace).message
            == "From today, each day’s water from Apple Health becomes an entry in Water, in your private space.")
        #expect(confirm(K.preset("mindfulSessions"), "Sits", .groupSpace, "Runners") == HealthConfirmWords(
            title: "Copy your mindful sessions into Sits?",
            message: "From today, each mindful session from Apple Health becomes an entry in Sits, in the private space Runners."))
        #expect(confirm(water, "Water", .publicRepo, takeOver: true).message
            == "Water’s figures are copied into your account from another device. From now on this iPhone copies them too. \(Self.publicEntries)")
        #expect(confirm(water, " ", .publicRepo).title == "Copy your water into this tracker?")
        #expect(W.privacyNote(.publicRepo) == nil)
        #expect(W.privacyNote(.personalSpace) == "Only you can ask for it.")
        #expect(W.copyPast(water, count: 214, from: "2026-03-12", K.context) == HealthCardWords(
            title: "Also copy the 214 days already here",
            description: "From Mar 12. Left off, copying starts today. They’re copied while the app is open."))
        #expect(W.copyPast(K.preset("workout-run"), count: 5, from: "2026-03-12", K.context).title == "Also copy the 5 runs already here")
        #expect(W.copyPast(K.preset("mindfulSessions"), count: 1, from: "2025-03-12", HealthPastWordsTests.us) == HealthCardWords(
            title: "Also copy the 1 session already here",
            description: "From Mar 12, 2025. Left off, copying starts today. It’s copied while the app is open."))
    }

    @Test func explainerW4() {
        let ps = ["steps", "sleep", "weight"].map(K.preset)
        #expect(W.explainer(ps, trackers: ["Steps", "Sleep", "Weight"], read: true, save: false, where: .device,
                            repo: .publicRepo, firstRun: true, K.context).map(\.text) == [
            "It asks whether this app may read your steps, sleep and weight. The app reads them only to fill in those trackers.",
            Self.history, Self.staysHere,
            "You can change what the app does in each tracker’s settings, and what Apple Health allows in \(Self.settings).",
        ])
    }

    @Test func explainerLines() {
        func lines(_ id: String, _ name: String, read: Bool = true, save: Bool = false, _ to: HealthWhere = .device,
                   _ repo: HealthRepo = .publicRepo) -> [HealthSentence] {
            W.explainer([K.preset(id)], trackers: [name], read: read, save: save, where: to, repo: repo, firstRun: false, K.context)
        }
        #expect(lines("water", "Water", save: true).map(\.text) == [
            "It asks whether this app may read your water. The app reads it only to fill in Water.",
            "It also asks whether the app may save what you log in Water.", Self.history, Self.staysHere, Self.later,
        ])
        // Only saving reads nothing, so it says nothing of history or where figures go.
        #expect(lines("water", "Water", read: false, save: true).map(\.text)
            == ["It asks whether this app may save what you log in Water.", Self.later])
        #expect(lines("steps", "Steps", .tracker)[2] == HealthSentence("Each day’s steps is copied into Steps as public data."))
        #expect(lines("steps", "Steps", .tracker, .personalSpace)[2]
            == HealthSentence("Each day’s steps is copied into Steps, in its private space.", namesSpace: true))
        #expect(lines("steps", "Steps")[0].text
            == "It asks whether this app may read your steps. The app reads them only to fill in Steps.")
    }

    @Test func nothingYetAndLimitedW5W6() {
        #expect(W.nothingYet(K.preset("water"))
            == "Nothing from Apple Health yet. If you expected some, check that this app may read water in \(Self.settings).")
        #expect(W.nothingYet(K.preset("workout-run"))
            == "No runs from Apple Health yet. If one from today is missing, check that this app may read workouts in \(Self.settings).")
        #expect(W.limited(K.preset("steps"), from: "2026-09-21", K.context)
            == "Apple Health shares your steps from Sep 21, so earlier days stay blank. To share more, change it in \(Self.settings).")
        // A day of another year has its year, where today is known.
        #expect(W.limited(K.preset("steps"), from: "2025-09-21", HealthPastWordsTests.us).hasPrefix("Apple Health shares your steps from Sep 21, 2025, so"))
    }

    @Test func reviewLinesW7toW9() {
        func line(_ preset: String, read: Bool, save: Bool, _ figures: FiguresWhere, _ status: HoldReason? = nil,
                  here: Bool = true, reader: String? = nil) -> String {
            W.reviewLine(HealthLinkSummary(preset: preset, read: read, save: save, figures: figures), status: status,
                         here: here, reader: reader, K.context)
        }
        #expect(line("water", read: true, save: true, .device(locked: false))
            == "Reads water, saves what you log · Only on this iPhone")
        #expect(line("steps", read: true, save: false, .copied(since: "2026-10-12"), here: false)
            == "Reads steps · Copied into the tracker")
        #expect(line("water", read: false, save: true, .notApplicable, .notAllowed) == "Saves what you log · Saving not allowed")
        #expect(line("workout-run", read: true, save: false, .device(locked: false), .notReader, reader: "Long runs")
            == "Reads runs · Only on this iPhone · Read by Long runs")
        // A sport this build doesn't know: no tracker reads it.
        #expect(line("workout-kayak", read: true, save: false, .copied(since: "2026-10-12"), .notReader)
            == "Reads workouts · Copied into the tracker · Not read here")
        #expect(line("stateOfMind", read: true, save: false, .device(locked: true)) == "Reads state of mind · Only on this iPhone")
    }

    @Test func settingsValueW10() {
        #expect([1, 3, 0, nil].map(HealthReview.settingsValue) == ["1 tracker", "3 trackers", "Not used", nil])
    }

    static let runs = "From today, each run from Apple Health becomes an entry in Running."

    private func workout(_ scope: HealthCopyScope, sport: String = "run", _ name: String = "Running",
                         _ repo: HealthRepo = .publicRepo, takeOver: Bool = false, more: Bool = false,
                         heartRate: Bool = true, parts: W.PartsHere = .writable, metrics: Bool = true,
                         system: UnitSystem = .metric) -> HealthConfirmLines {
        W.copyConfirmWorkout(K.preset("workout-\(sport)"), name, repo, groupName: "Runners", takeOver: takeOver, more: more,
                             scope: scope, heartRate: heartRate, parts: parts, metrics: metrics, system: system,
                             locale: Units.enUS, .iPhone)
    }

    @Test func workoutCopyW14toW17() {
        // W14
        let b = workout(K.b)
        #expect(b.title == "Copy your runs into Running?")
        #expect(b.lines == [
            "\(Self.runs) \(Self.publicEntries)",
            "The entry holds its distance, moving time and elevation gain.",
            "Your private space holds its calories.",
            "Heart rate from Apple Health stays on this iPhone.",
            "The entry also holds its route. Routes are public for good once saved. The first and last 500 m are cut off before saving.",
            "Anyone who opens Running sees the metrics worked out from them.",
        ])
        // W15
        #expect(workout(K.b, system: .imperial).lines[4].hasSuffix("The first and last 0.3 mi are cut off before saving."))
        // W16
        #expect(workout(K.e, heartRate: false, parts: .unavailable, metrics: false).lines.dropFirst() == [
            "The entry holds its distance and moving time.",
            "Private spaces aren’t available here, so the app doesn’t copy its elevation gain.",
            "Private spaces aren’t available here, so no route is saved on this device.",
        ])
        // W17
        let c = workout(K.c, sport: "ride", "Cycling", metrics: false)
        #expect(c.title == "Copy your rides into Cycling?")
        #expect(c.lines.dropFirst() == [
            "The entry holds its distance, moving time, elevation gain and cadence.",
            "Heart rate from Apple Health stays on this iPhone.",
            "Your private space holds its route.",
        ])
        // In a space: no route, no metrics others see.
        #expect(workout(K.d, sport: "swim", "Swims", .personalSpace, heartRate: false).lines == [
            "From today, each swim from Apple Health becomes an entry in Swims, in your private space.",
            "The entry holds its distance, moving time and calories.",
        ])
        #expect(workout(K.a, takeOver: true, heartRate: false, metrics: false).lines[0]
            == "Running’s runs are copied into your account from another device. From now on this iPhone copies them too. \(Self.publicEntries)")
        let more = workout(K.b, more: true)
        #expect(more.title == "Copy more of each run into Running?")
        #expect(more.lines[0]
            == "Running now keeps more of each run. Runs from Apple Health that aren’t copied yet are copied this way. \(Self.publicEntries)")
        #expect(more.lines.count == 6)
        // Which space the note under it is about, if any.
        #expect(W.privacyNote(.publicRepo, scope: K.b, parts: .writable) == "Only you can ask for it.")
        #expect(W.privacyNote(.publicRepo, scope: K.b, parts: .unavailable) == nil)
        #expect(W.privacyNote(.publicRepo, scope: K.a, parts: .writable) == nil)
        #expect(W.privacyNote(.groupSpace, scope: K.d, parts: .writable) == "Only its members can ask for it.")
    }

    /// The Routes control's words, which the confirmation shares (`trackerForm.js`, read in Node).
    @Test func theRoutesControlsWords() {
        #expect(TrackerForm.routeTrimWords(system: .metric, locale: Units.enUS) == "500 m" && TrackerForm.routeTrimWords(system: .imperial, locale: Units.enUS) == "0.3 mi")
        #expect(TrackerForm.routePublicWords(system: .imperial, locale: Units.enUS)
            == "Routes are public for good once saved. The first and last 0.3 mi are cut off before saving.")
        #expect(TrackerForm.routePrivateWords == "Kept in your private space.")
        #expect(TrackerForm.routesUnavailableNote
            == "Private spaces aren’t available here, so no route is saved on this device.")
    }

    @Test func countsW18() {
        #expect(W.copiedLegend(12, sport: "run", .iPhone, locale: Units.enUS) == "The 12 runs this iPhone copied")
        #expect(W.deletedEntries(12, sport: "run", locale: Units.enUS) == " Deleted 12 runs.")
        #expect(W.workouts(1, "ride", Units.enUS) == "1 ride")
        #expect(W.workouts(1234, "row", Units.enUS) == "1,234 rows")
        #expect(W.copiedLegend(214, sport: nil, .iPhone, locale: Units.enUS) == "The 214 entries it copied")
        #expect(W.deletedEntries(1, sport: nil, locale: Units.enUS) == " Deleted 1 entry.")
        #expect(W.deleteCopied(others: 3, sport: "run", locale: Units.enUS).description
            == "They leave your account. Apps that already read them may keep a copy. 3 runs from files or another device stay.")
        #expect(W.removeSaved(count: 58, allowed: true, locale: Units.enUS) == HealthCardWords(
            title: "Also remove the 58 entries this app saved to Apple Health", description: "Left off, they stay in Apple Health."))
        #expect(W.removeSaved(count: 1, allowed: true, locale: Units.enUS).description == "Left off, it stays in Apple Health.")
        #expect(W.removeSaved(count: nil, allowed: false, locale: Units.enUS).title == "Also remove the entries this app saved to Apple Health")
        #expect(W.copiedLegend(214, trackers: 2, locale: Units.enUS) == "The 214 entries copied into 2 trackers")
    }

    private func workoutExplainer(_ ask: W.WorkoutAsk, _ to: HealthWhere) -> [HealthSentence] {
        W.explainer([K.preset("workout-run")], trackers: ["Running"], read: true, save: false, where: to, repo: .publicRepo,
                    firstRun: false, workout: ask, K.context)
    }

    @Test func workoutExplainerW19W20() {
        // W19
        #expect(workoutExplainer(W.WorkoutAsk(workouts: true, heartRate: true, route: false), .device).map(\.text) == [
            "It asks whether this app may read your runs. The app reads them only to fill in Running.",
            "It also asks whether the app may read your heart rate during workouts. That stays on this iPhone.",
            Self.history, Self.staysHere, Self.later,
        ])
        // W20
        let route = workoutExplainer(W.WorkoutAsk(workouts: false, heartRate: false, route: true), .tracker)
        #expect(route[0].text
            == "It asks whether this app may read your workout routes. The app keeps only a simplified line, never the full track.")
        #expect(route[2] == HealthSentence("Each run is copied into Running as public data."))
        // Some of it private; and only added columns.
        let more = workoutExplainer(
            W.WorkoutAsk(workouts: false, columns: ["cadence", "calories"], heartRate: true, route: true, scope: K.b), .tracker)
        #expect(more.map(\.text).prefix(3) == [
            "It asks whether this app may read the cadence and calories of your runs.",
            "It also asks whether the app may read your heart rate during workouts. That stays on this iPhone.",
            "It also asks whether the app may read your workout routes. The app keeps only a simplified line, never the full track.",
        ])
        #expect(more[4] == HealthSentence("Each run is copied into Running as public data. Some of it goes to your private space.",
                                          namesSpace: true))
    }

    @Test func sectionNotesW21() {
        let run = K.preset("workout-run")
        #expect(W.widenedNote(run, tracker: "Running", .iPhone)
            == "Running now keeps more of each run than when you agreed, so new runs show on this iPhone only until you agree again.")
        #expect(W.notReaderNote(run, reader: "Long runs", .iPhone)
            == "Your runs from Apple Health fill in Long runs on this iPhone, so they don’t fill in here.")
    }

    @Test func todayW22() {
        func today(_ preset: String, _ stored: Double) -> [String] {
            let m = K.preset(preset).mapping!
            let t = FigureHolder(uri: "at://did:plc:abc/app.ethogram.number/1", value: [
                "inputMethod": "value", "dimension": .string(m.dimension!.rawValue), "scale": .int(m.scale),
                "unit": .string(m.dimension!.base)])
            return [UnitSystem.metric, .imperial].map {
                Figures.measuredFigureStored(t, stored, viewer: UnitsViewer(system: $0, did: "did:plc:abc")) ?? ""
            }
        }
        #expect(today("water", 12500) == ["1,250 ml", "42.3 fl oz"])
        #expect(today("weight", 714_000) == ["71.4 kg", "157.4 lb"])
        #expect(today("distance", 5_230_457) == ["5.23 km", "3.25 mi"])
    }

    // MARK: A tracker's section (§5.2)

    @Test func theSection() {
        func section(_ state: HealthLinkState, _ tracker: HealthTrackerFacts) -> HealthSection {
            W.section(state, tracker: tracker, K.context) ?? HealthSection(rows: [])
        }
        let water = HealthTrackerFacts(uri: "at://did:plc:abc/app.ethogram.number/w", name: "Water", repo: .publicRepo)
        #expect(W.section(.notLinked(.noOffer), tracker: water, K.context) == nil)
        #expect(section(.notLinked(.link(["water"])), water)
            == HealthSection(rows: [HealthRowWords("Apple Health", "Not used")], actions: [.use]))
        #expect(section(.notLinked(.newTrackerOnly(preset: "water", unit: "glasses")), water).notes == [HealthSectionNote(
            "Apple Health counts water in ml or fl oz, not glasses. A new tracker from Apple Health can use it.")])
        // Active, both ways, copied, saving refused, a limited history.
        let summary = HealthLinkSummary(preset: "water", read: true, save: true, figures: .copied(since: "2026-10-12"))
        #expect(section(.active(HealthActiveLink(summary: summary, saving: .notAllowed, limitedFrom: "2026-09-21",
                                                 nothingYet: false)), water) == HealthSection(
            rows: [HealthRowWords("Fills in from Apple Health", "Water"), HealthRowWords("Saves to Apple Health", "Not allowed"),
                   HealthRowWords("Its figures", "Copied in since Oct 12"), HealthRowWords("History", "From Sep 21")],
            notes: [HealthSectionNote("Apple Health doesn’t allow saving water. To allow it, go to \(Self.settings)."),
                    HealthSectionNote("Earlier days stay blank. To share more, go to \(Self.settings)."),
                    HealthSectionNote("Copied figures are public data, like an unlisted link.", kind: .offProfile)],
            actions: [.change, .stop]))
        // A sensitive one says why both are fixed.
        let mood = section(.active(HealthActiveLink(
            summary: HealthLinkSummary(preset: "stateOfMind", read: true, save: false, figures: .device(locked: true)),
            saving: .locked, nothingYet: false)), water)
        #expect(mood.rows == [
            HealthRowWords("Fills in from Apple Health", "State of mind"),
            HealthRowWords("Saves to Apple Health", "Off",
                           lock: "Not for state of mind. Log it in Apple Health, and it shows here."),
            HealthRowWords("Its figures", "Only on this iPhone",
                           lock: "Fixed for state of mind. The app never sends it anywhere."),
        ])
        #expect(mood.notes.isEmpty)
        // Copying held here, and waiting.
        let held = section(.active(HealthActiveLink(
            summary: HealthLinkSummary(preset: "steps", read: true, save: false, figures: .copiedElsewhere), saving: .off,
            nothingYet: false)), water)
        #expect(held.rows.last == HealthRowWords("Its figures", "Copied in from another device"))
        #expect(held.rows.count == 2)
        #expect(held.notes.first == HealthSectionNote("On this iPhone they show here only."))
        #expect(held.actions == [.copyHere, .change, .stop])
        let running = K.workout.tracker
        let waiting = section(K.workout.with { $0.tracker.scope = K.b }.state(), running)
        #expect(waiting.rows == [HealthRowWords("Fills in from Apple Health", "Running"),
                                 HealthRowWords("Its runs", "Waiting on this iPhone")])
        #expect(waiting.actions == [.reviewCopied, .change, .stop])
        // Another reader, linked or not.
        let run = HealthLinkSummary(preset: "workout-run", read: true, save: false, figures: .device(locked: false))
        let taken = section(.otherReader(run, name: "Long runs"), running)
        #expect(taken.rows == [HealthRowWords("Apple Health", "Read by Long runs")])
        #expect(taken.actions == [.stop])
        let offered = section(.notLinked(.otherReader(name: "Long runs")), running)
        #expect(offered.rows == taken.rows && offered.notes == taken.notes && offered.actions.isEmpty)
        // Elsewhere, no Apple Health here, needs asking, archived.
        let elsewhere = section(.elsewhere(summary), water)
        #expect(elsewhere.rows == [HealthRowWords("Apple Health", "On another device")])
        #expect(elsewhere.notes.map(\.text) == ["Its figures are copied in from another device.",
                                                "What you log here goes into Apple Health from that device."])
        #expect(elsewhere.actions.map { W.actionLabel($0, .iPad) } == ["Use Apple Health on this iPad"])
        #expect(section(.unavailableHere(run), running) == HealthSection(
            rows: [HealthRowWords("Apple Health", "On an iPhone or iPad")],
            notes: [HealthSectionNote("Its figures from Apple Health show only on that device.")]))
        #expect(section(.needsAccess(summary), water) == HealthSection(
            rows: [HealthRowWords("Apple Health", "Needs to ask again")],
            notes: [HealthSectionNote("Apple Health needs to ask this iPhone again before Water can fill in here.")],
            actions: [.askAgain]))
        #expect(section(.paused(summary), water) == HealthSection(rows: [HealthRowWords("Apple Health", "Paused while archived")]))
        // Past the free limit (00 C-304).
        var past = water
        past.pastLimit = true
        #expect(section(.paused(summary), past).rows == [HealthRowWords("Apple Health", "Paused while read only")])
        past.archived = true
        #expect(section(.paused(summary), past).rows == [HealthRowWords("Apple Health", "Paused while archived")])
    }

    /// §6: what the review screen says of Apple Health's own list, word for word.
    @Test func whatAppleHealthAllows() {
        #expect(W.allowsText == "Apple Health decides what this app may read and save. Stopping a tracker here doesn’t change that; only you can, in Settings › Privacy & Security › Health, or in Apple Health: tap Summary, then your picture or initials, then Apps.")
        #expect(W.healthAppPath == "in Apple Health, tap Summary, then your picture or initials, then Apps")
    }

    @Test func otherWords() {
        let water = K.preset("water"), run = K.preset("workout-run")
        #expect(W.readLine(water, saves: false, hasManualEntries: true, heartRate: false, .iPhone)
            == "Each day’s water comes from Apple Health, from every app and device that adds it, and you stop logging it by hand. Days you logged by hand keep their entries.")
        #expect(W.readLine(water, saves: true, hasManualEntries: false, heartRate: false, .iPhone)
            == "Each day’s water comes from Apple Health, from every app and device that adds it.")
        #expect(W.readLine(run, saves: false, hasManualEntries: true, heartRate: true, .iPhone)
            == "Each run in Apple Health shows here, from every app and device that adds it. You can still log runs by hand, and a run already here isn’t added twice. Heart rate from Apple Health stays on this iPhone.")
        #expect(W.readTaken(run, by: "Long runs", .iPhone)
            == "Long runs already fills in from your runs in Apple Health on this iPhone.")
        #expect(W.bothNote(water, copies: false, .iPhone)
            == "What you log here goes into Apple Health. The day shows Apple Health’s total, on this iPhone only, so none of it goes into your account.")
        #expect(W.stopConfirm([.reading], water, tracker: "Water", figuresGo: true, .iPhone) == HealthConfirmWords(
            title: "Stop filling in Water from Apple Health?",
            message: "You log it by hand from now on. The figures it showed from Apple Health leave the tracker, since they were never in your account. Apple Health keeps them."))
        #expect(W.stopConfirm([.copying], run, tracker: "Running", figuresGo: false, .iPhone) == HealthConfirmWords(
            title: "Keep runs on this iPhone from now on?",
            message: "New figures stop being copied into Running. They show on this iPhone only."))
        #expect(W.outcomeTitle(.linked(save: .allowed, limitedFrom: nil), name: "Water", takeOver: true, .iPhone)
            == "Water uses Apple Health on this iPhone")
        #expect(W.outcomeMessage(.restricted, name: "Water", .iPhone)
            == "Apple Health is restricted on this iPhone, so Water can’t use it.")
        #expect(W.savingRefused(water, reads: true)
            == "Apple Health doesn’t allow saving water. To allow it, go to \(Self.settings). It only fills in from there for now.")
        #expect(W.firstRunLeft(["Steps", "Sleep"]) == "Steps and Sleep fill in from Apple Health, so they stay on Trackers.")
        #expect(W.firstRunLeft(["Steps"]) == "Steps fills in from Apple Health, so it stays on Trackers.")
        #expect(W.firstRunRow(K.preset("meditated"))
            == HealthCardWords(title: "Meditation", description: "Yes on any day with mindful minutes"))
        let steps = K.preset("steps")
        func ready(_ p: HealthPreset, _ name: String, _ to: HealthWhere, save: Bool = false, _ outcome: HealthOutcome? = nil) -> String {
            W.ready(p, tracker: name, choice: HealthChoice(preset: p.id, read: true, save: save, destination: to, copyPast: false),
                    outcome: outcome, .iPhone)
        }
        #expect(ready(steps, "Steps", .device) == "Steps is ready. It fills in from Apple Health on this iPhone.")
        #expect(ready(steps, "Steps", .tracker) == "Steps is ready. Its figures from Apple Health are copied in each day.")
        #expect(ready(run, "Running", .tracker) == "Running is ready. Each run from Apple Health is copied in.")
        #expect(ready(steps, "Steps", .device, .restricted)
            == "Steps is ready to log by hand. Apple Health is restricted on this iPhone.")
        #expect(ready(water, "Water", .device, save: true, .linked(save: .denied, limitedFrom: nil))
            == "Water is ready. Apple Health didn’t allow saving, so it only fills in from there.")
        #expect(W.logsItself("Steps") == "Steps logs itself from Apple Health, so there’s nothing to log by hand.")
        // A name keeps its own case, and one that starts a sentence isn't changed.
        #expect(W.logsItself("this week") == "this week logs itself from Apple Health, so there’s nothing to log by hand.")
        #expect(W.logsItself("") == "This tracker logs itself from Apple Health, so there’s nothing to log by hand.")
        #expect(W.stopEverythingConfirm(trackers: 3).message
            == "All 3 trackers stop using Apple Health. Those that filled in from it are logged by hand from now on. What Apple Health allows this app stays as it is until you change it in \(Self.settings).")
    }

    // MARK: Every string (W13)

    /// Everything the words can say, over every preset, place, state and device.
    static func everyString() -> [String] {
        var out: [String] = [
            W.name, W.settingsPath, W.healthAppPath, W.keptHereNote, W.destinationLegend, W.defaultBadge, W.copyCardTitle,
            W.firstRunTitle, W.firstRunLede, W.firstRunLegend, W.firstRunNote, W.kindCard.title, W.kindCard.description,
            W.presetLegend, W.presetBlocker, W.filledInLock, W.previewLine, W.checkinBlocked, W.joinElsewhere, W.usesLegend,
            W.usesLock, W.readTitle, W.saveTitle, W.savesRow, W.fillsInRow, W.chooseBlocker, W.unchangedBlocker, W.cancel,
            W.next, W.keepUsing, W.keepCopied.title, W.keepCopied.description, W.copyThem, W.notNow, W.explainerTitle,
            W.continueLabel, W.continueHint, W.tryAgain, W.done, W.lastDays, W.savedToast, W.removeFailed, W.howLogged,
            W.howLoggedLock, W.emptyScreen.title, W.emptyScreen.description, W.elsewhereHeading, W.stopSwipe, W.useHereShort,
            W.allowsHeading, W.allowsText, W.factsTitle, W.stopEverything, W.elsewhereStays, W.stoppedEverything,
            W.duplicated("Steps copy"), W.logsItself("Steps"), W.onlyInApp("Cycle"), W.removedSamples(58, locale: Units.enUS),
            W.stopEverythingConfirm(trackers: 1).message, W.stopEverythingConfirm(trackers: 3).message,
            W.metricsLine(tracker: "Water"), W.sportTaken(by: "Long runs"), W.pastTitle, W.pastFirstDay, W.pastNoAnswer,
            W.pastTickAll(true), W.pastTickAll(false), W.pastStopped(nil),
        ]
        func add(_ s: String?) { if let s { out.append(s) } }
        func add(_ c: HealthCardWords) { out += [c.title, c.description] }
        func add(_ c: HealthConfirmWords) { out += [c.title, c.message] }
        let repos: [HealthRepo] = [.publicRepo, .personalSpace, .groupSpace]
        let outcomes: [HealthOutcome] = [.linked(save: .denied, limitedFrom: nil), .restricted, .unavailable, .failed]
        let figures: [FiguresWhere] = [.notApplicable, .device(locked: true), .device(locked: false),
                                       .copied(since: "2026-10-12"), .copied(since: ""), .copiedElsewhere,
                                       .waiting(since: "2026-10-12")]
        let scopes = [K.a, K.b, K.c, K.d, K.e]
        for device in [DeviceWord.iPhone, .iPad] {
            for spaces in [true, false] {
                let c = W.Context(device: device, dates: K.words, spaces: spaces)
                out += W.facts(c).map(\.text)
                for count in [0, 1, 1234] { out += [W.firstRunStatus(count), W.deletedEntries(count, sport: nil, locale: Units.enUS)] }
            }
            let c = W.Context(device: device, dates: K.words, spaces: true)
            for group in HealthPresetGroup.allCases { out.append(W.groupHeading(group, device)) }
            for action in HealthSectionAction.allCases { out.append(W.actionLabel(action, device)) }
            for status in HoldReason.allCases {
                out.append(W.reviewLine(HealthLinkSummary(preset: "water", read: true, save: true, figures: .notApplicable),
                                        status: status, here: true, reader: "Long runs", c))
                out.append(W.reviewLine(HealthLinkSummary(preset: "workout-kayak", read: true, save: false, figures: .notApplicable),
                                        status: status, here: true, c))
            }
            out.append(W.cannotRead)
            add(W.deviceCard(device))
            for s in [W.firstRunPrivacy(device), W.sensitiveNameNote(device), W.joinSuffix(device),
                      W.joinNeedsAccess(tracker: "Steps", device), W.joinSensitive(device), W.heartRateNotFilled(device),
                      W.noPosts(copies: true, device), W.noPosts(copies: false, device), W.notInExport(device),
                      W.signOut(device), W.notKept(device), W.keepOnDevice(device), W.hereHeading(device), W.useHereLabel("Steps", device),
                      W.sheetTitle(tracker: "Water", takeOver: true, device), W.sheetTitle(tracker: "", takeOver: false, device)] {
                add(s)
            }
            for p in HealthPresets.all + [HealthPreset(id: "newer", metric: "newer", group: .keptHere, isEvent: false)] {
                out += [W.title(p), W.description(p), W.noun(p), W.plural(p), W.destinationLock(p), W.saveLock(p),
                        W.countsValue(p), W.nothingYet(p), W.limited(p, from: "2026-09-21", c), W.figureTitle(p),
                        W.copyingRow(p).title, W.copyingRow(p).value, W.unitCannotMap(p, unit: "glasses"),
                        W.joinBlocker(p, tracker: "Steps"), W.readTaken(p, by: "Long runs", device),
                        W.widenedNote(p, tracker: "Running", device), W.notReaderNote(p, reader: "Long runs", device)]
                add(W.saveLine(p))
                out += HealthPastWordsTests.everything(p, c)
                add(W.firstRunRow(p))
                for on in [true, false] {
                    out += [W.readLine(p, saves: on, hasManualEntries: true, heartRate: on, device),
                            W.bothNote(p, copies: on, device), W.savingRefused(p, reads: on)]
                    add(W.joinCheckbox(p, tracker: "Steps", from: "2026-11-01", today: "2026-10-20", isGroup: on, K.words))
                    add(W.removeSaved(count: on ? 3 : nil, allowed: on, locale: Units.enUS))
                    add(W.copyPast(p, count: on ? 5 : 1, from: "2026-03-12", c))
                }
                for stops in [[HealthStop.all], [.reading], [.saving], [.copying], [.saving, .copying]] {
                    add(W.stopConfirm(stops, p, tracker: "Water", figuresGo: true, device))
                    out += [W.stopAction(stops), W.stoppedToast(stops, name: "Water", device)]
                }
                add(W.deleteCopied(others: 3, sport: p.sport, locale: Units.enUS))
                out += [W.copiedLegend(3, sport: p.sport, device, locale: Units.enUS), W.copiedLegend(3, trackers: 2, locale: Units.enUS)]
                for outcome in outcomes {
                    out.append(W.outcomeTitle(outcome, name: "Water", takeOver: true, device))
                    add(W.outcomeMessage(outcome, name: "Water", device))
                    for to in [HealthWhere.device, .tracker] {
                        out.append(W.ready(p, tracker: "Water", choice: HealthChoice(
                            preset: p.id, read: true, save: true, destination: to, copyPast: false), outcome: outcome, device))
                    }
                }
                for f in figures {
                    add(W.pageFigures(f, device))
                    for (read, save) in [(true, true), (true, false), (false, true)] {
                        let s = HealthLinkSummary(preset: p.id, read: read, save: save, figures: f)
                        var states: [HealthLinkState] = [.unavailableHere(s), .elsewhere(s), .needsAccess(s), .paused(s),
                                                         .otherReader(s, name: "Long runs"), .notRead(s)]
                        for saving in [SavingState.off, .on, .notAllowed, .locked] {
                            for limited in [nil, "2026-09-21"] {
                                states.append(.active(HealthActiveLink(summary: s, saving: saving, limitedFrom: limited,
                                                                       nothingYet: true)))
                            }
                        }
                        for offer in [HealthOffer.noOffer, .link([p.id]), .newTrackerOnly(preset: p.id, unit: "glasses"),
                                      .otherReader(name: "Long runs")] { states.append(.notLinked(offer)) }
                        for here in [true, false] { out.append(W.reviewLine(s, status: nil, here: here, c)) }
                        for repo in repos {
                            let tracker = HealthTrackerFacts(uri: "at://a/b/c", name: "Water", repo: repo, sport: p.sport)
                            for state in states {
                                guard let section = W.section(state, tracker: tracker, c) else { continue }
                                out += section.rows.flatMap { [$0.title, $0.value, $0.lock ?? ""] } + section.notes.map(\.text)
                            }
                        }
                    }
                }
                for repo in repos {
                    out.append(W.copyCard(p, repo: repo))
                    add(W.privacyNote(repo))
                    for takeOver in [true, false] {
                        add(W.copyConfirm(p, tracker: "Water", repo: repo, groupName: takeOver ? nil : "Runners",
                                          takeOver: takeOver, device))
                    }
                    for (read, save) in [(true, true), (true, false), (false, true)] {
                        for to in [HealthWhere.device, .tracker] {
                            for first in [true, false] {
                                out += W.explainer([p, K.preset("sleep")], trackers: ["Water", "Sleep"], read: read, save: save,
                                                   where: to, repo: repo, firstRun: first, c).map(\.text)
                            }
                        }
                    }
                    guard p.sport != nil else { continue }
                    for scope in scopes {
                        for parts in [W.PartsHere.writable, .unavailable] {
                            for on in [true, false] {
                                let copy = W.copyConfirmWorkout(p, "Running", repo, takeOver: on, more: !on, scope: scope,
                                                                heartRate: true, parts: parts, metrics: true,
                                                                system: on ? .metric : .imperial, locale: Units.enUS, device)
                                out += [copy.title] + copy.lines
                                out += W.explainer([p], trackers: ["Running"], read: true, save: false, where: .tracker, repo: repo,
                                                   firstRun: false, workout: W.WorkoutAsk(
                                                       workouts: on, columns: ["calories"], heartRate: true, route: true,
                                                       scope: scope, parts: parts), c).map(\.text)
                            }
                        }
                    }
                }
            }
        }
        return out
    }

    @Test func everyStringW13() {
        let strings = Set(Self.everyString()).subtracting([""])
        #expect(strings.count > 1000)
        for s in strings {
            #expect(!s.contains("!") && !s.contains("\u{2014}") && !s.contains("\u{2013}"), "\(s)")
            #expect(!s.localizedLowercase.contains("healthkit") && !s.lowercased().contains("encrypt"), "\(s)")
            // Only "a private space" is private.
            let rest = s.lowercased().replacingOccurrences(of: "private space", with: "")
            #expect(!rest.contains("private"), "\(s)")
            #expect(!s.contains("'") && !s.contains("\"") && !s.contains("  ") && !s.contains("nil"), "\(s)")
            #expect(!s.contains("this this") && !s.contains(".."), "\(s)")
            #expect(s == JSText.trim(s) || s.hasPrefix(" "), "\(s)")
        }
        // The devices' words never cross.
        #expect(strings.contains("What the app reads stays on this iPad."))
    }
}

// MARK: - How far back

/// Every line of 26 §1, one and many, on 26 December 2026.
@Suite struct HealthPastWordsTests {
    typealias P = HealthPastCase
    static func context(_ locale: String, _ device: DeviceWord = .iPhone, today: String = P.today) -> HealthWords.Context {
        HealthWords.Context(device: device, dates: DateWords(locale: Locale(identifier: locale), cal: K.cal), spaces: true, today: today)
    }
    static let us = context("en_US")
    static let gb = context("en_GB")
    static let settings = HealthWordsTests.settings
    static let steps = K.preset("steps"), sits = K.preset("mindfulSessions"), run = K.preset("workout-run")

    /// The step with these found, `all` chosen.
    static func runs(_ n: Int, was: HealthPastStep.Was? = nil) -> HealthPastStep {
        var step = P.step(start: "2026-12-05", sport: "run", was: was).at(.all)
        step.found = (0 ..< n).map { P.workout("r\($0)", "2024-05-01") }
        return step
    }

    static func standings(_ p: HealthPreset) -> [HealthPastStanding] {
        let until = JSDate.parse("2026-12-26T15:40:00.000Z", cal: K.cal)
        return [1, 250].flatMap { n in
            [HealthPastStanding(firstDay: "2025-12-27"), HealthPastStanding(firstDay: "2019-02-03", isAll: true, isReading: true),
             HealthPastStanding(firstDay: "2026-09-21", isAll: true, isCut: true, picked: n, isCopying: true, left: n),
             HealthPastStanding(firstDay: "2026-12-05", picked: n, isCopying: true, left: n, isBringingIn: true),
             HealthPastStanding(firstDay: "2026-12-05", picked: n, isCopying: true, left: n, resumesAt: until)]
        }
    }

    /// Everything it can say of a type, for the rules every string keeps.
    static func everything(_ p: HealthPreset, _ c: HealthWords.Context) -> [String] {
        var c = c
        c.today = P.today
        let was = HealthPastStep.Was(firstDay: "2019-02-03", picked: ["r0", "r1"], stored: ["r1"], copiedDays: ["2020-01-01"],
                                     shownDays: ["2020-01-02"])
        var out = [W.pastLegend(p), W.pastUnread(p), W.pastStopped(p)]
        func add(_ card: HealthCardWords) { out += [card.title, card.description] }
        for range in HealthPastRange.allCases {
            for day in [P.today, "2019-02-03"] { add(W.pastCard(HealthPastCard(range: range, firstDay: day), p, c)) }
        }
        for n in [0, 1, 214] {
            out += [W.pastFound(n, p, locale: Units.enUS), W.pastTicked(n, p, locale: Units.enUS)]
            add(W.pastBox(from: "2019-02-03", count: n, p, c))
            for step in [P.step(limited: true, sport: p.sport, was: was).at(.start), runs(n), runs(n, was: was)] {
                out += W.pastNotes(step, p, tracker: "Water", c) + [W.pastPrimary(step, box: 0, p, c), W.pastPrimary(step, box: n, p, c),
                                                                    W.pastNothing(step, p, c)]
                var copied = step
                copied.copyPast = true
                for row in [W.copyingRow(p, past: step, c), W.copyingRow(p, past: copied, c)] { out += [row.title, row.value] }
            }
        }
        out += [HealthPastWorkout.Standing.here, .deletedHere, .elsewhere("Cycling"), .elsewhere("")].compactMap(W.pastRow)
        for past in standings(p) {
            let link = HealthActiveLink(summary: HealthLinkSummary(preset: p.id, read: true, save: false, figures: .device(locked: false)),
                                        saving: .off, limitedFrom: past.isCut ? past.firstDay : nil, nothingYet: false, past: past)
            let section = W.section(.active(link), tracker: K.facts(), c)!
            out += section.rows.map(\.value) + section.notes.map(\.text) + section.actions.map { W.actionLabel($0, c.device, p) }
        }
        return out
    }

    @Test func theCards() {
        #expect(W.pastTitle == "How far back?" && W.pastFirstDay == "First day")
        #expect(["steps", "sleep", "workout-run", "mindfulSessions"].map { W.pastLegend(K.preset($0)) }
            == ["Steps from Apple Health", "Sleep from Apple Health", "Runs from Apple Health", "Mindful sessions from Apple Health"])
        func cards(_ step: HealthPastStep, _ p: HealthPreset, _ c: HealthWords.Context) -> [String] {
            step.cards(today: P.today, cal: P.cal).map { W.pastCard($0, p, c) }.map { $0.description.isEmpty ? $0.title : "\($0.title): \($0.description)" }
        }
        #expect(cards(P.step(), Self.steps, Self.gb) == [
            "From today", "The last 12 months: From 27 Dec 2025", "Everything Apple Health shares: From 3 Feb 2019", "From a day you pick"])
        #expect(cards(P.step(was: P.days("2025-12-26")), Self.steps, Self.us)[0] == "From Dec 26, 2025")
        #expect(cards(P.step(first: "2026-10-01"), Self.steps, Self.us)[1] == "The last 12 months: From Oct 1")
        #expect(cards(P.step(start: "2026-12-05", sport: "run"), Self.run, Self.gb)[0] == "From 5 Dec")
        #expect(cards(P.step(sport: "run"), Self.run, Self.gb)[0] == "From today")
        // Where today isn't given, no day has its year.
        #expect(cards(P.step(), Self.steps, K.context)[2] == "Everything Apple Health shares: From Feb 3")
    }

    @Test func whatGoesAndWhatStays() {
        func notes(_ step: HealthPastStep, _ p: HealthPreset, _ tracker: String, _ c: HealthWords.Context = Self.us) -> [String] {
            W.pastNotes(step, p, tracker: tracker, c)
        }
        #expect(notes(P.step(), Self.steps, "Steps").isEmpty)
        #expect(notes(P.step(first: "2026-09-21", limited: true), Self.steps, "Steps") == [
            "Apple Health shares your steps from Sep 21, so earlier days stay blank. To share more, change it in \(Self.settings)."])
        func days(_ n: Int) -> [String] { (1 ... n).map { "2024-01-\($0 < 10 ? "0" : "")\($0)" } }
        let many = P.step(was: P.days("1970-01-01", copied: days(12), shown: days(24))).at(.year)
        #expect(notes(many, Self.steps, "Steps", Self.context("en_US", .iPad)) == [
            "24 earlier days leave Steps on this iPad. Apple Health keeps them.", "The 12 days already copied into Steps stay there."])
        #expect(notes(many, Self.sits, "Sits") == [
            "24 earlier sessions leave Sits on this iPhone. Apple Health keeps them.", "The 12 sessions already copied into Sits stay there."])
        let one = P.step(was: P.days("1970-01-01", copied: days(1), shown: days(1))).at(.year)
        #expect(notes(one, Self.steps, "Steps") == [
            "1 earlier day leaves Steps on this iPhone. Apple Health keeps it.", "The 1 day already copied into Steps stays there."])
        let picked = Self.runs(3, was: .init(firstDay: "2024-05-01", picked: ["r0", "r1", "r2"], stored: ["r2"]))
        #expect(notes(picked.at(.start), Self.run, "Running") == [
            "2 earlier runs leave Running on this iPhone. Apple Health keeps them.", "The 1 run already copied into Running stays there."])
    }

    @Test func theBox() {
        let end = "Left off, they stay on this iPhone. They’re copied while the app is open."
        #expect(W.pastBox(from: "2019-02-03", count: 0, Self.steps, Self.gb)
            == HealthCardWords(title: "Also copy the earlier days", description: "From 3 Feb 2019. \(end)"))
        #expect(W.pastBox(from: "2026-02-03", count: 0, Self.sits, Self.us)
            == HealthCardWords(title: "Also copy the earlier sessions", description: "From Feb 3. \(end)"))
        #expect(W.pastBox(from: "2019-02-03", count: 214, Self.run, Self.us)
            == HealthCardWords(title: "Also copy the 214 runs", description: "From Feb 3, 2019. \(end)"))
        #expect(W.pastBox(from: "2019-02-03", count: 1, Self.run, Self.context("en_US", .iPad)) == HealthCardWords(
            title: "Also copy the 1 run", description: "From Feb 3, 2019. Left off, it stays on this iPad. It’s copied while the app is open."))
    }

    @Test func thePrimary() {
        func primary(_ step: HealthPastStep, _ box: Int = 0, _ p: HealthPreset = Self.run) -> String { W.pastPrimary(step, box: box, p, Self.us) }
        #expect(primary(P.step(), 0, Self.steps) == "Next" && primary(P.step(was: P.days(P.today)), 0, Self.steps) == "Save")
        #expect(primary(Self.runs(214)) == "Bring in 214 runs" && primary(Self.runs(1)) == "Bring in 1 run")
        #expect(primary(Self.runs(214), 214) == "Bring in and copy 214 runs" && primary(Self.runs(214).at(.start)) == "Next")
        let was = HealthPastStep.Was(firstDay: "2024-05-01", picked: ["r0", "r1"])
        #expect(primary(Self.runs(2, was: was), 2) == "Copy 2 runs" && primary(Self.runs(2, was: was)) == "Save")
        // Not in yet.
        #expect(primary(P.step(sport: "run").at(.all)) == "Next")
    }

    @Test func theList() {
        #expect([0, 1, 1214].map { W.pastFound($0, Self.run, locale: Units.enUS) }
            == ["Apple Health shares no runs from those days.", "1 run found", "1,214 runs found"])
        #expect([0, 1, 214].map { W.pastTicked($0, Self.run, locale: Units.enUS) } == ["None ticked", "1 run ticked", "214 runs ticked"])
        #expect(W.pastTickAll(false) == "Tick all" && W.pastTickAll(true) == "Untick all")
        #expect([HealthPastWorkout.Standing.offered, .here, .elsewhere("Cycling"), .elsewhere(" "), .deletedHere].map(W.pastRow)
            == [nil, "Already here.", "Already in Cycling.", "Already in another tracker.", "You deleted it here."])
        #expect(W.pastUnread(Self.run) == "Couldn’t read your runs from Apple Health.")
    }

    @Test func nothingShared() {
        #expect(W.pastNothing(P.step(first: nil), Self.steps, Self.us) == "Apple Health shares no steps from before today with this app.")
        #expect(W.pastNothing(P.step(start: "2026-12-05", first: nil, sport: "run"), Self.run, Self.gb)
            == "Apple Health shares no runs from before 5 Dec with this app.")
        #expect(W.pastNothing(P.step(first: nil, sport: "run"), Self.run, Self.gb) == "Apple Health shares no runs from before today with this app.")
        #expect(W.pastNoAnswer == "Apple Health didn’t answer. Try again.")
    }

    /// The outcome's row (§1.5).
    @Test func whatIsCopied() {
        func row(_ step: HealthPastStep?, _ p: HealthPreset, box: Bool = true) -> HealthRowWords {
            var step = step
            step?.copyPast = box
            return W.copyingRow(p, past: step, Self.gb)
        }
        #expect(row(P.step().at(.all), Self.steps) == HealthRowWords("Its figures", "Copied in from 3 Feb 2019"))
        #expect(row(Self.runs(214), Self.run) == HealthRowWords("Its runs", "Copied in from today, and 214 earlier runs"))
        #expect(row(Self.runs(1), Self.run) == HealthRowWords("Its runs", "Copied in from today, and 1 earlier run"))
        for today in [row(nil, Self.steps), row(P.step().at(.all), Self.steps, box: false)] { #expect(today == W.copyingRow(Self.steps)) }
    }

    /// The section of a linked tracker (§1.4).
    private func section(_ p: HealthPreset, _ past: HealthPastStanding?, limitedFrom: String? = nil, _ c: HealthWords.Context = gb) -> HealthSection {
        let link = HealthActiveLink(summary: HealthLinkSummary(preset: p.id, read: true, save: false, figures: .device(locked: false)),
                                    saving: .off, limitedFrom: limitedFrom, nothingYet: false, past: past)
        return W.section(.active(link), tracker: K.facts(), c)!
    }

    @Test func theHistoryRow() {
        func row(_ p: HealthPreset, _ past: HealthPastStanding, limitedFrom: String? = nil) -> String? {
            section(p, past, limitedFrom: limitedFrom).rows.last { $0.title == "History" }?.value
        }
        #expect(row(Self.steps, .init(firstDay: "2025-12-27")) == "From 27 Dec 2025")
        #expect(row(Self.steps, .init(firstDay: "2019-02-03", isAll: true)) == "Everything it shares")
        #expect(row(Self.run, .init(firstDay: "2026-12-05")) == "From 5 Dec")
        #expect(row(Self.run, .init(firstDay: "2026-12-05", picked: 214)) == "From 5 Dec, and 214 earlier runs")
        #expect(row(Self.run, .init(firstDay: "2026-12-05", picked: 1)) == "From 5 Dec, and 1 earlier run")
        // Under a limited window.
        let cut = section(Self.steps, .init(firstDay: "2026-09-21", isAll: true, isCut: true), limitedFrom: "2026-09-21")
        #expect(cut.rows.last == HealthRowWords("History", "From 21 Sept") || cut.rows.last == HealthRowWords("History", "From 21 Sep"))
        #expect(cut.notes.map(\.text) == ["Earlier days stay blank. To share more, go to \(Self.settings)."])
        let inside = section(Self.steps, .init(firstDay: "2026-10-05"), limitedFrom: "2026-09-21")
        #expect(inside.rows.last == HealthRowWords("History", "From 5 Oct") && inside.notes.isEmpty)
        #expect(section(Self.run, .init(firstDay: "2026-12-05", isCut: true), limitedFrom: "2026-10-01").notes.map(\.text)
            == ["Apple Health shares your runs from 1 Oct, so earlier days stay blank. To share more, change it in \(Self.settings)."])
        // One that reads nothing here says what it said before.
        #expect(section(Self.steps, nil).rows.count == 2 && section(Self.steps, nil).actions == [.change, .stop])
        #expect(section(Self.steps, nil, limitedFrom: "2025-10-05").rows.last == HealthRowWords("History", "From 5 Oct 2025"))
    }

    /// What was copied in from before the day copying began is said too: it is
    /// as public as the rest.
    @Test func itsCopies() {
        func row(_ p: HealthPreset, _ copies: HealthPastCopies?, _ figures: FiguresWhere = .copied(since: "2026-12-05")) -> String? {
            let link = HealthActiveLink(summary: HealthLinkSummary(preset: p.id, read: true, save: false, figures: figures), saving: .off,
                                        nothingYet: false, past: .init(firstDay: "2025-12-27"), pastCopies: copies)
            return W.section(.active(link), tracker: K.facts(), Self.gb)?.rows.last { $0.title != "History" }?.value
        }
        let days = HealthPastCopies(["2026-12-06", "2019-02-03", "2025-01-01", "2026-12-05"], before: "2026-12-05")
        #expect(days == HealthPastCopies(firstDay: "2019-02-03", count: 2))
        #expect(HealthPastCopies(["2026-12-06", "2026-12-05"], before: "2026-12-05") == nil && HealthPastCopies([], before: "2026-12-05") == nil)
        #expect(row(Self.steps, days) == "Copied in from 3 Feb 2019" && row(Self.sits, days) == "Copied in from 3 Feb 2019")
        #expect(row(Self.run, days) == "Copied in since 5 Dec, and 2 earlier runs")
        #expect(row(Self.run, HealthPastCopies(firstDay: "2019-02-03", count: 1)) == "Copied in since 5 Dec, and 1 earlier run")
        #expect(row(Self.steps, nil) == "Copied in since 5 Dec" && row(Self.run, nil) == "Copied in since 5 Dec")
        #expect(row(Self.steps, days, .device(locked: false)) == "Only on this iPhone")
        #expect(row(Self.steps, days, .copiedElsewhere) == "Copied in from another device")
    }

    @Test func theActions() {
        #expect(section(Self.steps, .init(firstDay: "2025-12-27")).actions == [.change, .history, .stop])
        #expect(section(Self.steps, .init(firstDay: "2025-12-27", isCopying: true, left: 3)).actions == [.change, .history, .stopPast, .stop])
        #expect(W.pastStopped(Self.steps) == "Earlier days are no longer copied in. Those already copied stay.")
        #expect(W.pastStopped(Self.sits) == "Earlier sessions are no longer copied in. Those already copied stay.")
        #expect(W.pastStopped(Self.run) == "Earlier runs are no longer copied in. Those already copied stay.")
    }

    @Test func whatIsLeft() {
        func note(_ p: HealthPreset, _ past: HealthPastStanding, today: String = P.today) -> [String] {
            section(p, past, Self.context("en_GB", today: today)).notes.map(\.text)
        }
        func at(_ time: String) -> Date { JSDate.parse(time, cal: K.cal)! }
        let first = "2019-02-03", open = "while the app is open."
        #expect(note(Self.steps, .init(firstDay: first)).isEmpty && note(Self.steps, .init(firstDay: first, isCopying: true)).isEmpty)
        // The first that applies.
        #expect(note(Self.steps, .init(firstDay: first, isReading: true, isCopying: true, resumesAt: at("2026-12-26T15:40:00.000Z")))
            == ["Earlier days are still being read. They’re read \(open)"])
        #expect(note(Self.sits, .init(firstDay: first, isReading: true)) == ["Earlier sessions are still being read. They’re read \(open)"])
        #expect(note(Self.run, .init(firstDay: first, picked: 214, isCopying: true, left: 164, isBringingIn: true))
            == ["164 earlier runs left to bring in. They’re read \(open)"])
        #expect(note(Self.run, .init(firstDay: first, picked: 2, left: 1, isBringingIn: true))
            == ["1 earlier run left to bring in. It’s read \(open)"])
        #expect(note(Self.steps, .init(firstDay: first, isCopying: true, left: 1250)) == ["1,250 earlier days left to copy in. They’re copied \(open)"])
        #expect(note(Self.steps, .init(firstDay: first, isCopying: true, left: 1)) == ["1 earlier day left to copy in. It’s copied \(open)"])
        // Held back by the host: today, tomorrow, another day.
        let paused = HealthPastStanding(firstDay: first, isCopying: true, left: 1250, resumesAt: at("2026-12-26T15:40:00.000Z"))
        func held(_ when: String) -> [String] {
            ["1,250 earlier days left to copy in. Your host limits how much can be saved at a time. It goes on \(when) if \(AppInfo.name) is still open."]
        }
        #expect(note(Self.steps, paused) == held("at about 15:40"))
        #expect(note(Self.steps, paused, today: "2026-12-25") == held("tomorrow at about 15:40"))
        #expect(note(Self.steps, paused, today: "2026-12-24") == held("on Saturday at about 15:40"))
        #expect(note(Self.steps, paused, today: "2026-12-27") == held("at about 15:40"))
    }
}

// MARK: - A challenge's Join

@Suite struct HealthJoinConsentTests {
    static let settings = "Settings › Privacy & Security › Health"

    static func active(_ preset: String, _ figures: FiguresWhere, read: Bool = true, save: Bool = false) -> HealthLinkState {
        .active(HealthActiveLink(summary: HealthLinkSummary(preset: preset, read: read, save: save, figures: figures),
                                 saving: save ? .on : .off, nothingYet: false))
    }

    private func card(_ state: HealthLinkState, _ preset: String = "steps", _ name: String = "Steps",
                      start: String? = "2026-11-01", group: Bool = false) -> HealthJoinConsent.Card {
        HealthJoinConsent.card(state: state, preset: K.preset(preset), trackerName: name, challengeStart: start,
                               today: K.today, isGroup: group, device: .iPhone, words: K.words)
    }

    @Test func theCardW11() {
        let device = Self.active("steps", .device(locked: false))
        #expect(card(device) == HealthJoinConsent.Card(
            descriptionSuffix: " Its figures from Apple Health stay on this iPhone, so they count only once you copy them in.",
            checkbox: CheckboxWords(label: "Copy my steps into Steps",
                                    description: "Each day’s steps from November 1 becomes public data, like an unlisted link."),
            blocker: "Tick “Copy my steps” to count Steps, or pick a new tracker."))
        #expect(card(device, group: true).checkbox?.description == "Each day’s steps from November 1 goes into the challenge’s private space.")
        // One already begun copies from its first day; one with none, from today.
        #expect(card(device, start: "2026-10-01").checkbox?.description.contains("October 1 ") == true)
        #expect(card(device, start: nil).checkbox?.description.contains("October 20 ") == true)
        // A challenge's record has a datetime, and the web's boards read its first ten characters.
        #expect(card(device, start: "2026-10-01T23:30:00.000Z").checkbox == card(device, start: "2026-10-01").checkbox)
        // Another year is said, before this one or after it.
        for (start, day) in [("2025-10-01", "October 1, 2025"), ("2027-01-01", "January 1, 2027"), ("1900-01-01", "January 1, 1900")] {
            #expect(card(device, start: start).checkbox?.description
                == "Each day’s steps from \(day) becomes public data, like an unlisted link.")
        }
    }

    @Test func theOtherStates() {
        let unchanged = HealthJoinConsent.Card()
        let s = HealthLinkSummary(preset: "steps", read: true, save: false, figures: .device(locked: false))
        #expect(card(Self.active("steps", .copied(since: "2026-10-12"))) == unchanged)
        #expect(card(Self.active("steps", .copiedElsewhere)) == unchanged)
        #expect(card(.notLinked(.link(["steps"]))) == unchanged)
        // A workout tracker nothing reads here is still logged by hand, and a group's board counts that.
        let kayak = HealthLinkSummary(preset: "workout-kayak", read: true, save: false, figures: .device(locked: false))
        #expect(HealthJoinConsent.card(state: .notRead(kayak), preset: HealthPresets.known("workout-kayak"), trackerName: "Paddles",
                                       challengeStart: nil, today: K.today, isGroup: true, device: .iPhone, words: K.words) == unchanged)
        #expect(card(.notRead(s)).disabledReason?.hasPrefix("It fills in from Apple Health on another device.") == true)
        let elsewhere = "It fills in from Apple Health on another device. Join from there, or pick a new tracker."
        #expect(card(.elsewhere(s)) == HealthJoinConsent.Card(disabledReason: elsewhere))
        #expect(card(.unavailableHere(s)) == HealthJoinConsent.Card(disabledReason: elsewhere))
        #expect(card(.needsAccess(s)) == HealthJoinConsent.Card(disabledReason:
            "Apple Health needs to ask this iPhone again. Do that in Steps’s settings, or pick a new tracker."))
        #expect(card(Self.active("alcoholicDrinks", .device(locked: true)), "alcoholicDrinks", "Drinks")
            == HealthJoinConsent.Card(disabledReason: "Its figures from Apple Health never leave this iPhone, so it can’t count."))
        // One a record names (an older build's) never counts from any device, so none is sent to another.
        let drinks = HealthLinkSummary(preset: "alcoholicDrinks", read: true, save: false, figures: .device(locked: true))
        for state in [HealthLinkState.elsewhere(drinks), .unavailableHere(drinks), .needsAccess(drinks)] {
            #expect(card(state, "alcoholicDrinks", "Drinks").disabledReason
                == "Its figures from Apple Health never leave this iPhone, so it can’t count.")
        }
        #expect(card(Self.active("water", .notApplicable, read: false, save: true), "water", "Water") == unchanged)
        // No board reads a public form (C-234); a group's reads every substrate.
        let run = Self.active("workout-run", .device(locked: false))
        #expect(card(run, "workout-run", "Running") == unchanged)
        #expect(card(run, "workout-run", "Running", group: true).checkbox
            == CheckboxWords(label: "Copy my runs into Running", description: "Each run from November 1 goes into the challenge’s private space."))
        #expect(card(Self.active("workout-run", .waiting(since: "2026-10-12")), "workout-run", "Running", group: true).disabledReason
            == HealthWords.widenedNote(K.preset("workout-run"), tracker: "Running", .iPhone))
    }

    @Test func theConsentW12() {
        func consent(_ start: String?, _ repo: HealthRepo = .publicRepo, _ scope: HealthCopyScope? = nil) -> CopyConsent {
            HealthJoinConsent.consent(K.preset(scope == nil ? "steps" : "workout-run"), challengeStart: start, today: K.today,
                                      repo: repo, scope: scope, now: K.now)
        }
        let begun = CopyConsent(
            metric: "steps", confirmedAt: "2026-10-20T09:12:04.000Z", wordsVersion: 1, from: "2026-10-20", copyPast: true,
            pastFrom: "2026-10-01", repo: .publicRepo, origin: .challengeJoin)
        #expect(consent("2026-10-01") == begun)
        #expect(consent("2026-10-01T12:00:00.000Z") == begun)
        #expect(consent("2026-11-01T00:00:00.000+02:00").from == "2026-11-01")
        #expect(consent(nil, .publicRepo, K.a).metric == "workout" && consent(nil, .publicRepo, K.a).sport == "run")
        #expect(consent("2026-11-01").from == "2026-11-01")
        #expect(consent("2026-11-01").copyPast == false && consent("2026-11-01").pastFrom == nil)
        #expect(consent(nil).from == "2026-10-20" && consent(nil).copyPast == false)
        #expect(consent("2026-10-20").from == "2026-10-20" && consent("2026-10-20").copyPast == false)
        #expect(consent(nil, .groupSpace, K.d).scope == K.d)
    }

    /// A challenge is someone else's record: a start that isn't a day must
    /// never agree to copy every day there is.
    @Test func aStartThatIsntADay() {
        for start in ["", " ", "2026", "0000-00-00", "2026-02-30", "2026-13-01T12:00:00.000Z", " 2026-10-01", "soon", "٢٠٢٦-١٠-٠١"] {
            let consent = HealthJoinConsent.consent(K.preset("steps"), challengeStart: start, today: K.today, repo: .publicRepo,
                                                    scope: nil, now: K.now)
            #expect(consent.from == K.today && !consent.copyPast && consent.pastFrom == nil, "\(start)")
            let days = K.base.with { $0.copy = consent }
            #expect(days.publish("2019-01-01", .copyPast) == .hold(.beforeFrom), "\(start)")
            #expect(card(Self.active("steps", .device(locked: false)), start: start).checkbox?.description
                == "Each day’s steps from October 20 becomes public data, like an unlisted link.", "\(start)")
        }
    }

    /// §10.2: with copying off in this build there is no box to agree in.
    @Test func noBoxWithCopyingOff() {
        let off = HealthJoinConsent.card(state: Self.active("steps", .device(locked: false)), preset: K.preset("steps"),
                                         trackerName: "Steps", challengeStart: nil, today: K.today, isGroup: false,
                                         device: .iPhone, words: K.words, flags: HealthFlags(copying: false, minimumWordsVersion: 1))
        #expect(off == HealthJoinConsent.Card(disabledReason: "Its figures from Apple Health never leave this iPhone, so it can’t count."))
    }
}
