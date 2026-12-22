// Photos made ready to upload (docs/ios/port/05-utils-trackers.md §2.25,
// C-56): small enough, the right way up, and with nothing the camera wrote.

import CoreGraphics
import Foundation
import ImageIO
import Testing
import TrackerKit
import UniformTypeIdentifiers

@testable import Tracker

struct ImagePrepTests {
    /// What a camera writes, where it was included.
    private static let cameraNotes: [CFString: Any] = [
        kCGImagePropertyGPSDictionary: [
            kCGImagePropertyGPSLatitude: 51.5, kCGImagePropertyGPSLatitudeRef: "N", kCGImagePropertyGPSLongitude: 0.12, kCGImagePropertyGPSLongitudeRef: "W",
        ],
        kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFMake: "Acme", kCGImagePropertyTIFFModel: "One", kCGImagePropertyTIFFDateTime: "2026:10:18 20:20:00"],
        kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2026:10:18 20:20:00", kCGImagePropertyExifUserComment: "at home"],
        kCGImagePropertyIPTCDictionary: [kCGImagePropertyIPTCCity: "London", kCGImagePropertyIPTCCaptionAbstract: "the front door"],
    ]

    private static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

    /// A picture `width` by `height`: red over its left half, blue over its right.
    private static func halves(_ width: Int, _ height: Int, clear: Bool = false) throws -> CGImage {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        if !clear {
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
            context.fill(CGRect(x: width / 2, y: 0, width: width - width / 2, height: height))
        }
        return try #require(context.makeImage())
    }

    /// Every pixel its own: what a JPEG shrinks least.
    private static func noise(_ side: Int) throws -> CGImage {
        var seed: UInt32 = 7
        var bytes = [UInt8](repeating: 255, count: side * side * 4)
        for i in bytes.indices where i % 4 != 3 {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            bytes[i] = UInt8(seed >> 24)
        }
        let data = try #require(CGDataProvider(data: Data(bytes) as CFData))
        return try #require(CGImage(
            width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4, space: srgb,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    }

    private static func file(_ picture: CGImage, _ type: UTType, _ notes: [CFString: Any] = [:]) throws -> Data {
        let data = NSMutableData()
        let file = try #require(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(file, picture, notes as CFDictionary)
        try #require(CGImageDestinationFinalize(file))
        return data as Data
    }

    private struct Read {
        var type: String?
        var width: Int
        var height: Int
        var notes: [CFString: Any]
        var picture: CGImage

        init(_ data: Data) throws {
            let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            type = CGImageSourceGetType(source) as String?
            notes = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
            picture = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            width = picture.width
            height = picture.height
        }

        /// The colour at a point, as "red", "blue" or "white".
        func colour(_ x: Int, _ y: Int) throws -> String {
            var pixel = [UInt8](repeating: 0, count: 4)
            let context = try #require(CGContext(
                data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: ImagePrepTests.srgb,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            context.draw(picture, in: CGRect(x: -x, y: y - height + 1, width: width, height: height))
            return switch (pixel[0] > 200, pixel[1] > 200, pixel[2] > 200) {
            case (true, false, false): "red"
            case (false, false, true): "blue"
            case (true, true, true): "white"
            default: "\(pixel)"
            }
        }
    }

    // MARK: Its size

    @Test func aLargePhotoIsMadeSmaller() async throws {
        let made = try await ImagePrep.prepare(Self.file(Self.halves(4032, 3024), .jpeg))
        let read = try Read(made.data)
        #expect(read.type == UTType.jpeg.identifier && made.mimeType == "image/jpeg")
        #expect(read.width == 2048 && read.height == 1536)
        #expect(made.data.count <= ImagePrep.maxBytes)
        #expect(try read.colour(10, 10) == "red" && read.colour(2000, 1500) == "blue")
    }

    @Test(arguments: [(640, 480), (1, 1), (2048, 2048)])
    func aSmallOneKeepsItsSize(_ width: Int, _ height: Int) async throws {
        let read = try await Read(ImagePrep.prepare(Self.file(Self.halves(width, height), .png)).data)
        #expect(read.width == width && read.height == height)
    }

    @Test func aVeryNarrowOneKeepsAPixel() async throws {
        let read = try await Read(ImagePrep.prepare(Self.file(Self.halves(6000, 2), .png)).data)
        #expect(read.width == 2048 && read.height == 1)
    }

    /// The quality comes down until it fits.
    @Test func aBusyPhotoFits() async throws {
        let picture = try Self.noise(1100)
        try #require(Self.file(picture, .jpeg, [kCGImageDestinationLossyCompressionQuality: 0.85]).count > ImagePrep.maxBytes)
        let made = try await ImagePrep.prepare(Self.file(picture, .png))
        #expect(made.data.count <= ImagePrep.maxBytes)
        #expect(try Read(made.data).width == 1100)
    }

    @Test func oneThatNeverFitsSaysSo() async throws {
        let picture = try Self.file(Self.noise(2048), .png)
        await #expect(throws: ImagePrep.Failure.tooLarge) { try await ImagePrep.prepare(picture) }
        #expect(ImagePrep.Failure.tooLarge.localizedDescription == "That image is too large even after resizing.")
    }

    @Test func whatIsntAPictureSaysSo() async throws {
        let cut = try Self.file(Self.halves(64, 64), .png).prefix(20)
        for data in [Data(), Data("GIF".utf8), Data("not a picture".utf8), Data(cut)] {
            await #expect(throws: ImagePrep.Failure.unreadable) { try await ImagePrep.prepare(data) }
        }
    }

    // MARK: What goes with it (C-56)

    @Test(arguments: [UTType.jpeg, .heic, .png, .tiff])
    func nothingTheCameraWroteGoesWithIt(_ type: UTType) async throws {
        let taken = try Self.file(Self.halves(320, 240), type, Self.cameraNotes)
        try #require(Read(taken).notes[kCGImagePropertyGPSDictionary] != nil)
        let made = try await ImagePrep.prepare(taken).data
        let notes = try Read(made).notes
        #expect(notes[kCGImagePropertyGPSDictionary] == nil && notes[kCGImagePropertyIPTCDictionary] == nil)
        let tiff = notes[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        #expect(tiff[kCGImagePropertyTIFFMake] == nil && tiff[kCGImagePropertyTIFFModel] == nil && tiff[kCGImagePropertyTIFFDateTime] == nil)
        // Only the picture's own size and colours.
        let exif = notes[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        #expect(Set(exif.keys).isSubset(of: [kCGImagePropertyExifPixelXDimension, kCGImagePropertyExifPixelYDimension, kCGImagePropertyExifColorSpace]))
        for word in ["Acme", "London", "front door", "at home", "2026:10:18", "http://ns.adobe.com"] {
            #expect(made.range(of: Data(word.utf8)) == nil, "\(word)")
        }
    }

    /// The camera's "turn it" becomes the picture itself.
    @Test func itIsTheRightWayUp() async throws {
        let turned = try Self.file(Self.halves(400, 200), .jpeg, [kCGImagePropertyOrientation: 6])
        let read = try await Read(ImagePrep.prepare(turned).data)
        #expect(read.width == 200 && read.height == 400)
        // A quarter turn clockwise: the left is at the top.
        #expect(try read.colour(100, 20) == "red" && read.colour(100, 380) == "blue")
        #expect((read.notes[kCGImagePropertyOrientation] as? Int ?? 1) == 1)
    }

    @Test func whatShowsThroughIsWhite() async throws {
        let read = try await Read(ImagePrep.prepare(Self.file(Self.halves(40, 40, clear: true), .png)).data)
        #expect(try read.colour(20, 20) == "white")
    }
}
