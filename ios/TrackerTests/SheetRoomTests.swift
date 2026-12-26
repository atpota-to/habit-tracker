// A phone's sheet while the keyboard comes and goes (docs/ios/port/
// 10-design-system.md §9.7): the system lays it out twice, and what is in it
// must stand the same in both.

import SwiftUI
import Testing
import TrackerKit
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

    /// A sheet over a window of its own, and what the keyboard does to it.
    private final class Stage {
        let page: UIHostingController<AnyView>
        private let window: UIWindow, was: UIWindow?
        private var watches: [any NSObjectProtocol] = []
        private(set) var isUp = false

        /// - Parameter isWide: In a window as wide as an iPad's.
        init(_ sheet: some View, isWide: Bool = false) async throws {
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            was = scene.keyWindow
            window = UIWindow(windowScene: scene)
            page = UIHostingController(rootView: AnyView(Color.clear.sheet(isPresented: .constant(true)) { sheet }))
            if isWide {
                window.traitOverrides.horizontalSizeClass = .regular
                window.traitOverrides.verticalSizeClass = .regular
                window.frame.size = CGSize(width: 900, height: 860)
            }
            window.rootViewController = page
            window.makeKeyAndVisible()
            on(UIResponder.keyboardDidShowNotification) { [weak self] in self?.isUp = true }
            on(UIResponder.keyboardDidHideNotification) { [weak self] in self?.isUp = false }
            try await settle { self.page.presentedViewController?.isBeingPresented == false }
        }

        isolated deinit {
            watches.forEach(NotificationCenter.default.removeObserver)
            page.dismiss(animated: false)
            window.isHidden = true
            was?.makeKey()
        }

        var sheet: UIView? { page.presentedViewController?.view }

        func on(_ name: Notification.Name, _ act: @escaping @MainActor () -> Void) {
            watches.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in MainActor.assumeIsolated(act) })
        }

        func settle(_ done: () -> Bool) async throws {
            for _ in 0..<250 where !done() { try await Task.sleep(for: .milliseconds(20)) }
        }

        /// The first of its kind in the sheet.
        func find<Part: UIView>(_ kind: Part.Type) -> Part? {
            func find(_ view: UIView) -> Part? { view as? Part ?? view.subviews.lazy.compactMap(find).first }
            return sheet.flatMap(find)
        }

        /// Once the sheet stands still over a keyboard.
        func keyboard(_ come: () -> Void) async throws {
            come()
            try await settle { isUp }
            // A simulator with the Mac's keyboard joined to it shows none.
            guard isUp else { try Test.cancel("No keyboard on the screen") }
            try await Task.sleep(for: .milliseconds(600))
        }

        func noKeyboard(_ go: () -> Void) async throws {
            go()
            try await settle { !isUp }
            try await Task.sleep(for: .milliseconds(600))
        }
    }

    /// What is on the screen of a sheet's middle, frame by frame.
    private final class Frames: NSObject {
        struct Frame { let height: CGFloat, fade: CGFloat, field: ClosedRange<CGFloat> }

        private(set) var seen: [Frame] = []
        private let field: UIView, scroll: UIScrollView
        private var link: CADisplayLink?

        init(_ field: UIView, in scroll: UIScrollView) {
            (self.field, self.scroll) = (field, scroll)
            super.init()
            link = CADisplayLink(target: self, selector: #selector(look))
            link?.add(to: .main, forMode: .common)
        }

        func stop() { link?.invalidate() }

        @objc private func look() {
            guard let middle = scroll.layer.presentation(), let drawn = field.layer.presentation() else { return }
            let part = drawn.convert(drawn.bounds, to: middle).offsetBy(dx: 0, dy: -middle.bounds.minY)
            var view: UIView? = scroll
            while let one = view, one.layer.mask?.sublayers == nil { view = one.superview }
            let fade = view?.layer.mask?.sublayers?.compactMap { $0.presentation()?.frame.maxY }.max()
            seen.append(Frame(height: middle.bounds.height, fade: fade ?? .infinity, field: part.minY...part.maxY))
        }
    }

    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone)) func whatIsInItStandsStill() async throws {
        let foot = UIView()
        let stage = try await Stage(SheetScaffold(title: "Add an account") {
            ConceptField(label: "Your handle", text: .constant(""))
        } footer: {
            Mark(view: foot).frame(height: 44)
        })
        let sheet = try #require(stage.sheet), handle = try #require(stage.find(UITextField.self))
        func top(_ view: UIView) -> CGFloat { view.convert(view.bounds, to: sheet).minY.rounded() }

        // Where what is in it stands, whenever the keyboard says something.
        let still = (field: top(handle), foot: top(foot))
        var seen: [(field: CGFloat, foot: CGFloat)] = []
        func look() { seen.append((top(handle), top(foot))) }
        stage.on(UIResponder.keyboardWillShowNotification) { look() }
        stage.on(UIResponder.keyboardWillHideNotification) { look() }
        try await stage.keyboard { handle.becomeFirstResponder() }
        try await stage.noKeyboard { handle.resignFirstResponder() }
        look()
        #expect(seen.count > 2)
        for stand in seen {
            #expect(stand.field == still.field)
            // Over a keyboard the sheet is the home indicator's room taller.
            #expect((still.foot...still.foot + 34).contains(stand.foot), "\(seen), and at rest \(still)")
        }
    }

    /// One too tall for the room over a keyboard closes with its foot, from the
    /// height it had, and has the field typed in in view all the way.
    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone)) func aTallOneKeepsItsLastFieldInView() async throws {
        let stage = try await Stage(SheetScaffold(title: "Add past") {
            Color.clear.frame(height: 340)
            ConceptField(label: "Note", text: .constant(""))
        } footer: {
            Color.clear.frame(height: 44)
        })
        let note = try #require(stage.find(UITextField.self)), scroll = try #require(stage.find(UIScrollView.self))
        let was = scroll.bounds.height, frames = Frames(note, in: scroll)
        try await stage.keyboard { note.becomeFirstResponder() }
        frames.stop()
        let height = scroll.bounds.height, at = scroll.contentOffset.y
        try #require(height < was - 60, "\(height) of \(was)")
        #expect(at > 0 && at <= scroll.contentSize.height - height + 1)
        let astray = frames.seen.filter { $0.height < height - 2 || $0.height > was + 8 }
        let hidden = frames.seen.filter { $0.field.lowerBound < 0 || $0.field.upperBound > min($0.height, $0.fade) + 2 }
        // Whatever the first of a layout says before it is drawn.
        #expect(astray.count <= 1, "\(astray), of \(frames.seen.count) from \(was) to \(height)")
        #expect(hidden.count <= 1, "\(hidden), of \(frames.seen.count) from \(was) to \(height)")
    }

    @Observable final class Steps { var isNaming = false }

    private struct TwoSteps: View {
        let steps: Steps, foot: UIView
        @FocusState private var isOn: Bool

        var body: some View {
            SheetScaffold(title: "New area") {
                if steps.isNaming {
                    ConceptField(label: "Name", text: .constant(""), focus: $isOn)
                } else {
                    Color.clear.frame(height: 900)
                }
            } footer: {
                Mark(view: foot).frame(height: 44)
            }
            .onChange(of: steps.isNaming) { isOn = $1 }
        }
    }

    /// A long step, which fades at its foot, and a short one that opens with
    /// the keyboard: its field is drawn from the first.
    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone)) func aShortStepAfterALongOneIsDrawn() async throws {
        let steps = Steps(), foot = UIView()
        let stage = try await Stage(TwoSteps(steps: steps, foot: foot))
        let sheet = try #require(stage.sheet), scroll = try #require(stage.find(UIScrollView.self))
        var frames: Frames?
        stage.on(UIResponder.keyboardWillShowNotification) {
            if frames == nil { frames = stage.find(UITextField.self).map { Frames($0, in: scroll) } }
        }
        try await stage.keyboard { steps.isNaming = true }
        frames?.stop()
        let seen = try #require(frames).seen, name = try #require(stage.find(UITextField.self))
        let hidden = seen.filter { $0.field.lowerBound < 0 || $0.field.upperBound > min($0.height, $0.fade) + 2 }
        #expect(seen.count > 5)
        #expect(hidden.count <= 1, "\(hidden), of \(seen.count)")

        // And it stands still on the way back.
        func top(_ view: UIView) -> CGFloat { view.convert(view.bounds, to: sheet).minY.rounded() }
        var stands: [(field: CGFloat, foot: CGFloat)] = []
        stage.on(UIResponder.keyboardWillHideNotification) { stands.append((top(name), top(foot))) }
        try await stage.noKeyboard { name.resignFirstResponder() }
        let still = (field: top(name), foot: top(foot))
        #expect(!stands.isEmpty)
        for stand in stands { #expect(stand == still) }
    }

    /// An iPhone's window can be as wide as an iPad's (iPhone Duo), and has its
    /// dialog then, which asks what is in it how tall to be.
    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone)) func aWideWindowsDialogHoldsAllOfIt() async throws {
        let foot = UIView()
        let stage = try await Stage(SheetScaffold(title: "Add an account") {
            ConceptField(label: "Your handle", text: .constant(""))
        } footer: {
            Mark(view: foot).frame(height: 44)
        }.environment(\.layoutMode, .desktop), isWide: true)
        let sheet = try #require(stage.sheet)
        func under() -> CGFloat { sheet.bounds.maxY - foot.convert(foot.bounds, to: sheet).maxY }
        try await stage.settle { foot.window != nil && abs(under() - DesignMetrics.Space.s6) < 1 }
        #expect(abs(under() - DesignMetrics.Space.s6) < 1, "\(sheet.bounds), and \(under()) under the buttons")
    }
}
