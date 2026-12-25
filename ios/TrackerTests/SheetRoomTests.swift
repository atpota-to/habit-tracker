// A phone's sheet while the keyboard comes and goes (docs/ios/port/
// 10-design-system.md §9.7): the system lays it out twice, and what is in it
// must stand the same in both.

import SwiftUI
import Testing
import UIKit
@testable import Tracker

/// An iPhone 17's figures, whose window is 874 tall.
struct SheetRoomTests {
    private static let keyboard: CGFloat = 328, home: CGFloat = 34, tallest: CGFloat = 812

    /// With the keyboard up or not, in a sheet that leaves `room` over it.
    private func height(_ natural: CGFloat, room: CGFloat, isTyping: Bool, rested: Bool?, fills: Bool = false) -> CGFloat {
        SheetRoom(
            natural: natural, room: room, inset: isTyping ? Self.keyboard : Self.home,
            tallest: Self.tallest, spare: Self.home, rested: rested, fills: fills
        ).height
    }

    /// The keyboard covers a short sheet whole before the sheet grows, and
    /// leaves it twice too tall.
    @Test func aShortSheetStandsStill() {
        #expect(height(242, room: 0, isTyping: true, rested: false) == 276)
        #expect(height(242, room: 276, isTyping: true, rested: nil) == 276)
        #expect(height(242, room: 570, isTyping: false, rested: true) == 242)
        #expect(height(242, room: 242, isTyping: false, rested: nil) == 242)
    }

    /// One too tall for the room over a keyboard has all of that room, in the
    /// first pass and in the second.
    @Test(arguments: [500, 520, 1200] as [CGFloat]) func aTallSheetHasTheRoomThereIs(natural: CGFloat) {
        let over = Self.tallest - Self.keyboard, at = min(natural, Self.tallest - Self.home)
        #expect(height(natural, room: at + Self.home - Self.keyboard, isTyping: true, rested: false) == over)
        #expect(height(natural, room: over, isTyping: true, rested: nil) == over)
        #expect(height(natural, room: Self.tallest - Self.home, isTyping: false, rested: true) == at)
        #expect(height(natural, room: at, isTyping: false, rested: nil) == at)
    }

    /// One pulled to its full height goes back to it.
    @Test func aPulledSheetKeepsItsHeight() {
        let over = Self.tallest - Self.keyboard, full = Self.tallest - Self.home
        #expect(height(700, room: over, isTyping: true, rested: false, fills: true) == over)
        #expect(height(700, room: full, isTyping: false, rested: true, fills: true) == full)
    }

    /// Standing still, it is as tall as the sheet: pulled up, or growing with
    /// what is typed.
    @Test func atRestItHasTheSheet() {
        #expect(height(242, room: 778, isTyping: false, rested: false) == 778)
        #expect(height(242, room: 484, isTyping: true, rested: true) == 484)
        #expect(height(0, room: 484, isTyping: true, rested: false) == 484, "not measured yet")
    }
}

/// The same with the system's own keyboard, which says it comes and goes
/// between the two.
@MainActor @Suite(.serialized) struct SheetUnderAKeyboardTests {
    private struct Mark: UIViewRepresentable {
        let view: UIView
        func makeUIView(context: Context) -> UIView { view }
        func updateUIView(_ view: UIView, context: Context) {}
    }

    /// Where what is in it stands, whenever the keyboard says something.
    private final class Watch {
        var seen: [(field: CGFloat, foot: CGFloat)] = []
        var isUp = false
    }

    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone)) func whatIsInItStandsStill() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let was = scene.keyWindow, window = UIWindow(windowScene: scene), foot = UIView()
        let page = UIHostingController(rootView: Color.clear.sheet(isPresented: .constant(true)) {
            SheetScaffold(title: "Add an account") {
                ConceptField(label: "Your handle", text: .constant(""))
            } footer: {
                Mark(view: foot).frame(height: 44)
            }
        })
        window.rootViewController = page
        window.makeKeyAndVisible()
        defer {
            page.dismiss(animated: false)
            window.isHidden = true
            was?.makeKey()
        }
        func settle(_ done: () -> Bool) async throws {
            for _ in 0..<250 where !done() { try await Task.sleep(for: .milliseconds(20)) }
        }
        func field(_ view: UIView) -> UITextField? { view as? UITextField ?? view.subviews.lazy.compactMap(field).first }
        try await settle { page.presentedViewController?.isBeingPresented == false }
        let sheet = try #require(page.presentedViewController?.view), handle = try #require(field(sheet))
        func top(_ view: UIView) -> CGFloat { view.convert(view.bounds, to: sheet).minY.rounded() }

        let still = (field: top(handle), foot: top(foot)), watch = Watch()
        func on(_ name: Notification.Name, _ act: @escaping @MainActor () -> Void) -> any NSObjectProtocol {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in MainActor.assumeIsolated(act) }
        }
        let look: @MainActor () -> Void = { watch.seen.append((top(handle), top(foot))) }
        let watches = [
            on(UIResponder.keyboardWillShowNotification, look), on(UIResponder.keyboardWillHideNotification, look),
            on(UIResponder.keyboardDidShowNotification) { watch.isUp = true }, on(UIResponder.keyboardDidHideNotification) { watch.isUp = false },
        ]
        defer { watches.forEach(NotificationCenter.default.removeObserver) }
        handle.becomeFirstResponder()
        try await settle { watch.isUp }
        // A simulator with the Mac's keyboard joined to it shows none.
        guard watch.isUp else { try Test.cancel("No keyboard on the screen") }
        try await Task.sleep(for: .milliseconds(600))
        handle.resignFirstResponder()
        try await settle { !watch.isUp }
        try await Task.sleep(for: .milliseconds(600))
        look()
        #expect(watch.seen.count > 2)
        for stand in watch.seen {
            #expect(stand.field == still.field)
            // Over a keyboard the sheet is the home indicator's room taller.
            #expect((still.foot...still.foot + 34).contains(stand.foot), "\(watch.seen), and at rest \(still)")
        }
    }
}
