// A picked photo made ready to upload (docs/ios/port/05-utils-trackers.md
// §2.25; `src/utils/images.js#prepareImage`). Every picture is drawn again, so
// nothing the camera wrote goes with it, where it was taken least of all
// (C-56), and what is left is small enough for a record.
//
// The web keeps one you can see through in a format that shows it. Here
// everything is a JPEG, on white: one way out for whatever was picked.

import CoreGraphics
import Foundation
import ImageIO
import PhotosUI
import SwiftUI
import TrackerKit
import UniformTypeIdentifiers

/// A picture ready to upload: at most 2,048 points a side and 950,000 bytes.
nonisolated struct PreparedJPEG: PreparedImage, Hashable {
    let data: Data
    var mimeType: String { "image/jpeg" }
}

nonisolated enum ImagePrep {
    /// The longest side a picture keeps.
    static let maxEdge = 2048
    /// Room under the 1 MB a record's picture may be.
    static let maxBytes = 950_000
    /// Tried in turn until one fits.
    static let qualities = [0.85, 0.7, 0.55, 0.4]

    enum Failure: LocalizedError {
        /// The library couldn't hand it over, or it isn't a picture.
        case unreadable
        case tooLarge

        var errorDescription: String? {
            switch self {
            case .unreadable: "That image couldn’t be read. Try another."
            case .tooLarge: "That image is too large even after resizing."
            }
        }
    }

    /// Reads a pick from the photo library and prepares it.
    static func prepare(_ item: PhotosPickerItem) async throws -> PreparedJPEG {
        guard let data = try await item.loadTransferable(type: Data.self) else { throw Failure.unreadable }
        return try await prepare(data)
    }

    /// Prepares a picture's file, off the main actor.
    @concurrent static func prepare(_ data: Data) async throws -> PreparedJPEG {
        guard let picture = redrawn(data) else { throw Failure.unreadable }
        for quality in qualities {
            try Task.checkCancellation()
            if let jpeg = jpeg(picture, quality: quality), jpeg.count <= maxBytes { return PreparedJPEG(data: jpeg) }
        }
        throw Failure.tooLarge
    }

    /// The picture the right way up, its long side at most `maxEdge`, in sRGB
    /// as the web's canvas draws it. What shows through it is white.
    private static func redrawn(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              // Decoded at the size it is wanted, so a 48-megapixel photo never sits whole in memory.
              let picture = CGImageSourceCreateThumbnailAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), [
                  kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxEdge, kCGImageSourceShouldCacheImmediately: true,
              ] as CFDictionary),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        let whole = CGRect(x: 0, y: 0, width: picture.width, height: picture.height)
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(whole)
        context.interpolationQuality = .high
        context.draw(picture, in: whole)
        return context.makeImage()
    }

    private static func jpeg(_ picture: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(file, picture, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(file) ? data as Data : nil
    }
}
