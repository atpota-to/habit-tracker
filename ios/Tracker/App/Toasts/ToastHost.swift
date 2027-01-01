// Draws the app's toasts (docs/ios/port/11-screens-home-checkin.md §2.10;
// 10-design-system.md §9.7; `src/app/effects/Toaster.jsx`) in a window of their
// own, over the sheets and the flow's cover, that lets every touch through but
// a toast's. So a toast says its words, and its Undo works, whatever is up.
//
// Where they sit is `ToastPlacement`'s; what is in front, and the room a page
// leaves for one that stays, is `PageEdges`'.

import SwiftUI
import TrackerKit
import UIKit

extension View {
    /// Puts the toasts over everything this window shows. The app's root, once.
    func toastWindow(_ container: AppContainer, edges: PageEdges) -> some View {
        modifier(ToastWindowOver(container: container, edges: edges))
    }
}

// MARK: - The window

struct ToastWindowOver: ViewModifier {
    let container: AppContainer
    let edges: PageEdges
    @State private var keeper = Keeper()

    func body(content: Content) -> some View {
        content.background {
            Finder(keeper: keeper, container: container, edges: edges, colorScheme: container.theme.colorScheme)
                .frame(width: 0, height: 0).accessibilityHidden(true)
        }
    }

    /// Holds the window for as long as the app is drawn. The view that finds
    /// the scene can't: SwiftUI makes it again as the first screens change, and
    /// each would bring a window of its own.
    @MainActor final class Keeper {
        fileprivate var toasts: ToastWindow? {
            didSet { if toasts !== oldValue { oldValue?.isHidden = true } }
        }
        /// The app's theme, which the window doesn't get from the views it is over.
        fileprivate var style: UIUserInterfaceStyle = .unspecified {
            didSet { toasts?.overrideUserInterfaceStyle = style }
        }

        isolated deinit { toasts?.isHidden = true }
    }

    /// Finds the scene the app is drawn in, and has the toasts' window over it.
    struct Finder: UIViewRepresentable {
        let keeper: Keeper
        let container: AppContainer
        let edges: PageEdges
        let colorScheme: ColorScheme?

        func makeUIView(context: Context) -> Anchor {
            let anchor = Anchor()
            anchor.isUserInteractionEnabled = false
            anchor.found = { [keeper, container, edges] scene in
                guard keeper.toasts?.windowScene !== scene else { return }
                let made = ToastWindow(scene: scene, toasts: container.toasts, router: container.router, edges: edges)
                made.overrideUserInterfaceStyle = keeper.style
                made.isHidden = false
                keeper.toasts = made
            }
            return anchor
        }

        func updateUIView(_ anchor: Anchor, context: Context) { keeper.style = UIUserInterfaceStyle(colorScheme) }
    }

    final class Anchor: UIView {
        fileprivate var found: ((UIWindowScene) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let scene = window?.windowScene { found?(scene) }
        }
    }
}

/// The part of the window a toast is in: the rest is the app's.
final class ToastFrames {
    var frames: [Int: CGRect] = [:]

    func contains(_ point: CGPoint) -> Bool { frames.values.contains { $0.contains(point) } }
}

/// How much of the window the keyboard covers. The toasts' window is never key,
/// so its safe area doesn't have the keyboard in it.
@Observable final class ToastKeyboard {
    fileprivate(set) var height: CGFloat = 0

    /// The part of a window a keyboard covers from its foot. One that floats, or
    /// a number pad in a popover, covers none.
    static func height(of keyboard: CGRect, in window: CGRect) -> CGFloat {
        guard !keyboard.isEmpty, keyboard.maxY >= window.maxY, keyboard.minX <= window.minX, keyboard.maxX >= window.maxX else { return 0 }
        return max(0, window.maxY - keyboard.minY)
    }
}

private final class ToastWindow: UIWindow {
    private let frames = ToastFrames()
    private let keyboard = ToastKeyboard()

