// The splash (docs/ios/port/11-screens-home-checkin.md §2.1a; the web's
// `src/ui/splash.js`, `src/ui/splash.css`): the app's mark in motion and its
// name, while the app loads for nobody it knows. When each part moves is
// `SplashMotion`'s and the drawing is `SplashMark`'s, both in TrackerKit; the
// paints are the `--brand-*` tokens, the same in both themes.
//
// Hidden from VoiceOver: the page under it says it is loading.

import SwiftUI
import TrackerKit

struct BootSplash: View {
    /// When the wait began.
    let began: Date
    @Environment(\.layoutMode) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Still, it only fades in, which needs few frames.
        TimelineView(.animation(minimumInterval: reduceMotion ? 1.0 / 30 : nil)) { moment in
            let frame = SplashMotion.frame(after: moment.date.timeIntervalSince(began), still: reduceMotion)
            VStack(spacing: Space.s4) {
                SplashTile(frame: frame, side: layout == .phone ? 96 : 112)
                Text(verbatim: AppInfo.name).type(.button, weight: .heavy).foregroundStyle(Palette.ink).lineLimit(1)
            }
            // The line of words the web keeps under the name, empty here, so
            // the mark stands where the web's does.
            .padding(.bottom, Space.s1 + 18)
            .opacity(frame.opacity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// The mark on its tile, as it stands in one frame.
struct SplashTile: View {
    let frame: SplashFrame
    let side: CGFloat

    var body: some View {
        let tile = RoundedRectangle.rounded(side * SplashMark.cornerShare)
        Canvas { context, _ in draw(in: context) }
            .background(Palette.checkin)
            .clipShape(tile)
            .innerRing(Palette.solidRing, in: tile)
            .frame(width: side, height: side)
            .scaleEffect(frame.tileScale)
    }

    /// Every path is set down in the canvas's own points, so the shadows all
    /// fall one way, however far a sheet is turned.
    private func draw(in context: GraphicsContext) {
        for (sheet, turn) in zip(SplashMark.sheets, frame.turns) {
            let path = rounded(SplashMark.sheet).applying(placed(turn))
            var shaded = context
            shaded.addFilter(.shadow(color: Palette.brandShadow.opacity(SplashMark.shadow.opacity), radius: SplashMark.shadow.blur * scale,
                                     x: SplashMark.shadow.dx * scale, y: SplashMark.shadow.dy * scale))
            shaded.fill(path, with: .color(color(sheet.paint)))
        }
        // On the front sheet, and turned with it.
        let front = placed(frame.turns.last ?? 0)
        for cell in SplashMark.cells {
            let box = SplashMark.Box(x: cell.x, y: cell.y, width: SplashMark.cellSize, height: SplashMark.cellSize, radius: SplashMark.cellRadius)
            context.fill(rounded(box).applying(front), with: .color(color(.cell)))
            guard let day = cell.day else { continue }
            let stands = frame.days[day]
            guard stands.opacity > 0 else { continue }
            var ticked = context
            ticked.opacity = stands.opacity
            ticked.fill(rounded(box).applying(scaled(stands.scale, about: box)).applying(front), with: .color(color(cell.paint)))
        }
    }

    /// A point of the drawing's grid, in points.
    private var scale: CGFloat { side / SplashMark.size * SplashMark.fit }

    /// From the grid to the canvas: turned about the stack's foot, then set on
    /// the tile (`stackTransform`).
    private func placed(_ degrees: Double) -> CGAffineTransform {
        let (pivot, middle) = (SplashMark.pivot, SplashMark.middle)
        return CGAffineTransform(translationX: -pivot.x, y: -pivot.y)
            .concatenating(CGAffineTransform(rotationAngle: degrees * .pi / 180))
            .concatenating(CGAffineTransform(translationX: pivot.x - middle.x, y: pivot.y - middle.y))
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: side / 2, y: side / 2))
    }

    private func scaled(_ by: Double, about box: SplashMark.Box) -> CGAffineTransform {
        let (x, y) = (box.x + box.width / 2, box.y + box.height / 2)
        return CGAffineTransform(translationX: -x, y: -y)
            .concatenating(CGAffineTransform(scaleX: by, y: by))
            .concatenating(CGAffineTransform(translationX: x, y: y))
    }

    private func rounded(_ box: SplashMark.Box) -> Path {
        Path(roundedRect: CGRect(x: box.x, y: box.y, width: box.width, height: box.height), cornerRadius: box.radius, style: .circular)
    }

    private func color(_ paint: SplashMark.Paint) -> Color {
        switch paint {
        case .sheet: Palette.brandSheet
        case .paper: Palette.brandPaper
        case .paperFar: Palette.brandPaperFar
        case .cell: Palette.brandCell
        case .brick: Palette.brandBrick
        case .mustard: Palette.brandMustard
        case .moss: Palette.brandMoss
        case .slate: Palette.brandSlate
        case .plum: Palette.brandPlum
        }
    }
}

/// Draws the splash over the gate while `isUp`. What follows takes its place at
/// once where it hadn't come up yet, and is dissolved into where it had.
struct SplashCover: ViewModifier {
    let isUp: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var began = Date.now
    @State private var isHeld = true

    func body(content: Content) -> some View {
        content
            .overlay {
                if isUp || isHeld { BootSplash(began: began).transition(.opacity) }
            }
            .onChange(of: isUp, initial: true) { was, now in
                if now {
                    if !was { began = .now }
                    isHeld = true
                } else if !reduceMotion, was, SplashMotion.isShowing(after: Date.now.timeIntervalSince(began)) {
                    withAnimation(Motion.reveal) { isHeld = false }
                } else {
                    isHeld = false
                }
            }
    }
}

#Preview("Splash") {
    BootSplash(began: .now).background(Palette.page)
}
