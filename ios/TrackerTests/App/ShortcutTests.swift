// The hardware keyboard's layers and the links to share
// (docs/ios/port/11-screens-home-checkin.md §2.12;
// 13-screens-social-you.md §1.4; 12-screens-trackers.md §1.4).

import Foundation
import SwiftUI
import Testing
import TrackerKit
import UIKit

@testable import Tracker

@MainActor struct ShortcutTests {
    private let center = ShortcutCenter()

    init() {
        center.focus = { .page }
        center.isSheetOpen = { _ in false }
    }

    private func layer(_ shortcuts: [Shortcut], inFlow: Bool = false) -> ShortcutSource {
        let source = ShortcutSource()
        source.shortcuts = shortcuts
        source.isInFlow = inFlow
        center.add(source)
        return source
    }

    @Test func theNewestScreenWinsAndMayPassItDown() {
        var ran: [String] = []
        let shell = layer([Shortcut("n", "New tracker") { ran.append("create") }, Shortcut("/", "Search") { ran.append("search") }])
        var takes = true
        let page = layer([Shortcut("/", "Search") { () -> KeyPress.Result in
            ran.append("page")
            return takes ? .handled : .ignored
        }])
        #expect(center.press("/") && ran == ["page"])
        takes = false
        #expect(center.press("/") && ran == ["page", "page", "search"])
        #expect(center.press("n") && !center.press("q"))
        center.remove(page)
        center.remove(page)
        #expect(center.press("/") && ran.last == "search")
        // The handlers are the last drawing's.
        shell.shortcuts[0] = Shortcut("n", "New tracker") { ran.append("newer") }
        #expect(center.press("N") && ran.last == "newer")
    }

    /// The setting turns off letters, digits, / and Space; the arrows stay.
    @Test func whatTheSettingTurnsOff() {
        var ran: [String] = []
        _ = layer(["n", "1", "/", "Space", "ArrowLeft"].map { key in Shortcut(key, "\(key)!") { ran.append(key) } })
        #expect(center.commands.map(\.key) == ["n", "1", "/", "Space", "ArrowLeft"])
        center.isOn = { false }
        for key in ["n", "1", "/", "Space"] { #expect(!center.press(key)) }
        #expect(center.press("ArrowLeft") && ran == ["ArrowLeft"])
        #expect(center.commands.map(\.title) == ["ArrowLeft!"])
    }

    @Test func nothingWhileAFieldOrASheetHasTheKeyboard() {
        var ran = 0
        _ = layer([Shortcut("n", "New tracker") { ran += 1 }, Shortcut("Space", "Start check-in") { ran += 1 }])
        center.focus = { .text }
        #expect(!center.press("n"))
        center.focus = { .control }
        #expect(!center.press("Space") && center.press("n"))
        center.focus = { .page }
        center.isSheetOpen = { _ in true }
        #expect(!center.press("n") && ran == 1)
    }

    /// A flow has the keyboard to itself.
    @Test func whatIsUnderAFlowGetsNoKeys() {
        var ran: [String] = [], isUp = false
        center.isFlowUp = { isUp }
        _ = layer([Shortcut("n", "New tracker") { ran.append("create") }, Shortcut("Space", "Start check-in") { ran.append("start") }])
        _ = layer([Shortcut("n", "Add a note") { ran.append("note") }], inFlow: true)
        #expect(center.press("n") && ran == ["create"])
        #expect(center.commands.map(\.title) == ["New tracker", "Start check-in"])
        isUp = true
        #expect(center.press("n") && !center.press("Space") && ran == ["create", "note"])
        #expect(center.commands.map(\.title) == ["Add a note"])
    }

    /// SwiftUI's cover is `.overFullScreen`: a flow's leaves the keys on, and
    /// what comes up over it, or an alert, takes them.
    @Test func aFlowsCoverIsNoSheet() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene), root = UIViewController(), flow = UIHostingController(rootView: Text(verbatim: "Mood"))
        window.rootViewController = root
        window.isHidden = false
        defer { window.isHidden = true }
        #expect(!KeyboardFocus.isSheetOpen(over: root, inFlow: false) && !KeyboardFocus.isSheetOpen(over: root, inFlow: true))
        flow.modalPresentationStyle = .overFullScreen
        root.present(flow, animated: false)
        #expect(!KeyboardFocus.isSheetOpen(over: root, inFlow: true))
        #expect(KeyboardFocus.isSheetOpen(over: root, inFlow: false), "a cover that is not the flow's")
        let alert = UIAlertController(title: "Delete?", message: nil, preferredStyle: .alert)
        #expect(!alert.isCover)
        // UIKit refuses to put anything over a cover that isn't in the window yet.
        // That took over two seconds on a busy Mac.
        for _ in 0..<1000 where flow.viewIfLoaded?.window == nil { try await Task.sleep(for: .milliseconds(20)) }
        try #require(flow.viewIfLoaded?.window != nil)
        flow.present(alert, animated: false)
        #expect(KeyboardFocus.isSheetOpen(over: root, inFlow: true))
    }

    /// Every key a screen binds has one on the keyboard.
    @Test func theKeysAreThere() {
        for name in ["n", "l", "/", "1", "9", "Space", "ArrowLeft", "ArrowRight", "ArrowUp", "ArrowDown", "Enter", "Escape"] {
            #expect(KeyEquivalent(shortcut: name) != nil, "\(name)")
        }
        #expect(KeyEquivalent(shortcut: "PageUp") == nil)
        #expect(KeyEquivalent(shortcut: "") == nil)
    }
}

