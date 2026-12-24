// A page's main column and the rail beside it (docs/ios/port/
// 10-design-system.md §6.4; the web's `PageColumns.jsx`). The rail goes under
// the main column where there is no room for both.

import SwiftUI

struct PageColumns<Content: View>: View {
    private let gap: PageColumnsGap
    private let mainMin: CGFloat
    private let content: Content
    @Environment(\.layoutMode) private var layout

    /// - Parameters:
    ///   - mainMin: The narrowest the main column gets beside the rail.
    ///   - content: A `MainColumn`, then a `Rail`.
    init(
        gap: PageColumnsGap = .md, mainMin: CGFloat = PageColumnsLayout.mainMin, @ViewBuilder content: () -> Content
    ) {
        self.gap = gap
        self.mainMin = mainMin
        self.content = content()
    }

    var body: some View {
        PageColumnsLayout(gap: gap.length, railMax: layout == .phone ? nil : Size.railWMax, mainMin: mainMin) { content }
    }
}

nonisolated enum PageColumnsGap: Sendable {
    case md, lg

    var length: CGFloat { self == .md ? Space.s6 : Space.s8 }
}

/// CSS's `flex: 999 1 560px` beside `flex: 1 1 300px`, wrapping.
nonisolated struct PageColumnsLayout: Layout {
    static let mainMin: CGFloat = 560

    var gap: CGFloat
    /// The widest the rail gets beside the main column; `nil` for as wide as
    /// there is room.
    var railMax: CGFloat?
    /// The narrowest the main column gets beside it.
    var mainMin = Self.mainMin

    /// The two widths, and whether they stand side by side.
    func columns(in width: CGFloat) -> (main: CGFloat, rail: CGFloat, isSplit: Bool) {
        let spare = width - gap - mainMin - Size.railWMin
        // Under the main column the rail is as wide as the page. A window
        // on the web is seldom this narrow with its sidebar; an iPad held
        // upright always is, and 340 left half the page empty.
        guard spare >= 0 else { return (width, width, false) }
        // Every thousandth point of what is left over is the rail's.
        let rail = min(Size.railWMin + spare / 1000, railMax ?? .infinity)
        return (width - gap - rail, rail, true)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let main = subviews.first else { return .zero }
        let width = proposal.width.flatMap { $0.isFinite ? max($0, 0) : nil } ?? main.sizeThatFits(.unspecified).width
        let rails = subviews.dropFirst()
        let columns = columns(in: width)
        guard !rails.isEmpty else {
            return CGSize(width: width, height: main.sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
        }
        let mainHeight = main.sizeThatFits(ProposedViewSize(width: columns.main, height: nil)).height
        let railHeight = rails.reduce(-gap) {
            $0 + gap + $1.sizeThatFits(ProposedViewSize(width: columns.rail, height: nil)).height
        }
        return CGSize(width: width, height: columns.isSplit ? max(mainHeight, railHeight) : mainHeight + gap + railHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let main = subviews.first else { return }
        let rails = subviews.dropFirst()
        let columns = columns(in: bounds.width)
        let mainWidth = rails.isEmpty ? bounds.width : columns.main
        let mainSize = main.sizeThatFits(ProposedViewSize(width: mainWidth, height: nil))
        // At no height, as `PageBodyLayout` does.
        main.place(at: bounds.origin, proposal: ProposedViewSize(width: mainWidth, height: nil))
        var origin = columns.isSplit
            ? CGPoint(x: bounds.minX + columns.main + gap, y: bounds.minY)
            : CGPoint(x: bounds.minX, y: bounds.minY + mainSize.height + gap)
        for rail in rails {
            let size = rail.sizeThatFits(ProposedViewSize(width: columns.rail, height: nil))
            rail.place(at: origin, proposal: ProposedViewSize(width: columns.rail, height: nil))
            origin.y += size.height + gap
        }
    }
}

// MARK: - The columns

/// Where the page's `MainColumn` is in the window, for what floats beside it:
/// the iPad's toasts keep to the room on its right (§9.7). The shell puts one
/// in the environment and reads it.
@Observable final class MainColumnFrame {
    /// `nil` on a page without one.
    private(set) var frame: CGRect?
    private var owner: ObjectIdentifier?

    fileprivate func set(_ frame: CGRect, by column: AnyObject) {
        owner = ObjectIdentifier(column)
        if self.frame != frame { self.frame = frame }
    }

    /// The page that is leaving never clears what the one that came in has set.
    fileprivate func clear(by column: AnyObject) {
        guard owner == ObjectIdentifier(column) else { return }
        (owner, frame) = (nil, nil)
    }
}

extension EnvironmentValues {
    @Entry var mainColumnFrame: MainColumnFrame? = nil
}

/// The page's own content. One to a screen.
struct MainColumn<Content: View>: View {
    private let content: Content
    @State private var place = Sighting()
    @Environment(\.mainColumnFrame) private var report

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s4) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                place.frame = frame
                if place.isShown { report?.set(frame, by: place) }
            }
            // Coming back to a page doesn't move it.
            .onAppear {
                place.isShown = true
                if let frame = place.frame { report?.set(frame, by: place) }
            }
            .onDisappear {
                place.isShown = false
                report?.clear(by: place)
            }
    }

    private final class Sighting {
        var frame: CGRect?
        var isShown = false
    }
}

/// What stands beside the main column: friends today, the groups.
struct Rail<Content: View>: View {
    private let label: String
    private let hideOnPhone: Bool
    private let content: Content
    @Environment(\.layoutMode) private var layout

    /// - Parameter hideOnPhone: Leaves it out in the phone's layout, where the
    ///   same things have a page of their own.
    init(label: String, hideOnPhone: Bool = false, @ViewBuilder content: () -> Content) {
        self.label = label
        self.hideOnPhone = hideOnPhone
        self.content = content()
    }

    var body: some View {
        if !(hideOnPhone && layout == .phone) {
            VStack(alignment: .leading, spacing: Space.s4) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: label))
        }
    }
}

#Preview("PageColumns") {
    ScrollView {
        PageBody {
            PageColumns {
                MainColumn {
                    ConceptCard(title: "This week", pad: .lg) { Color.clear.frame(height: 200) }
                    ConceptCard { Color.clear.frame(height: 80) }
                }
                Rail(label: "Friends and challenges") {
                    ConceptCard(title: "Friends today") { Color.clear.frame(height: 120) }
                }
            }
        }
    }
    .background(Palette.canvas)
    .environment(\.layoutMode, .desktop)
}
