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

    static func dismantleUIView(_ anchor: Anchor, coordinator: ()) { anchor.toasts = nil }

    final class Anchor: UIView {
        var make: ((UIWindowScene) -> ToastWindow)?
        var toasts: ToastWindow? {
            didSet { if toasts !== oldValue { oldValue?.isHidden = true } }
        }
        /// The app's theme, which the window doesn't get from the views it is over.
        var style: UIUserInterfaceStyle = .unspecified {
            didSet { toasts?.overrideUserInterfaceStyle = style }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let scene = window?.windowScene, toasts?.windowScene !== scene, let made = make?(scene) else { return }
            made.overrideUserInterfaceStyle = style
            made.isHidden = false
            toasts = made
        }
    }
}

/// The part of the window a toast is in: the rest is the app's.
final class ToastFrames {
    var frames: [Int: CGRect] = [:]

    func contains(_ point: CGPoint) -> Bool { frames.values.contains { $0.contains(point) } }
}

private final class ToastWindow: UIWindow {
    private let frames = ToastFrames()

    init(scene: UIWindowScene, toasts: ToastCenter, router: AppRouter, edges: PageEdges) {
        super.init(windowScene: scene)
        // Over the app and its sheets, under the system's alerts and keyboard.
        windowLevel = .normal + 1
        backgroundColor = .clear
        let host = ToastController(rootView: ToastRegion(toasts: toasts, router: router, edges: edges, frames: frames))
        host.view.backgroundColor = .clear
        rootViewController = host
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    /// The page's field keeps the keyboard while Undo is pressed.
    override var canBecomeKey: Bool { false }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        frames.contains(point) ? super.hitTest(point, with: event) : nil
    }
}

private final class ToastController: UIHostingController<ToastRegion> {
    /// The status bar is the app's: a check-in's page is dark in both themes.
    override var preferredStatusBarStyle: UIStatusBarStyle { front?.preferredStatusBarStyle ?? .default }
    override var prefersStatusBarHidden: Bool { front?.prefersStatusBarHidden ?? false }

    private var front: UIViewController? {
        var controller = view.window?.windowScene?.windows.first { !($0 is ToastWindow) }?.rootViewController
        while let next = controller?.presentedViewController, !next.isBeingDismissed, next.modalPresentationStyle == .fullScreen {
            controller = next
        }
        return controller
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
    @State private var heights: [Int: CGFloat] = [:]
    /// The bottom of the window without the keyboard.
    @State private var container: CGFloat = 0
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let page = page(proxy), placement = ToastPlacement(page)
            let drawn = placement.ordered(toasts.toasts, stays: \.stays)
            stack(drawn, placement)
                .onChange(of: Asked(page: page, items: items(drawn)), initial: true) { _, asked in
                    let placement = ToastPlacement(asked.page)
                    let room = placement.room(for: asked.items, on: asked.page, was: edges.room)
                    let hold = placement.hold(for: asked.items, on: asked.page, was: edges.hold)
                    guard room != edges.room || hold != edges.hold else { return }
                    withAnimation(Motion.sheet.unless(reduceMotion)) { (edges.room, edges.hold) = (room, hold) }
                }
        }
        .background {
            Color.clear.ignoresSafeArea(.keyboard)
                .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { container = $0 }
        }
        .onChange(of: toasts.toasts.map(\.id)) { old, new in announce(new.filter { !old.contains($0) }) }
        .onChange(of: toasts.toasts.filter(\.leaving).map(\.id)) { old, new in
            if new.contains(where: { !old.contains($0) && hasVoiceOver($0) }) { landVoiceOver() }
        }
    }

    private struct Asked: Equatable {
        var page: ToastPlacement.Page
        var items: [ToastPlacement.Item]
    }

    /// What is in front, in the window's own points.
    private func page(_ proxy: GeometryProxy) -> ToastPlacement.Page {
        let safe = proxy.safeAreaInsets, inFlow = router.flow != nil
        return ToastPlacement.Page(
            size: CGSize(width: proxy.size.width + safe.leading + safe.trailing, height: proxy.size.height + safe.top + safe.bottom),
            safeTop: safe.top, safeBottom: safe.bottom, keyboard: safe.bottom > container ? safe.bottom : 0,
            layout: widthClass == .regular ? .desktop : .phone, isSheetOpen: edges.isSheetOpen,
            checkinBar: inFlow ? edges.checkinBar : nil, bottomInset: edges.inset(inFlow: inFlow),
            footTop: edges.footTop(inFlow: inFlow), columnMaxX: (inFlow ? edges.flowColumn : edges.pageColumn).frame?.maxX)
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
            var words = AttributedString(toast.kind == .error ? "Error: \(toast.message)" : toast.message)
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
    @State private var isFocused = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ToastLine(toast: toast) { toasts.dismiss(toast.id) }
            .onHover { isFocused = $0 }
            .simultaneousGesture(DragGesture(minimumDistance: 0).updating($isTouched) { _, touched, _ in touched = true })
            .onChange(of: isTouched || isFocused) { _, held in toasts.hold(toast.id, held) }
            .opacity(toast.leaving ? 0 : 1)
            .offset(y: toast.leaving && !reduceMotion ? Motion.toastSink : 0)
            .animation(Motion.easeInOut(DesignMetrics.Duration.fade), value: toast.leaving)
            .allowsHitTesting(!toast.leaving)
            .accessibilityHidden(toast.leaving)
    }
}

private struct ToastLine: View {
    let toast: ToastCenter.Toast
    let close: () -> Void

    var body: some View {
        HStack(spacing: Space.s3) {
            Text(verbatim: toast.message).type(.secondary, weight: .bold).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let action = toast.action {
                Button {
                    action.perform()
                    close()
                } label: {
                    Text(verbatim: action.label).type(.secondary, weight: .heavy).frame(minHeight: Size.target)
                }
                .buttonStyle(.plain)
            }
            if toast.dismissible {
                Button(action: close) { ConceptIconView(.close, size: 16).frame(width: Size.target, height: Size.target) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: "Dismiss"))
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(.leading, Space.s4)
        .padding(.trailing, toast.dismissible ? 0 : Space.s4)
        .frame(maxWidth: .infinity, minHeight: Size.fieldH)
        .background(Palette.surface, in: .rounded(Radius.field))
        .accessibilityElement(children: .contain)
    }
}
