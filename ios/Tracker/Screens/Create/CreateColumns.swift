// New tracker's columns on iPad (docs/ios/port/12-screens-trackers.md §11.2;
// DD4; the web's `Create.module.css`): the steps, the form and how it will
// look, side by side in a measure of 1280. A window with no room for three has
// the last one under the form. The steps and the picture stay in view while the
// form scrolls, and the form's foot stays at the window's until the form ends.

import SwiftUI
import TrackerKit

/// The steps, the form, then the preview.
nonisolated struct CreateColumns: Layout {
    /// The largest text has room for one column.
    var stacks = false

    private static let steps: (least: CGFloat, most: CGFloat) = (180, 220)
    private static let form: (least: CGFloat, most: CGFloat) = (360, 520)
    private static let preview: (least: CGFloat, most: CGFloat) = (300, 360)
    private static let measure: CGFloat = 1280

    /// Where each column stands across the width, and whether the preview is
    /// under the form.
    struct Columns: Equatable {
        var steps = CGRect.zero
        var form = CGRect.zero
        var preview = CGRect.zero
        var gap: CGFloat = 0
        var wraps = false
    }

    func columns(in window: CGFloat) -> Columns {
        let pad = Space.mainPad(width: window), room = max(min(window, Self.measure) - 2 * pad, 0)
        let start = (window - room) / 2, gap = min(max(window * 0.05 - 24, 24), 40)
        if stacks {
            let width = min(room, 680), x = (window - width) / 2
            let column = CGRect(x: x, y: 0, width: width, height: 0)
            return Columns(steps: column, form: column, preview: column, gap: Space.s6, wraps: true)
        }
        let least = Self.steps.least + Self.form.least + Self.preview.least + 2 * gap
        let wraps = room < least
        let widths = wraps ? Self.shared([Self.steps, Self.form], room - gap) : Self.shared([Self.steps, Self.form, Self.preview], room - 2 * gap)
        var out = Columns(gap: gap, wraps: wraps)
        out.steps = CGRect(x: start, y: 0, width: widths[0], height: 0)
        out.form = CGRect(x: out.steps.maxX + gap, y: 0, width: widths[1], height: 0)
        out.preview = wraps
            ? CGRect(x: out.form.minX, y: 0, width: min(out.form.width, Self.preview.most), height: 0)
            : CGRect(x: out.form.maxX + gap, y: 0, width: widths[2], height: 0)
        return out
    }

    /// CSS's `flex: 1 1 least` up to `most`: what is left over is shared
    /// alike, again until everything has it or is full.
    private static func shared(_ items: [(least: CGFloat, most: CGFloat)], _ room: CGFloat) -> [CGFloat] {
        var widths = items.map(\.least), left = room - widths.reduce(0, +)
        // Narrower than the web's own least window: the form gives way.
        guard left > 0 else {
            widths[1] = max(widths[1] + left, 0)
            return widths
        }
        while left > 0.01 {
            let open = widths.indices.filter { widths[$0] < items[$0].most }
            guard !open.isEmpty else { break }
            let each = left / CGFloat(open.count)
            for i in open {
                let more = min(each, items[i].most - widths[i])
                widths[i] += more
                left -= more
            }
        }
        return widths
    }

    private func frames(in window: CGFloat, _ subviews: Subviews) -> [CGRect] {
        let columns = columns(in: window)
        var frames = zip(subviews, [columns.steps, columns.form, columns.preview]).map { subview, frame in
            var frame = frame
            frame.size.height = subview.sizeThatFits(ProposedViewSize(width: frame.width, height: nil)).height
            return frame
        }
        guard frames.count == 3 else { return frames }
        if stacks { frames[1].origin.y = frames[0].height > 0 ? frames[0].maxY + columns.gap : 0 }
        if columns.wraps { frames[2].origin.y = max(frames[0].maxY, frames[1].maxY) + columns.gap }
        return frames
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? Self.measure
        return CGSize(width: width, height: frames(in: width, subviews).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(in: bounds.width, subviews)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(width: frame.width, height: nil))
        }
    }
}

// MARK: - Staying in view

/// A scrolling page some of whose parts stay in view while it moves under them
/// (CSS's `position: sticky`).
struct StickyPage<Content: View>: View {
    @ViewBuilder let content: Content

    fileprivate nonisolated static var space: String { "StickyPage" }

