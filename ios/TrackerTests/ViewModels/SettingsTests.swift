// The settings rows and their sheets over the sample account (docs/ios/port/
// 13-screens-social-you.md §11, §12): what the rows are read from, where a
// press goes, and what Agent access hands over. Which rows there are and their
// words are TrackerKit's `SettingsRowsTests`.

import Foundation
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct SettingsTests {
    private func launch(_ words: String = "-fixture default") async throws -> AppContainer {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
        let zone = try #require(TimeZone(identifier: "Europe/London"))
        let container = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: zone), notifications: PreviewNotifications(arguments.push))
        await container.start()
        try await wait { container.store.loadedAt != nil }
        return container
    }

    private func wait(_ isDone: () -> Bool) async throws {
        for _ in 0..<1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isDone())
    }

    private func model(_ c: AppContainer) -> SettingsRowsViewModel {
        SettingsRowsViewModel(.init(
            store: c.store, spaces: c.spaces, device: c.device, notifications: c.notifications, onboarding: c.onboarding,
            support: c.support, sync: c.sync, theme: c.theme, auth: c.auth, router: c.router, loadErrors: c.loadErrors, config: c.config,
            social: c.social, clock: c.clock))
    }

    private let you = SettingsRowsViewModel.Page(full: false, supporterInHead: true, hasKeyboard: false, canVibrate: true)
    private let settings = SettingsRowsViewModel.Page(full: true, supporterInHead: false, hasKeyboard: true, canVibrate: true)

    // MARK: The rows

    @Test func theRowsAreReadFromTheStores() async throws {
        let c = try await launch()
        let model = model(c), now = c.clock.now()
        func value(_ id: SettingsRows.RowID) -> String? { model.rows(settings, now: now).first { $0.id == id }?.value }
        #expect(value(.checkins) == "3" && value(.pause) == "Off" && value(.keys) == "On")
        c.theme.set(.dark)
        c.device.setKeyboardShortcuts(false)
        await c.store.setShowStreak(true)
        await c.store.setUnits(.imperial)
        #expect(value(.theme) == "Dark" && value(.keys) == "Off" && value(.streak) == "On" && value(.units) == "Imperial")
        // What the page and the device are decides the rest.
        let short = model.rows(you, now: now).map(\.id)
        #expect(!short.contains(.keys) && !short.contains(.haptics) && !short.contains(.agent) && short.contains(.invite))
        #expect(value(.haptics) == "Off" && value(.autoShare) == "Paused" && value(.blocked) == "2")
    }

    /// Private spaces counts the groups its page lists, and an Atmosphere
    /// Group's space is not among them.
    @Test func privateSpacesCountsItsOwnGroups() async throws {
        let c = try await launch("-fixture default -groups")
        try await wait { c.spaces.groups.count == 2 && !c.groups.mine.isEmpty }
        #expect(model(c).rows(settings, now: c.clock.now()).first { $0.id == .spaces }?.value == "1 circle")
    }

    /// A row opens a page, a sheet of its own, or somewhere else in the app.
    @Test func aPressGoesWhereItsRowSays() async throws {
        let c = try await launch()
        c.router.gate(.ready)
        let model = model(c)
        for row in model.rows(settings, now: c.clock.now()) {
            model.sheet = nil
            switch row.opens {
            case .page:
                let route = try #require(row.id.route, "\(row.id)")
                model.press(row.id)
                #expect(c.router.path(of: c.router.selectedTab).last == route && model.sheet == nil, "\(row.id)")
            case .legal(let page):
                model.press(row.id)
                #expect(c.router.legalPage == page && model.sheet == nil)
            case .action:
                #expect(!c.onboarding.open)
                model.press(row.id)
                #expect(c.onboarding.open && model.sheet == nil)
            case .sheet:
                model.press(row.id)
                if row.id == .accounts {
                    #expect(model.sheet == nil && c.router.overlays.presented != nil)
                } else {
                    #expect(model.sheet?.row == row.id)
                }
            }
        }
    }

    /// The row is there once the AppView can count Bluesky's lists, on the
    /// Settings page alone, and its sheet's switch applies at once (D-36).
    @Test func yourBlueskyFollowsAndBlocks() async throws {
        let dark = try await launch()
        await model(dark).askGraph(settings)
        #expect(!model(dark).rows(settings, now: dark.clock.now()).contains { $0.id == .bskyGraph })

        let c = try await launch("-fixture bluesky -social"), model = model(c)
        func value(_ page: SettingsRowsViewModel.Page) -> String? { model.rows(page, now: c.clock.now()).first { $0.id == .bskyGraph }?.value }
        await model.askGraph(settings)
        #expect(value(settings) == "On" && value(you) == nil)
        let sheet = BskyGraphModel(c.store)
        sheet.start()
        try await wait { if case .choices(let choices) = sheet.sheet.content { choices.count == 2 && !choices[0].note.isEmpty } else { false } }
        #expect(await sheet.set(.block, false))
        #expect(value(settings) == "Follows" && !c.store.graphSettings.blocks)
        sheet.stop()
    }

    /// Until the App Store says it sells the plans here, which no sample account
    /// asks it, only a supporter has the row (24 §8.1).
    @Test func supportIsForSupporters() async throws {
        for (stripe, reads) in [("configured", nil), ("supporter", "Supporter"), ("appstore", "Supporter")] {
            let c = try await launch("-fixture default -stripe \(stripe)")
            let model = model(c)
            try await wait { c.support.inputs(online: true, signedIn: true, backendConfigured: true).server != .unknown }
            func value() -> String? { model.rows(settings, now: c.clock.now()).first { $0.id == .support }?.value }
            #expect(value() == reads, "\(stripe)")
            c.support.offersChanged(.loading)
            #expect(value() == reads ?? "", "\(stripe)")
        }
        // `-support-state`, for the pictures.
        for (state, reads) in [(SupportSample.hidden, nil), (.offer, ""), (.billingRetry, ""), (.ending, "Supporter")] {
            let c = try await launch("-fixture default -support-state \(state.rawValue)")
            #expect(model(c).rows(settings, now: c.clock.now()).first { $0.id == .support }?.value == reads, "\(state)")
        }
    }

    /// The row and its sheet share one reading of who it was, and the sheet
    /// keeps it once the question has gone.
    @Test func anInviteIsReadOnce() async throws {
        let c = try await launch("-fixture default -social")
        let model = model(c)
        let mira = PendingReferrer(did: "did:plc:preview7harness7friend7mira", ref: "mira.bsky.social")
        model.follow(mira)
        let invite = try #require(model.invite)
        model.follow(mira)
        #expect(model.invite === invite)
        model.press(.referral)
        model.follow(nil)
        #expect(model.invite == nil && model.sheet?.invite === invite)
    }

    // MARK: Invite friends

    private func invites(_ words: String) async throws -> (AppContainer, InvitesViewModel) {
        let c = try await launch("-fixture default \(words)")
        let model = InvitesViewModel(c.social, sync: c.sync)
        model.stats.start()
        try await wait { !model.stats.isLoading }
        return (c, model)
    }

    @Test func whoJoined() async throws {
        let (_, dark) = try await invites("")
        #expect(dark.reading(dark.ladder) == .line("Counting who joined comes online soon. Your link works now."))
        #expect(!dark.offersCount(dark.reading(dark.ladder)) && dark.ladder.next == nil)

        let (_, none) = try await invites("-social")
        #expect(none.reading(none.ladder) == .line("Nobody yet.") && !none.offersCount(.line("Nobody yet.")))

        let (_, some) = try await invites("-social -referrals 12")
        #expect(some.reading(some.ladder) == .figure("12", noun: "people", xp: "1,200 XP toward your level so far."))
        #expect(some.ladder.steps.map(\.reached) == [true, true, true, false] && some.ladder.steps.map(\.current) == [false, false, true, false])
        #expect(some.ladder.next?.words == "13 more for the Champion rank")
    }

    /// Nothing proves an AppView that has no rows is one that answers.
    @Test func aZeroNobodyProvesIsHedged() async throws {
        let (_, model) = try await invites("-social empty")
        let reading = model.reading(model.ladder)
        #expect(reading == .line("Nobody yet, as far as the app can tell. The count may still be coming online.") && model.offersCount(reading))
    }

    /// A count that fails can be asked again, and the section goes on saying
    /// so until the answer is back.
    @Test func countAgainKeepsWhatTheLastOneSaid() async throws {
        let (c, model) = try await invites("-social error")
        let failed = InvitesViewModel.Reading.failed("Couldn’t count who joined just now.")
        #expect(model.reading(model.ladder) == failed && model.offersCount(failed) && !model.isCounting)
        model.countAgain()
        #expect(model.isCounting && model.reading(model.ladder) == failed)
        try await wait { !model.isCounting }
        #expect(model.reading(model.ladder) == failed)
        c.sync.set(online: false)
        #expect(model.reading(model.ladder) == .line("You’re offline. Counting who joined needs a connection."))
    }

    // MARK: Agent access

    /// How many times the host was asked for.
    private actor Asked {
        private(set) var count = 0
        func add() -> Int {
            count += 1
            return count
        }
    }

    @Test func theInstructionsNameTheHost() async throws {
        let c = try await launch()
        let asked = Asked()
        let model = AgentSheetViewModel(store: c.store, handle: "alex.bsky.social") { _ in
            _ = await asked.add()
            return "https://morel.example"
        }
        model.opened()
        let words = try #require(await model.instructions())
        #expect(words.contains("https://morel.example") && words.contains("`alex.bsky.social`"))
        #expect(model.line.hasPrefix("They name the "))
        let file = try #require(await model.skillFile())
        #expect(file.name == "SKILL.md" && String(decoding: file.data, as: UTF8.self).hasPrefix("---\n"))
        #expect(await asked.count == 1 && model.making == nil)
    }

    /// A host that never answers holds a press no longer than its wait, and is
    /// asked for again by the next one.
    @Test func aHostThatCannotBeToldIsLeftOut() async throws {
        let c = try await launch()
        let asked = Asked()
        let model = AgentSheetViewModel(store: c.store, handle: nil, wait: .milliseconds(50)) { _ in
            // As a lookup that ignores being told to stop.
            if await asked.add() == 1 { await withUnsafeContinuation { (_: UnsafeContinuation<Void, Never>) in } }
            return "https://morel.example"
        }
        let first = try #require(await model.instructions())
        #expect(!first.contains("morel.example"))
        let second = try #require(await model.instructions())
        #expect(second.contains("https://morel.example"))
    }

    // MARK: Acknowledgements

    @Test func theLicencesShip() throws {
        let licences = LicenceText.shipped
        #expect(licences.map(\.name) == ["Gabarito", "Rethink Sans"])
        for licence in licences {
            #expect(licence.blocks.contains(.heading("Preamble")) && licence.blocks.contains(.heading("Termination")))
            guard case .words(let first)? = licence.blocks.first else { Issue.record("\(licence.name)"); continue }
            #expect(first.hasPrefix("Copyright 20"))
            #expect(!licence.blocks.contains { if case .words(let words) = $0 { words.contains("---") || words.contains("  ") } else { false } })
        }
        let text = LicenceText(name: "", text: "PREAMBLE\r\nOne line\r\nand its next.\r\n\r\n-----\nAnother.")
        #expect(text.blocks == [.heading("Preamble"), .words("One line and its next."), .words("Another.")])
    }
}