    init(scene: UIWindowScene, toasts: ToastCenter, router: AppRouter, edges: PageEdges) {
        super.init(windowScene: scene)
        // Over the app and its sheets, under the system's alerts and keyboard.
        windowLevel = .normal + 1
        backgroundColor = .clear
        let host = ToastController(rootView: ToastRegion(toasts: toasts, router: router, edges: edges, frames: frames, keyboard: keyboard))
        host.view.backgroundColor = .clear
        rootViewController = host
        NotificationCenter.default.addObserver(
            self, selector: #selector(keyboardMoves), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(keyboardGoes), name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    /// The system says where in the screen's own points.
    @objc private func keyboardMoves(_ note: Notification) {
        guard let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
              let screen = note.object as? UIScreen ?? windowScene?.screen else { return }
        keyboard.height = ToastKeyboard.height(of: convert(end, from: screen.coordinateSpace), in: bounds)
    }

    @objc private func keyboardGoes() { keyboard.height = 0 }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    /// The page's field keeps the keyboard while Undo is pressed.
    override var canBecomeKey: Bool { false }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        frames.contains(point) ? super.hitTest(point, with: event) : nil
    }
}

private final class ToastController: UIHostingController<ToastRegion> {
    /// The status bar is the app's: a check-in's page is dark in both themes.
    override var preferredStatusBarStyle: UIStatusBarStyle { front.map { $0.statusBarOverSolid ?? $0.preferredStatusBarStyle } ?? .default }
    override var prefersStatusBarHidden: Bool { front?.prefersStatusBarHidden ?? false }

    private var front: UIViewController? {
        var controller = view.window?.windowScene?.windows.first { !($0 is ToastWindow) }?.rootViewController
        while let next = controller?.presentedViewController, !next.isBeingDismissed, next.isCover {
            controller = next
        }
        return controller
    }
}

extension UIWindowScene {
    /// The toasts' window is the one the system asks for the status bar, and it
    /// answers for the page in front. A page that changes its style in place
    /// says so here.
    func updateToastsStatusBar() {
        for case let window as ToastWindow in windows { window.rootViewController?.setNeedsStatusBarAppearanceUpdate() }
    }
}

extension UIViewController {
    /// The clock over a page's colour, drawn as the bar's own words are
    /// (`SolidPage`). Left to itself the system reads the colour under it, and
    /// over the brown and the grey it takes black, where the page's words are
    /// white. Nil where the bar has the page's own theme.
    var statusBarOverSolid: UIStatusBarStyle? {
        var last = self, bar: UINavigationBar?
        while let next = last.childForStatusBarStyle {
            last = next
            if let stack = next as? UINavigationController { bar = stack.navigationBar }
        }
        guard let drawn = bar?.traitCollection.userInterfaceStyle, drawn != last.traitCollection.userInterfaceStyle else { return nil }
        return drawn == .dark ? .lightContent : .darkContent
    }
}

/// Asks for the status bar again as a page comes and goes, and when its bar
/// takes another scheme.
struct StatusBarWatch: UIViewControllerRepresentable {
    let scheme: ColorScheme?

    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) { controller.scheme = scheme }

    final class Controller: UIViewController {
        var scheme: ColorScheme? { didSet { if scheme != oldValue { ask() } } }
        /// Kept, as a page that has gone is in no window.
        private weak var scene: UIWindowScene?

        override func loadView() {
            view = UIView()
            view.isUserInteractionEnabled = false
        }

        override func viewDidLoad() {
            super.viewDidLoad()
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _) in self.ask() }
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            scene = view.window?.windowScene
            ask()
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            ask()
        }

        /// Once the bar has it too.
        private func ask() {
            Task { @MainActor [weak scene] in scene?.updateToastsStatusBar() }
        }
    }
}

private extension UIUserInterfaceStyle {
    init(_ scheme: ColorScheme?) {
        self = switch scheme {
        case .light: .light
        case .dark: .dark
        default: .unspecified
        }
    }
}

// MARK: - The stack

