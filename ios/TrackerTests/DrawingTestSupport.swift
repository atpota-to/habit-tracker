// What the design-system tests measure a view with: the pixels it paints, and
// the size and baselines SwiftUI gives it. All at the ordinary text size,
// whatever the simulator was left at, unless the view sets its own.

import SwiftUI
import Testing
import TrackerKit
import UIKit

/// A colour's channels as the tokens write them: sRGB, 0 to 255, and an alpha
/// of 0 to 1.
nonisolated func channels(_ colour: UIColor, _ style: UIUserInterfaceStyle) -> RGBA {
    var (r, g, b, a) = (CGFloat.zero, CGFloat.zero, CGFloat.zero, CGFloat.zero)
    colour.resolvedColor(with: UITraitCollection(userInterfaceStyle: style)).getRed(&r, green: &g, blue: &b, alpha: &a)
    return RGBA(r: Double(r) * 255, g: Double(g) * 255, b: Double(b) * 255, a: Double(a))
}

nonisolated func isNear(_ a: RGBA, _ b: RGBA, within tolerance: Double = 0.01) -> Bool {
    abs(a.r - b.r) <= tolerance && abs(a.g - b.g) <= tolerance && abs(a.b - b.b) <= tolerance
        && abs(a.a - b.a) <= max(tolerance / 255, 0.0001)
}

/// A view drawn to pixels, `scale` of them to a point.
struct Painted {
    let scale: Double
    let width: Int
    let height: Int
    private let pixels: [UInt8]

    @MainActor init(_ view: some View, scale: Double = 4) throws {
        let renderer = ImageRenderer(content: view.dynamicTypeSize(.large))
        renderer.scale = scale
        var painted = try Painted(try #require(renderer.cgImage), scale: scale)
        // On a busy Mac the first pictures after a launch can come out empty.
        for _ in 0..<20 where painted.isEmpty {
            RunLoop.main.run(until: .now + 0.05)
            painted = try Painted(try #require(renderer.cgImage), scale: scale)
        }
        self = painted
    }

    /// The same, drawn in a window as the app draws it. `ImageRenderer` (iOS
    /// 27.2) paints a text with both an exact line height and a minimum scale
    /// factor away from where it is.
    @MainActor static func inWindow(_ view: some View, size: CGSize, scale: Double = 4) throws -> Painted {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: view.dynamicTypeSize(.large))
        host.safeAreaRegions = []
        host.view.backgroundColor = .clear
        window.backgroundColor = .clear
        window.rootViewController = host
        window.frame = CGRect(origin: .zero, size: size)
        window.isHidden = false
        defer { window.isHidden = true }
        return try of(host.view, scale: scale)
    }

    /// A view already in a window, as it stands.
    @MainActor static func of(_ view: UIView, scale: Double = 4) throws -> Painted {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: view.bounds.size, format: format).image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }
        return try Painted(try #require(image.cgImage), scale: scale)
    }

    private init(_ image: CGImage, scale: Double) throws {
        self.scale = scale
        (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try #require(CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        self.pixels = pixels
    }

    private var isEmpty: Bool { !stride(from: 3, to: pixels.count, by: 4).contains { pixels[$0] > 0 } }

    /// The colour at a point, its channels premultiplied.
    func colour(_ x: Double, _ y: Double) -> RGBA {
        let i = (min(height - 1, Int(y * scale)) * width + min(width - 1, Int(x * scale))) * 4
        return RGBA(
            r: Double(pixels[i]), g: Double(pixels[i + 1]), b: Double(pixels[i + 2]), a: Double(pixels[i + 3]) / 255)
    }

    /// The box round everything at least half opaque, in points; `nil` when
    /// nothing is.
    var ink: CGRect? {
        var (left, top, right, bottom) = (width, height, 0, 0)
        for y in 0..<height {
            for x in 0..<width where pixels[(y * width + x) * 4 + 3] > 127 {
                left = min(left, x)
                right = max(right, x + 1)
                top = min(top, y)
                bottom = max(bottom, y + 1)
            }
        }
        guard right > left else { return nil }
        return CGRect(
            x: Double(left) / scale, y: Double(top) / scale,
            width: Double(right - left) / scale, height: Double(bottom - top) / scale)
    }
}

/// A view's size and text baselines, as the layout round it reads them.
nonisolated struct Measured {
    var size: CGSize
    var firstBaseline: Double
    var lastBaseline: Double

    @MainActor init(_ view: some View, in proposal: CGSize = CGSize(width: 2000, height: 2000)) throws {
        let box = Box()
        let host = UIHostingController(rootView: Probe(box: box).callAsFunction { view }.dynamicTypeSize(.large))
        _ = host.sizeThatFits(in: proposal)
        self = try #require(box.measured)
    }

    private init(_ dimensions: ViewDimensions) {
        size = CGSize(width: dimensions.width, height: dimensions.height)
        firstBaseline = Double(dimensions[VerticalAlignment.firstTextBaseline])
        lastBaseline = Double(dimensions[VerticalAlignment.lastTextBaseline])
    }

    /// Written and read inside one layout pass, on the thread that asks for it.
    private final class Box: @unchecked Sendable { var measured: Measured? }

    private struct Probe: Layout {
        let box: Box

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let dimensions = subviews[0].dimensions(in: proposal)
            box.measured = Measured(dimensions)
            return CGSize(width: dimensions.width, height: dimensions.height)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews[0].place(at: bounds.origin, proposal: proposal)
        }
    }
}