/// Esc is each way out's own. XCTest's Esc never reaches an app on the
/// simulator (27.2), so what the system would send is sent here: the key
/// command a window holds for it. `TrackerUITests.OverlayTests` presses the
/// key's other form, ⌘.
@MainActor struct EscapeTests {
    /// A view in a window of its own, and what Esc would press there.
    private final class Stage {
        private let window: UIWindow
        private let host: UIViewController

        init(_ view: some View) throws {
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            window = UIWindow(windowScene: scene)
            host = UIHostingController(rootView: view)
            window.rootViewController = host
            window.isHidden = false
            host.view.layoutIfNeeded()
        }

        isolated deinit { window.isHidden = true }

        private var responders: [UIResponder] {
            func views(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(views) }
            return [host] + views(host.view)
        }

        /// The one that holds a command says who runs it.
        func press(_ key: String = UIKeyCommand.inputEscape) async throws {
            var found: (holder: UIResponder, command: UIKeyCommand)?
            for _ in 0..<40 where found == nil {
                for holder in responders where found == nil {
                    found = holder.keyCommands?.first { $0.input == key && $0.modifierFlags.isEmpty }.map { (holder, $0) }
                }
                if found == nil { try await Task.sleep(for: .milliseconds(50)) }
            }
            let held = try #require(found), action = try #require(held.command.action)
            let target = try #require(held.holder.target(forAction: action, withSender: held.command))
            UIApplication.shared.sendAction(action, to: target, from: held.command, for: nil)
        }
    }

    @Test func aFlowsWayOut() async throws {
        var left = 0
        let stage = try Stage(FocusScreen("New tracker", exit: FocusExit("Cancel") { left += 1 }, title: "New tracker") { Text(verbatim: "What kind") }
            .appEnvironment(.preview()))
        try await stage.press()
        #expect(left == 1)
    }

    @Test func aSheetsClose() async throws {
        var closed = 0
        let stage = try Stage(SheetScaffold(title: "Accounts", onClose: { closed += 1 }) { Text(verbatim: "You") })
        try await stage.press()
        #expect(closed == 1)
    }

    /// The foot's, where the × has none.
    @Test func aSheetsCancel() async throws {
        var kept = 0, closed = 0
        let stage = try Stage(SheetScaffold(title: "Post to Bluesky", escapeCloses: false, onClose: { closed += 1 }) {
            Text(verbatim: "Words")
        } footer: {
            Button("Cancel") { kept += 1 }.keyboardShortcut(.cancelAction)
        })
        try await stage.press()
        #expect(kept == 1 && closed == 0)
    }

    @Test func aConfirmsKeep() async throws {
        var kept = 0, left = 0
        let stage = try Stage(ConfirmSheet(title: "Leave Autumn kilometres?", keep: ConfirmAnswer("Stay") { kept += 1 },
                                           confirm: ConfirmAnswer("Leave") { left += 1 }))
        try await stage.press()
        for _ in 0..<40 where kept == 0 { try await Task.sleep(for: .milliseconds(25)) }
        #expect(kept == 1 && left == 0)
    }

