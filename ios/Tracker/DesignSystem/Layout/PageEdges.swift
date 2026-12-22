// What the page in front keeps along the window's edges, and the room it gives
// a toast that stays (docs/ios/port/10-design-system.md §9.7 "Placement";
// 11-screens-home-checkin.md §2.10; the web's `--toast-room`,
// `--toast-foot-room` and `--toast-hold`).
//
// Toasts are drawn in a window of their own, over sheets and covers, so they
// can't be laid out with the page: the page says here where its bars are, and
// the toasts' host says how much a page's end has to clear. One of these is in
// the environment, as `MainColumnFrame` is; the shell puts it there.
//
// Nothing here is a toast's look or its place: that is `App/Toasts/`.

import SwiftUI

@Observable final class PageEdges {
    /// A bar over the end of a page.
    private struct Foot {
        var minY: CGFloat
        var inFlow: Bool
    }

    private var insets: [ObjectIdentifier: (height: CGFloat, inFlow: Bool)] = [:]
    private var feet: [ObjectIdentifier: Foot] = [:]
    private var bars: [ObjectIdentifier: CGFloat] = [:]
    private var sheets: Set<ObjectIdentifier> = []

    /// The main column of a place's page, and of a flow's, which is in front
    /// while its cover is up. Each is its layer's `mainColumnFrame`.
    let pageColumn = MainColumnFrame()
    let flowColumn = MainColumnFrame()

    /// How far the end of the page, or of what scrolls over its foot, stays
    /// clear of what it already clears: a toast that stays sits there.
    var room: CGFloat = 0
    /// How far what is under a check-in's bar moves down for one on a phone.
    var hold: CGFloat = 0

    /// The most the front page's bars take from the window's bottom: the tab
    /// bar and the clock over it, the home indicator, the keyboard.
    func inset(inFlow: Bool) -> CGFloat { insets.values.filter { $0.inFlow == inFlow }.map(\.height).max() ?? 0 }

    /// Where the front page's own foot begins, in the window; nil without one.
    func footTop(inFlow: Bool) -> CGFloat? { feet.values.filter { $0.inFlow == inFlow }.map(\.minY).min() }

    /// The bottom of the bar of the check-in that is up; nil when none is.
    var checkinBar: CGFloat? { bars.values.max() }

    /// A sheet is over the page.
    var isSheetOpen: Bool { !sheets.isEmpty }

    fileprivate func report(inset: CGFloat?, inFlow: Bool, by owner: ObjectIdentifier) {
        if let inset {
            if insets[owner]?.height != inset || insets[owner]?.inFlow != inFlow { insets[owner] = (inset, inFlow) }
        } else if insets[owner] != nil {
            insets[owner] = nil
        }
    }

    fileprivate func report(foot minY: CGFloat?, inFlow: Bool, by owner: ObjectIdentifier) {
        if let minY {
            if feet[owner]?.minY != minY || feet[owner]?.inFlow != inFlow { feet[owner] = Foot(minY: minY, inFlow: inFlow) }
        } else if feet[owner] != nil {
            feet[owner] = nil
        }
    }

    fileprivate func report(bar maxY: CGFloat?, by owner: ObjectIdentifier) {
        if bars[owner] != maxY { bars[owner] = maxY }
    }

    fileprivate func report(sheet isOpen: Bool, by owner: ObjectIdentifier) {
        if isOpen { sheets.insert(owner) } else { sheets.remove(owner) }
    }
}

extension EnvironmentValues {
    /// nil inside a sheet, whose foot and end are no page's, and in a drawing
    /// with no app round it.
    @Entry var pageEdges: PageEdges? = nil
}

extension View {
    /// A page: says how far up its own bars reach, and keeps its end clear of a
    /// toast that stays. A page with a foot leaves that to the foot.
    func pageEnd() -> some View { modifier(PageEnd()) }

    /// A bar along the end of the page. `.scrollFoot(…)` marks its own.
    func pageFoot() -> some View { modifier(PageFoot()) }

    /// What scrolls over a foot: its end clears a toast that stays above it.
    func clearsToasts() -> some View { modifier(ClearsToasts()) }

    /// A check-in's bar: toasts sit under it.
    func checkinBar(_ isCheckin: Bool = true) -> some View { modifier(CheckinBar(isCheckin: isCheckin)) }

    /// A sheet's content: toasts keep to the top while it is up.
    func marksSheet() -> some View { modifier(SheetMark()) }
}

/// One view's reports: its last measure, and whether it is on screen. A page
/// under another, and a place that isn't showing, stay alive with theirs.
@MainActor private final class Reporter {
    var value: CGFloat?
    var isShown = false
}

private struct PageEnd: ViewModifier {
    @State private var reporter = Reporter()
    @Environment(\.pageEdges) private var edges
    @Environment(\.isInFlow) private var isInFlow
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.bottom, edges.map { $0.footTop(inFlow: isInFlow) == nil ? $0.room : 0 } ?? 0)
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { inset in
                reporter.value = inset
                report()
            }
            .onAppear {
                reporter.isShown = true
                report()
            }
            .onDisappear {
                reporter.isShown = false
                report()
            }
            .onChange(of: isEnabled) { report() }
    }

    private func report() {
        edges?.report(inset: reporter.isShown && isEnabled ? reporter.value : nil, inFlow: isInFlow, by: ObjectIdentifier(reporter))
    }
}

private struct PageFoot: ViewModifier {
    @State private var reporter = Reporter()
    @Environment(\.pageEdges) private var edges
    @Environment(\.isInFlow) private var isInFlow
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top in
                reporter.value = top
                report()
            }
            .onAppear {
                reporter.isShown = true
                report()
            }
            .onDisappear {
                reporter.isShown = false
                report()
            }
            .onChange(of: isEnabled) { report() }
    }

    private func report() {
        edges?.report(foot: reporter.isShown && isEnabled ? reporter.value : nil, inFlow: isInFlow, by: ObjectIdentifier(reporter))
    }
}

private struct ClearsToasts: ViewModifier {
    @Environment(\.pageEdges) private var edges

    func body(content: Content) -> some View { content.safeAreaPadding(.bottom, edges?.room ?? 0) }
}

private struct CheckinBar: ViewModifier {
    let isCheckin: Bool
    @State private var reporter = Reporter()
    @Environment(\.pageEdges) private var edges

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { bottom in
                reporter.value = bottom
                report()
            }
            .onAppear {
                reporter.isShown = true
                report()
            }
            .onDisappear {
                reporter.isShown = false
                report()
            }
    }

    private func report() {
        edges?.report(bar: isCheckin && reporter.isShown ? reporter.value : nil, by: ObjectIdentifier(reporter))
    }
}

private struct SheetMark: ViewModifier {
    @State private var reporter = Reporter()
    @Environment(\.pageEdges) private var edges

    func body(content: Content) -> some View {
        content
            .environment(\.pageEdges, nil)
            .onAppear { edges?.report(sheet: true, by: ObjectIdentifier(reporter)) }
            .onDisappear { edges?.report(sheet: false, by: ObjectIdentifier(reporter)) }
    }
}
