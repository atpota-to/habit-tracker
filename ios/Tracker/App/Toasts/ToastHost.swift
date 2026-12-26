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
        background {
            ToastWindowAnchor(container: container, edges: edges, colorScheme: container.theme.colorScheme)
                .frame(width: 0, height: 0).accessibilityHidden(true)
        }
    }
}

// MARK: - The window

/// Finds the scene the app is drawn in, and keeps the toasts' window over it.
private struct ToastWindowAnchor: UIViewRepresentable {
    let container: AppContainer
    let edges: PageEdges
    let colorScheme: ColorScheme?

    func makeUIView(context: Context) -> Anchor {
        let anchor = Anchor()
        anchor.isUserInteractionEnabled = false
        anchor.make = { [container, edges] in ToastWindow(scene: $0, toasts: container.toasts, router: container.router, edges: edges) }
        return anchor
    }

    func updateUIView(_ anchor: Anchor, context: Context) { anchor.style = UIUserInterfaceStyle(colorScheme) }

    static func dismantleUIView(_ anchor: Anchor, coordinator: ()) { if ScratchGauge.mode == "ours-once" { return }; anchor.toasts = nil }

    final class Anchor: UIView {
        var make: ((UIWindowScene) -> ToastWindow)?
        static var kept: ToastWindow?
        var toasts: ToastWindow? {
            didSet { if toasts !== oldValue { oldValue?.isHidden = true } }
        }
        /// The app's theme, which the window doesn't get from the views it is over.
        var style: UIUserInterfaceStyle = .unspecified {
            didSet { ScratchGauge.said(9); ScratchGauge.shm?[10] = Int32(style.rawValue); if ScratchGauge.mode != "ours-nostyle" { toasts?.overrideUserInterfaceStyle = style } }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            ScratchGauge.log("anchor moved: window \(window.map { "hidden \($0.isHidden) key \($0.isKeyWindow)" } ?? "none"), scenes \(UIApplication.shared.connectedScenes.count), state \(window?.windowScene?.activationState.rawValue ?? -9), of \(window?.windowScene?.windows.count ?? -1) windows, Over \(Over.window != nil), mine \(toasts != nil)")
            if ScratchGauge.mode == "ours-notoast" { return }
            if ScratchGauge.mode == "ours-overstyle" { Over.show(); Over.window?.overrideUserInterfaceStyle = style; return }
            if ScratchGauge.mode == "ours-late" { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { Over.show() }; return }
            if ScratchGauge.mode == "ours-over3" { Over.through(); return }
            if ScratchGauge.mode == "ours-over2" { Over.unkeyed(); return }
            if ScratchGauge.mode == "ours-over" { Over.show(); return }
            if ScratchGauge.mode == "ours-once", let kept = Self.kept, kept.windowScene === window?.windowScene { toasts = kept; return }
            guard let scene = window?.windowScene, toasts?.windowScene !== scene, let made = make?(scene) else { return }
            if ScratchGauge.mode != "ours-nostyle" { made.overrideUserInterfaceStyle = style }
            made.isHidden = ScratchGauge.mode == "ours-hidden"
            toasts = made; if Self.kept == nil { Self.kept = ScratchGauge.mode == "ours-once" ? made : nil }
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
        if ScratchGauge.mode == "ours-own" { let c = UIViewController(); c.view.backgroundColor = .clear; rootViewController = c; return }
        let host = ToastController(rootView: ToastRegion(toasts: toasts, router: router, edges: edges, frames: frames, keyboard: keyboard))
        host.view.backgroundColor = .clear
        rootViewController = host
        if ScratchGauge.mode == "ours-mute" || ScratchGauge.mode == "ours-nohit" { isUserInteractionEnabled = false }
        if ScratchGauge.mode == "ours-clear" { let c = UIHostingController(rootView: Color.clear); c.view.backgroundColor = .clear; rootViewController = c }
        if ScratchGauge.mode == "ours-plainvc" { let c = UIViewController(); c.view.backgroundColor = .clear; rootViewController = c }
        NotificationCenter.default.addObserver(
            self, selector: #selector(keyboardMoves), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(keyboardGoes), name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    /// The system says where in the screen's own points.
    @objc private func keyboardMoves(_ note: Notification) {
        if ScratchGauge.mode == "ours-deaf" { return }
        guard let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
              let screen = note.object as? UIScreen ?? windowScene?.screen else { return }
        keyboard.height = ToastKeyboard.height(of: convert(end, from: screen.coordinateSpace), in: bounds)
    }

    @objc private func keyboardGoes() { keyboard.height = 0 }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    /// The page's field keeps the keyboard while Undo is pressed.
    override var canBecomeKey: Bool { ScratchGauge.mode == "ours-nokey" ? super.canBecomeKey : false }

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
            safeTop: safe.top, safeBottom: max(safe.bottom, keyboard.height), keyboard: keyboard.height,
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
                ToastItem(toast: toast, toasts: toasts)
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
        .animation(drawn.isEmpty && ScratchGauge.mode == "ours-mended" ? nil : Motion.sheet.unless(reduceMotion), value: keyboard.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Messages"))
        .padding(placement.edge == .top ? .top : .bottom, placement.inset)
        .padding(.horizontal, placement.side)
        .frame(maxWidth: .infinity, maxHeight: .infinity,
               alignment: Alignment(horizontal: placement.alignment, vertical: placement.edge == .top ? .top : .bottom))
        .ignoresSafeArea()
    }

    // MARK: VoiceOver

    /// Says each as it comes, a failure at once.
    private func announce(_ ids: [Int]) {
        for toast in toasts.toasts where ids.contains(toast.id) {
            var words = AttributedString(toast.kind == .error ? DesignStrings.errorPrefix + toast.message : toast.message)
            words.accessibilitySpeechAnnouncementPriority = toast.kind == .error ? .high : .default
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

/// One toast of the stack, held while a finger or the pointer is on it or focus
/// is in it, and going as the web's does.
private struct ToastItem: View {
    let toast: ToastCenter.Toast
    let toasts: ToastCenter
    @GestureState private var isTouched = false
    @State private var isHeld = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        drawn
            .simultaneousGesture(DragGesture(minimumDistance: 0).updating($isTouched) { _, touched, _ in touched = true })
            .onChange(of: isTouched || isHeld) { _, held in toasts.hold(toast.id, held) }
            .opacity(toast.leaving ? 0 : 1)
            .offset(y: toast.leaving && !reduceMotion ? Motion.toastSink : 0)
            .animation(Motion.easeInOut(DesignMetrics.Duration.fade), value: toast.leaving)
            .allowsHitTesting(!toast.leaving)
            .accessibilityHidden(toast.leaving)
    }

    private var drawn: some View {
        let onDismiss: (() -> Void)? = toast.stays ? nil : { close() }
        return ToastView(
            message: toast.message, tone: toast.kind == .error ? .error : .default, action: action, takesFocus: toast.takesFocus,
            onDismiss: onDismiss, onHold: { isHeld = $0 })
    }

    private func close() { toasts.dismiss(toast.id) }

    private var action: (label: String, run: () -> Void)? {
        guard let action = toast.action else { return nil }
        return (action.label, {
            action.perform()
            close()
        })
    }
}