    /// The end of a double press on what brought it up lands on an answer
    /// before a word is read. A key stands for the finger here.
    @Test(arguments: [true, false]) func anAnswerWaitsToBeRead(keeps: Bool) async throws {
        for _ in 0..<20 {
            var kept = 0, left = 0
            let cameUp = ContinuousClock.now
            let stage = try Stage(ConfirmSheet(title: "Leave Autumn kilometres?", keep: ConfirmAnswer("Stay", isDisabled: !keeps) { kept += 1 },
                                               confirm: ConfirmAnswer("Leave", isDisabled: keeps) { left += 1 })
                .keyboardShortcut("a", modifiers: []))
            try await stage.press("a")
            // The machine is shared: it may have been up for longer than that.
            guard cameUp.duration(to: .now) < AskedAgain.reading else { continue }
            try await Task.sleep(for: AskedAgain.reading)
            #expect(kept == 0 && left == 0)
            try await stage.press("a")
            for _ in 0..<40 where kept + left == 0 { try await Task.sleep(for: .milliseconds(25)) }
            #expect(kept == (keeps ? 1 : 0) && left == (keeps ? 0 : 1))
            return
        }
        Issue.record("never pressed soon enough")
    }
}

@MainActor struct ShareActionsTests {
    private let toasts = ToastCenter()
    private var share: ShareActions { ShareActions(links: AppLinks(origin: "https://app.example"), toasts: toasts) }
    private let me = BFFSessionInfo(did: "did:plc:me", handle: "alex.test")
    private let nameless = BFFSessionInfo(did: "did:plc:me", handle: "")

    /// `share.js` under Node, over the same people.
    @Test func theLinks() {
        #expect(share.inviteLink(me)?.absoluteString
            == "https://app.example/s?kind=referral&title=Track+with+me&handle=alex.test&to=%2F&ref=alex.test")
        #expect(share.inviteLink(nameless)?.absoluteString
            == "https://app.example/s?kind=referral&title=Track+with+me&to=%2F&ref=did%3Aplc%3Ame")
        #expect(share.inviteLink(nil)?.absoluteString == "https://app.example/s?kind=referral&title=Track+with+me&to=%2F")
        let mira = PersonRef(did: "did:plc:mira", handle: "mira.test", name: "Mira & co")
        #expect(share.profileLink(mira, me)?.absoluteString
            == "https://app.example/s?kind=profile&title=Mira+%26+co&handle=mira.test&to=%2Fprofile%2Fmira.test&ref=alex.test")
        #expect(share.profileLink(PersonRef(did: "did:plc:mira", handle: "", name: ""), nameless)?.absoluteString
            == "https://app.example/s?kind=profile&title=A+profile&to=%2Fprofile%2Fdid%253Aplc%253Amira&ref=did%3Aplc%3Ame")
        #expect(share.profileLink(PersonRef(did: "did:plc:mira", handle: "mira.test"), nil)?.absoluteString
            == "https://app.example/s?kind=profile&title=mira.test&handle=mira.test&to=%2Fprofile%2Fmira.test")
    }

    /// A build with no web app has nothing to link to.
    @Test func withNoWebApp() {
        let share = ShareActions(links: AppLinks(origin: nil), toasts: toasts)
        #expect(!share.isAvailable && share.inviteLink(me) == nil)
        #expect(!share.copyLink(share.inviteLink(me)))
        #expect(toasts.toasts.map(\.message) == ["Couldn’t copy the link"] && toasts.toasts.first?.kind == .error)
    }

    @Test func whatACopySays() {
        #expect(share.copyLink(share.inviteLink(me), what: "Invite link"))
        #expect(share.copyLink(share.profileLink(PersonRef(did: "did:plc:mira"), me)))
        #expect(toasts.toasts.map(\.message) == ["Invite link copied", "Link copied"])
        #expect(toasts.toasts.allSatisfy { $0.kind == .success })
    }
}

struct ClockReadingTests {
    @Test func itCountsOnItsOwnTrackerAlone() {
        let clock = RunningClock(trackerUri: "at://a", startedAt: "2026-10-18T19:38:00.000Z")
        let reading = ClockReading(running: clock, liveSeconds: 90)
        #expect(reading.liveFor("at://a") == 90 && reading.liveFor("at://b") == 0 && reading.liveFor(nil) == 0)
        #expect(ClockReading(running: nil, liveSeconds: 0).liveFor(nil) == 0)
    }
}