private struct ToastRegion: View {
    let toasts: ToastCenter
    let router: AppRouter
    let edges: PageEdges
    let frames: ToastFrames
    let keyboard: ToastKeyboard
    @State private var heights: [Int: CGFloat] = [:]
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let page = page(proxy), placement = ToastPlacement(page)
            let drawn = placement.ordered(toasts.toasts, stays: \.stays), items = items(drawn)
            // What the page is measured with, not its measures: those change more
            // than once in a frame, and SwiftUI leaves out all but the first.
            let asked = [placement.room(for: items, on: page, was: edges.room), placement.hold(for: items, on: page, was: edges.hold)]
            stack(drawn, placement)
                .onChange(of: asked, initial: true) { _, asked in
                    guard asked != [edges.room, edges.hold] else { return }
                    withAnimation(Motion.sheet.unless(reduceMotion)) { (edges.room, edges.hold) = (asked[0], asked[1]) }
                }
        }
        .narrowsWindowForLargeText()
        .onChange(of: toasts.toasts.map(\.id)) { old, new in announce(new.filter { !old.contains($0) }) }
        .onChange(of: toasts.toasts.filter(\.leaving).map(\.id)) { old, new in
            if new.contains(where: { !old.contains($0) && hasVoiceOver($0) }) { landVoiceOver() }
        }
    }

    /// What is in front, in the window's own points.
    private func page(_ proxy: GeometryProxy) -> ToastPlacement.Page {
        let safe = proxy.safeAreaInsets, inFlow = router.flow != nil
        return ToastPlacement.Page(
            size: CGSize(width: proxy.size.width + safe.leading + safe.trailing, height: proxy.size.height + safe.top + safe.bottom),
            safeTop: safe.top, controls: .windowControls(in: proxy), safeBottom: max(safe.bottom, keyboard.height), keyboard: keyboard.height,
            layout: LayoutMode(width: widthClass, height: heightClass), isSheetOpen: edges.isSheetOpen,
            checkinBar: inFlow ? edges.checkinBar : nil, bottomInset: edges.inset(inFlow: inFlow),
            footTop: edges.footTop(inFlow: inFlow), columnMaxX: (inFlow ? edges.flowColumn : edges.pageColumn).frame?.maxX,
            isLargeText: typeSize.isAccessibilitySize)
    }

    /// The ones that hold a place: one on its way out asks for nothing.
    private func items(_ drawn: [ToastCenter.Toast]) -> [ToastPlacement.Item] {
        drawn.filter { !$0.leaving }.compactMap { toast in heights[toast.id].map { ToastPlacement.Item(height: $0, stays: toast.stays) } }
    }

    private func stack(_ drawn: [ToastCenter.Toast], _ placement: ToastPlacement) -> some View {
        VStack(alignment: placement.alignment, spacing: ToastPlacement.gap) {
            ForEach(drawn) { toast in
                ToastItem(toast: toast, toasts: toasts, top: placement.edge == .top)
                    .frame(maxWidth: placement.width)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                        frames.frames[toast.id] = toast.leaving ? nil : frame
                        if heights[toast.id] != frame.height { heights[toast.id] = frame.height }
                    }
                    .onChange(of: toast.leaving) { _, leaving in if leaving { frames.frames[toast.id] = nil } }
                    .onDisappear {
                        frames.frames[toast.id] = nil
                        heights[toast.id] = nil
                    }
                    .transition(.asymmetric(insertion: reduceMotion ? .opacity : .opacity.combined(with: .offset(y: Motion.toastRise)),
                                            removal: .identity))
            }
        }
        .animation(Motion.sheet.reduced(reduceMotion), value: drawn.map(\.id))
        .animation(Motion.sheet.unless(reduceMotion), value: keyboard.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Messages"))
        .padding(placement.edge == .top ? .top : .bottom, placement.inset)
        .padding(.horizontal, placement.side)
        .frame(maxWidth: .infinity, maxHeight: .infinity,
               alignment: Alignment(horizontal: placement.alignment, vertical: placement.edge == .top ? .top : .bottom))
        .ignoresSafeArea()
    }

    // MARK: VoiceOver

    /// Says each as it comes, and to its end: at the default, VoiceOver going on
    /// to another control, as most presses that toast make it, cuts it off.
    private func announce(_ ids: [Int]) {
        for toast in toasts.toasts where ids.contains(toast.id) {
            var words = AttributedString(toast.kind == .error ? DesignStrings.errorPrefix + toast.message : toast.message)
            words.accessibilitySpeechAnnouncementPriority = .high
            AccessibilityNotification.Announcement(words).post()
        }
    }

    private func hasVoiceOver(_ id: Int) -> Bool {
        guard UIAccessibility.isVoiceOverRunning, let frame = frames.frames[id],
              let focused = UIAccessibility.focusedElement(using: .notificationVoiceOver) as? NSObject else { return false }
        let at = focused.accessibilityFrame
        return frame.contains(CGPoint(x: at.midX, y: at.midY))
    }

    /// The one it was in has gone: back to the page. A sheet keeps its own.
    private func landVoiceOver() {
        if !edges.isSheetOpen { AccessibilityNotification.LayoutChanged().post() }
    }
}

extension ToastCenter.Toast {
    /// It stands for a state: no close button, and it goes when the state does.
    var stays: Bool { !dismissible }
}