    var body: some View {
        switch ProcessInfo.processInfo.environment["FOOT"] ?? "0" {
        case "1":
            ScrollView { content.coordinateSpace(.named(Self.space)).modifier(EndsAtFoot()) }.modifier(KeepsFootClear())
        case "2":
            ScrollView { content.coordinateSpace(.named(Self.space)) }
        default: OldSticky { content }
        }
    }
}
struct OldSticky<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var footRoom: CGFloat = 0
    var body: some View {
        ScrollView { content.coordinateSpace(.named(StickyPage<EmptyView>.space)).padding(.bottom, -footRoom) }
            .safeAreaPadding(.bottom, footRoom)
            .environment(\.stickyFootRoom, $footRoom)
    }
}

/// What is scrolled to, or typed in, stops clear of the foot (CSS's
/// `scroll-padding-bottom`), and the page is as long as it was. In modifiers of
/// their own: a page drawn again as the foot changes height would be drawn with
/// what its fields held when it was last made.
private struct KeepsFootClear: ViewModifier {
    @State private var room: CGFloat = 0

    func body(content: Content) -> some View {
        content.safeAreaPadding(.bottom, room).environment(\.stickyFootRoom, $room)
    }
}

private struct EndsAtFoot: ViewModifier {
    @Environment(\.stickyFootRoom) private var room

    func body(content: Content) -> some View { content.padding(.bottom, -(room?.wrappedValue ?? 0)) }
}

extension EnvironmentValues {
    /// What a `StickyPage` keeps clear for the part that `staysAtFoot`: its
    /// height and 16 over it.
    @Entry fileprivate var stickyFootRoom: Binding<CGFloat>? = nil
}

private struct StaysAtFoot: ViewModifier {
    @Environment(\.stickyFootRoom) private var room

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.height + Space.s4 } action: { room?.wrappedValue = $0 }
            .modifier(StaysInView(edge: .bottom, distance: -(room?.wrappedValue ?? 0), end: 0))
    }
}

private struct StaysInView: ViewModifier {
    let edge: VerticalEdge
    /// From the page's top bar, or from its foot.
    let distance: CGFloat
    /// The end of what it stays inside, up from the end of the page.
    let end: CGFloat

    func body(content: Content) -> some View {
        let edge = edge, distance = distance, end = end
        content.visualEffect { content, proxy in
            let own = proxy.size.height
            // What the bars leave of the page.
            guard let window = proxy.bounds(of: .scrollView(axis: .vertical)), let page = proxy.bounds(of: .named(StickyPage<EmptyView>.space))
            else { return content.offset(y: 0) }
            let y = switch edge {
            case .top: min(max(window.minY + distance, 0), max(page.maxY - end - own, 0))
            case .bottom: min(window.maxY - distance - own, 0)
            }
            return content.offset(y: y)
        }
    }
}

extension View {
    /// Keeps a part of a `StickyPage` this far from the bar over it, until the
    /// page's content ends (`end` is its room after it).
    func staysUnderBar(_ distance: CGFloat, end: CGFloat) -> some View {
        modifier(StaysInView(edge: .top, distance: distance, end: end))
    }

    /// Keeps a part of a `StickyPage` at the foot of the window while what it
    /// comes after runs on under it.
    func staysAtFoot() -> some View { modifier(StaysAtFoot()) }
}

/// A flow's foot on iPad: under the form, and at the window's own foot while the
/// form runs on under it.
struct PadFoot: ViewModifier {
    /// A chosen swatch's ring stands out to the form's side.
    private static let side: CGFloat = 6
    /// Past the foot of any iPad's safe area.
    private static let under: CGFloat = 40

    @State private var over = false
    @Environment(\.stickyFootRoom) private var room

    func body(content: Content) -> some View {
        let room = room?.wrappedValue ?? 0
        ScrollFoot(background: Palette.canvas, over: over) { content.padding(.horizontal, Self.side) }
            // The page would show again between the foot and the window's edge.
            .background { if over { Palette.canvas.padding(.bottom, -Self.under) } }
            .padding(.horizontal, -Self.side)
            .pageFoot()
            .staysAtFoot()
            // Outside the shift, which what is inside it is measured with: where
            // the foot would be, against the end of the window.
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.bounds(of: .scrollView(axis: .vertical)).map { $0.maxY + room < proxy.size.height - 1 } ?? false
            } action: { over = $0 }
    }
}
