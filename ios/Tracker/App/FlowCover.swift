// The flow over the places (docs/ios/port/00-conventions.md §3.14; 10-design-system.md
// §5.5): one full-screen cover for all of them, so one flow becomes another
// without the page behind showing. The check-in and its summary sit side by
// side in it: the summary comes in from the trailing edge, and a card reopened
// from it slides back.

import SwiftUI
import TrackerKit
import UIKit

struct FlowCover: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pageEdges) private var edges
    /// Drawn while the cover goes down, when the router holds none.
    @State private var last: FlowRoute?

    var body: some View {
        ZStack {
            if let flow = router.flow ?? last { FlowScreen(flow: flow) }
        }
        .environment(\.isInFlow, true)
        .environment(\.mainColumnFrame, edges?.flowColumn)
        .animation(reduceMotion ? nil : Motion.step, value: router.flow?.isSummary)
        .background { CoverWatch(isUp: router.flowIsUp, isDown: router.flowIsDown).accessibilityHidden(true) }
        .onChange(of: router.flow, initial: true) { _, flow in if let flow { last = flow } }
    }
}

/// Says when the cover has finished coming up (`onAppear` runs as it starts)
/// and going down, and keeps VoiceOver off what is under it, which stays in the
/// window. The tab bar is UIKit's, so SwiftUI's `accessibilityHidden` doesn't
/// reach it. It asks for the status bar again when the cards' dark gives way to
/// the summary's own theme, which nothing goes up or down for.
private struct CoverWatch: UIViewControllerRepresentable {
    let isUp: () -> Void, isDown: () -> Void

    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) { (controller.isUp, controller.isDown) = (isUp, isDown) }
    /// Taken out whole, it never says that it went.
    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) { controller.isDown() }

    final class Controller: UIViewController {
        var isUp: () -> Void = {}, isDown: () -> Void = {}

        override func loadView() {
            view = UIView()
            view.isUserInteractionEnabled = false
        }

        override func viewDidLoad() {
            super.viewDidLoad()
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _) in
                // Once the cover has its new style too.
                Task { @MainActor in self.view.window?.windowScene?.updateToastsStatusBar() }
            }
        }

        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            presentingViewController?.view.accessibilityElementsHidden = true
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            presentingViewController?.view.accessibilityElementsHidden = false
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            isUp()
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            isDown()
        }
    }
}

private struct FlowScreen: View {
    let flow: FlowRoute

    var body: some View {
        switch flow {
        case .checkin(let id):
            CheckinFlowView(id: id).id(id).transition(.move(edge: .leading))
        case .checkinDone(let id, let rkey):
            CheckinSummaryView(id: id, rkey: rkey).id(id).transition(.move(edge: .trailing))
        case .newTracker(let step, let kind, let startIn):
            // One view for every step, so what was picked stays.
            NewTrackerFlow(step: step, kind: kind, startIn: startIn)
        case .newChallenge: NewChallengeFlow()
        case .newGroup: NewGroupFlow()
        }
    }
}

private extension FlowRoute {
    var isSummary: Bool {
        if case .checkinDone = self { true } else { false }
    }
}

extension View {
    /// Puts `AppRouter.flow` up over this view, with the sheets it may open.
    func flowCover(_ config: AppConfig) -> some View { modifier(FlowCoverHost(config: config)) }
}

private struct FlowCoverHost: ViewModifier {
    let config: AppConfig
    @Environment(AppRouter.self) private var router
    @Environment(LoadErrorCenter.self) private var loadErrors

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: Binding(get: { router.flow != nil }, set: { if !$0 { router.endFlow() } })) {
                FlowCover().appSheets(config, inFlow: true).environment(loadErrors.flow)
            }
    }
}

extension View {
    /// The app-wide sheets. A page and a flow over it each hold them, and the
    /// one in front draws: a covered page can't put anything up.
    func appSheets(_ config: AppConfig, inFlow: Bool) -> some View {
        modifier(AppSheets(config: config, inFlow: inFlow))
    }
}

private struct AppSheets: ViewModifier {
    let config: AppConfig
    let inFlow: Bool
    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        content
            .overlayHost(inFlow: inFlow)
            .legalSheet(config, isInFront: router.holdsSheets(inFlow: inFlow))
    }
}