/// A finger dragging a toast: which way, and how far it has come. What counts
/// as a drag, and when letting go sends the toast away, is `ToastSwipe`'s.
struct ToastDrag {
    private(set) var offset = ToastSwipe.Offset()
    private var axis: ToastSwipe.Axis?
    private var onControl: Bool?
    private var settledAt: ContinuousClock.Instant?

    /// Its finger moved: from where it came down, and by how much.
    /// - Parameters:
    ///   - controls: Where the toast's buttons are.
    ///   - top: The toast is in the top half of the window.
    mutating func move(from start: CGPoint, by distance: CGSize, controls: [CGRect], top: Bool) {
        let isOnControl = onControl ?? controls.contains { $0.contains(start) }
        onControl = isOnControl
        guard let along = axis ?? ToastSwipe.axis(distance.width, distance.height, onControl: isOnControl) else { return }
        axis = along
        offset = ToastSwipe.offset(along, distance.width, distance.height, top: top)
    }

    /// It was let go, or taken from the finger (`seconds` is nil): whether the
    /// toast goes. Short of that it settles back.
    mutating func end(after seconds: Double?, top: Bool, now: ContinuousClock.Instant = .now) -> Bool {
        defer { (axis, onControl) = (nil, nil) }
        guard let axis else { return false }
        settledAt = now
        if let seconds, ToastSwipe.sendsAway(axis, offset, top: top, seconds: seconds) { return true }
        offset = .init()
        return false
    }

    /// A button under a finger that drags, or has just let go, isn't pressed.
    func takesPress(now: ContinuousClock.Instant = .now) -> Bool {
        axis == nil && settledAt.map { now - $0 > .milliseconds(350) } ?? true
    }
}

/// One toast of the stack, held while a finger or the pointer is on it or focus
/// is in it, and going as the web's does: by its button or its clock, or pushed
/// away sideways or toward the edge it came from.
private struct ToastItem: View {
    let toast: ToastCenter.Toast
    let toasts: ToastCenter
    /// The toasts are at the top of the window.
    let top: Bool
    @GestureState private var isTouched = false
    @State private var isHeld = false
    @State private var drag = ToastDrag()
    @State private var began: Date?
    @State private var controls: [CGRect] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isPushed = drag.offset != .init(), on: CGFloat = toast.leaving && !reduceMotion ? 2 : 1
        drawn
            .simultaneousGesture(touch)
            .onChange(of: isTouched || isHeld) { _, held in toasts.hold(toast.id, held) }
            // A touch the system took away has no end of its own.
            .onChange(of: isTouched) { _, touched in if !touched, began != nil { letGo(after: nil) } }
            .opacity(toast.leaving ? 0 : ToastSwipe.opacity(drag.offset))
            // One pushed away goes on the way it was going.
            .offset(x: drag.offset.dx * on, y: drag.offset.dy * on)
            .offset(y: toast.leaving && !isPushed && !reduceMotion ? Motion.toastSink : 0)
            .animation(Motion.easeInOut(DesignMetrics.Duration.fade), value: toast.leaving)
            .allowsHitTesting(!toast.leaving)
            .accessibilityHidden(toast.leaving)
    }

    private var drawn: some View {
        let onDismiss: (() -> Void)? = toast.stays ? nil : { if drag.takesPress() { close() } }
        return ToastView(
            message: toast.message, tone: toast.kind == .error ? .error : .default, action: action, takesFocus: toast.takesFocus,
            onDismiss: onDismiss, onHold: { isHeld = $0 }, onControls: { controls = $0 })
    }

    /// Every touch holds the toast; one that travels takes it along. In the
    /// window's points, which stay put as the toast moves.
    private var touch: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isTouched) { _, touched, _ in touched = true }
            .onChanged { value in
                // One that stands for a state goes when that does.
                guard !toast.stays, !toast.leaving else { return }
                if began == nil { began = value.time }
                drag.move(from: value.startLocation, by: value.translation, controls: controls, top: top)
            }
            .onEnded { value in
                guard let began else { return }
                letGo(after: value.time.timeIntervalSince(began))
            }
    }

    private func letGo(after seconds: Double?) {
        began = nil
        var after = drag
        let goes = after.end(after: seconds, top: top)
        withAnimation(goes ? nil : Motion.sheet.unless(reduceMotion)) { drag = after }
        if goes { close() }
    }

    private func close() { toasts.dismiss(toast.id) }

    private var action: (label: String, run: () -> Void)? {
        guard let action = toast.action else { return nil }
        return (action.label, {
            guard drag.takesPress() else { return }
            action.perform()
            close()
        })
    }
}
