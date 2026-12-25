// Someone's picture, off whichever host their account names (docs/ios/port/
// 23-swiftui-xcode27.md §6.14). `AsyncImage` decodes one whole, as large as it
// says it is, and a file of one megabyte can say 20,000 pixels a side: 1.6 GB
// drawn as an avatar. This reads the same address through the same session and
// cache, decoded no larger than it is drawn.

import ImageIO
import SwiftUI
import TrackerKit

struct RemoteImage<Content: View>: View {
    private let request: URLRequest?
    private let side: CGFloat?
    private let content: (AsyncImagePhase) -> Content

    @Environment(\.imageSession) private var session
    @Environment(\.displayScale) private var scale
    @State private var phase = AsyncImagePhase.empty
    /// What `phase` is of.
    @State private var read: URLRequest?

    /// `side` is the longer side of the frame it fills, in points; without one
    /// it is read as large as the app keeps a photo.
    init(_ request: URLRequest?, side: CGFloat? = nil, @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        self.request = request
        self.side = side
        self.content = content
    }

    var body: some View {
        ZStack { content(read == request ? phase : .empty) }
            .task(id: request) {
                // Scrolled back to: what it had is still here.
                guard let request, read != request || phase.image == nil else { return }
                do {
                    let picture = try await RemotePicture.read(request, session: session, filling: side.map { $0 * scale })
                    phase = .success(Image(uiImage: UIImage(cgImage: picture)))
                } catch {
                    guard !Task.isCancelled else { return }
                    phase = .failure(error)
                }
                read = request
            }
    }
}

nonisolated enum RemotePicture {
    /// The longest a file may be. The app's own are under one megabyte.
    static let maxBytes = 20 << 20
    /// The most pixels one may say it has: twice a phone's largest photo. Each
    /// has to be gone over, however small the picture is drawn.
    static let maxPixels = 100_000_000
    /// The longest side anything is decoded to, as the app keeps a photo.
    static let maxEdge = ImagePrep.maxEdge

    @concurrent static func read(_ request: URLRequest, session: URLSession, filling side: CGFloat?) async throws -> CGImage {
        let (data, response) = try await session.answer(to: request, atMost: maxBytes)
        guard (response as? HTTPURLResponse).map({ 200 ..< 300 ~= $0.statusCode }) ?? true,
              let picture = picture(data, filling: side) else { throw URLError(.cannotDecodeContentData) }
        return picture
    }

    /// The picture the right way up, large enough to fill a square of `side`
    /// pixels; nil for one that is none, or that says it is larger than may be.
    static func picture(_ data: Data, filling side: CGFloat?) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              case let first = CGImageSourceGetPrimaryImageIndex(source),
              let says = CGImageSourceCopyPropertiesAtIndex(source, first, nil) as? [CFString: Any],
              let width = says[kCGImagePropertyPixelWidth] as? Int, let height = says[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= maxPixels / height else { return nil }
        // Its shorter side fills the frame, so its longer one runs past it.
        let ratio = Double(max(width, height)) / Double(min(width, height))
        let edge = side.map { min(Double(maxEdge), (Double($0) * ratio).rounded(.up)) } ?? Double(maxEdge)
        return CGImageSourceCreateThumbnailAtIndex(source, first, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, edge), kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary)
    }
}

extension EnvironmentValues {
    /// The session every `RemoteImage` reads through.
    @Entry var imageSession = ImageSession.shared
}
