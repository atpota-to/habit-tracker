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
        #expect(value(.checkins) == "3" && value(.pause) == "Off" && value(.theme) == "Light" && value(.keys) == "On")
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

    /// A row opens a page, a sheet of its own, or somewhere else in the app.
    @Test func aPressGoesWhereItsRowSays() async throws {
        let c = try await launch()
        let model = model(c)
        for row in model.rows(settings, now: c.clock.now()) {
            model.sheet = nil
            switch row.opens {
            case .page:
                let route = try #require(row.id.route, "\(row.id)")
                model.press(row.id)
                #expect(c.router.currentPath == route.path && model.sheet == nil, "\(row.id)")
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
                    #expect(model.sheet == nil && c.router.overlays.sheet != nil)
                } else {
                    #expect(model.sheet?.row == row.id)
                }
            }
        }
    }

    /// Until the app sells anything, only a supporter has the row (C-93).
    @Test func supportIsForSupporters() async throws {
        for (stripe, reads) in [("configured", nil), ("supporter", "Supporter"), ("appstore", "Supporter")] {
            let c = try await launch("-fixture default -stripe \(stripe)")
            let model = model(c)
            c.support.readStatusTwice()
            try await wait { c.support.inputs(online: true, signedIn: true, backendConfigured: true).server != .waiting }
            #expect(model.rows(settings, now: c.clock.now()).first { $0.id == .support }?.value == reads, "\(stripe)")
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
        #expect(words.contains("https://morel.example") && words.contains("@alex.bsky.social"))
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
