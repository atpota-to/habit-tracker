// A sheet that asks instead of being swiped away (docs/ios/port/
// 13-screens-social-you.md §15.1; `DismissAttempt`): UIKit asks the
// presentation's delegate before it lets one go, and tells it when it didn't.

import Observation
import SwiftUI
import Testing
import UIKit
@testable import Tracker

@MainActor struct HeldSheetTests {
    @Observable final class Step { var asks = false }

    /// The accounts, and their question in the same sheet.
    private struct Turns: View {
        let step: Step
        let attempted: () -> Void
        var body: some View {
            if step.asks {
                ConfirmSheet(title: "Switch?", keep: ConfirmAnswer("Stay") {}, confirm: ConfirmAnswer("Switch") {})
                    .interactiveDismissDisabled()
                    .onDismissAttempt(perform: attempted)
            } else {
                SheetScaffold(title: "Accounts") { Text(verbatim: "Alex Rivera") }
            }
        }
    }

    @Test func aQuestionInPlaceOfAListIsHeld() async throws {
        let step = Step()
        var attempts = 0
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let page = UIHostingController(rootView: Color.clear.sheet(isPresented: .constant(true)) { Turns(step: step) { attempts += 1 } })
        window.rootViewController = page
        window.isHidden = false
        defer {
            page.dismiss(animated: false)
            window.isHidden = true
        }
        try await settle { page.presentedViewController?.isBeingPresented == false }
        let sheet = try #require(page.presentedViewController), presentation = try #require(sheet.presentationController)
        #expect(!sheet.isModalInPresentation)
        let own = try #require(presentation.delegate)

        step.asks = true
        // SwiftUI holds it and the relay takes its place in one update, but not
        // at one moment.
        try await settle { sheet.isModalInPresentation && presentation.delegate !== own }
        #expect(sheet.isModalInPresentation && presentation.delegate !== own)
        // What UIKit does when a swipe on a held sheet ends.
        presentation.delegate?.presentationControllerDidAttemptToDismiss?(presentation)
        #expect(attempts == 1)

        step.asks = false
        try await settle { !sheet.isModalInPresentation && presentation.delegate === own }
        #expect(!sheet.isModalInPresentation && presentation.delegate === own)
    }

    /// At most five seconds.
    private func settle(_ isDone: () -> Bool) async throws {
        for _ in 0..<250 where !isDone() { try await Task.sleep(for: .milliseconds(20)) }
    }
}
