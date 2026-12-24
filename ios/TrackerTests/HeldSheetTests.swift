// A sheet that a swipe doesn't take (docs/ios/port/13-screens-social-you.md
// §15.1; `SheetScaffold`, `DismissAttempt`): UIKit asks the presentation's
// delegate before it lets one go, and tells it when it didn't.

import Observation
import SwiftUI
import Testing
import UIKit
@testable import Tracker

@MainActor struct HeldSheetTests {
    /// A sheet that is up over a window of its own.
    private struct Up {
        let window: UIWindow
        let sheet: UIViewController

        var canBeSwiped: Bool {
            guard !sheet.isModalInPresentation, let presentation = sheet.presentationController else { return false }
            return presentation.delegate?.presentationControllerShouldDismiss?(presentation) ?? true
        }

        /// What UIKit does when a swipe on a held sheet ends.
        func swipe() {
            guard let presentation = sheet.presentationController else { return }
            presentation.delegate?.presentationControllerDidAttemptToDismiss?(presentation)
        }
    }

    private func up(_ content: some View, _ run: (Up) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene), page = UIHostingController(rootView: Color.clear.sheet(isPresented: .constant(true)) { content })
        window.rootViewController = page
        window.isHidden = false
        defer {
            page.dismiss(animated: false)
            window.isHidden = true
        }
        let clock = ContinuousClock(), end = clock.now + .seconds(10)
        while page.presentedViewController?.isBeingPresented ?? true, clock.now < end { try await Task.sleep(for: .milliseconds(30)) }
        try await run(Up(window: window, sheet: try #require(page.presentedViewController)))
    }

    private func settle(_ isDone: () -> Bool) async throws {
        for _ in 0..<250 where !isDone() { try await Task.sleep(for: .milliseconds(20)) }
    }

    private var question: some View {
        ConfirmSheet(title: "Switch?", keep: ConfirmAnswer("Stay") {}, confirm: ConfirmAnswer("Switch") {})
    }

    @Test func aQuestionIsSwipedAway() async throws {
        try await up(question) { #expect($0.canBeSwiped) }
    }

    @Test func aHeldOneAsks() async throws {
        var asked = 0
        try await up(question.holdsSheet().onDismissAttempt { asked += 1 }) { up in
            #expect(!up.canBeSwiped)
            up.swipe()
            #expect(asked == 1)
        }
    }

    @Observable final class Hold { var isOn = false }

    private struct Later: View {
        let hold: Hold
        let question: AnyView
        var body: some View { question.holdsSheet(hold.isOn) }
    }

    /// A report being written, once a reason is chosen.
    @Test func oneAlreadyUpIsHeldToo() async throws {
        let hold = Hold()
        try await up(Later(hold: hold, question: AnyView(question))) { up in
            #expect(up.canBeSwiped)
            hold.isOn = true
            try await settle { !up.canBeSwiped }
            #expect(!up.canBeSwiped)
            hold.isOn = false
            try await settle { up.canBeSwiped }
            #expect(up.canBeSwiped)
        }
    }

    private struct Turns: View {
        let hold: Hold
        let question: AnyView
        var body: some View {
            Group {
                if hold.isOn { question } else { SheetScaffold(title: "Accounts") { Text(verbatim: "Alex Rivera") } }
            }
        }
    }

    /// The accounts, and their question in the same sheet.
    @Test func aQuestionInPlaceOfAListIsHeld() async throws {
        let hold = Hold()
        var asked = 0
        try await up(Turns(hold: hold, question: AnyView(question.holdsSheet().onDismissAttempt { asked += 1 }))) { up in
            #expect(up.canBeSwiped)
            hold.isOn = true
            try await settle { !up.canBeSwiped }
            up.swipe()
            #expect(!up.canBeSwiped && asked == 1)
            hold.isOn = false
            try await settle { up.canBeSwiped }
            #expect(up.canBeSwiped)
        }
    }

    @Test func nothingClosesABusyOne() async throws {
        try await up(SheetScaffold(title: "Posting", closeDisabled: true) { Text(verbatim: "Run") }) { #expect(!$0.canBeSwiped) }
    }
}
