// Someone else's picture (docs/ios/port/23-swiftui-xcode27.md §6.14): never
// decoded larger than it is drawn, whatever its file says of itself.

import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import Tracker
import UniformTypeIdentifiers

struct RemoteImageTests {
    private func file(_ width: Int, _ height: Int, turned: Int = 1) throws -> Data {
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let data = NSMutableData()
        let file = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        try CGImageDestinationAddImage(file, #require(context.makeImage()), [kCGImagePropertyOrientation: turned] as CFDictionary)
        #expect(CGImageDestinationFinalize(file))
        return data as Data
    }

    /// A PNG's header alone, which says its size before a pixel of it is read.
    private func header(_ width: UInt32, _ height: UInt32) -> Data {
        func bytes(_ n: UInt32) -> Data { withUnsafeBytes(of: n.bigEndian) { Data($0) } }
        func chunk(_ name: String, _ body: Data) -> Data {
            let named = Data(name.utf8) + body
            let crc = ~named.reduce(~UInt32(0)) { crc, byte in
                (0 ..< 8).reduce(crc ^ UInt32(byte)) { c, _ in c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
            }
            return bytes(UInt32(body.count)) + named + bytes(crc)
        }
        return Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
            + chunk("IHDR", bytes(width) + bytes(height) + Data([8, 2, 0, 0, 0])) + chunk("IDAT", Data()) + chunk("IEND", Data())
    }

    private func size(_ data: Data, filling side: CGFloat?) -> CGSize? {
        RemotePicture.picture(data, filling: side).map { CGSize(width: $0.width, height: $0.height) }
    }

    @Test func asLargeAsItIsDrawn() throws {
        let wide = try file(1200, 800)
        #expect(size(wide, filling: 100) == CGSize(width: 150, height: 100), "its shorter side fills the frame")
        #expect(size(wide, filling: nil) == CGSize(width: 1200, height: 800))
        #expect(size(wide, filling: 4000) == CGSize(width: 1200, height: 800), "never larger than it is")
        #expect(try size(file(1200, 800, turned: 6), filling: 100) == CGSize(width: 100, height: 150), "the right way up")
        #expect(try size(file(4096, 1024), filling: nil) == CGSize(width: 2048, height: 512))
    }

    /// 1.2 MB of PNG can say 20,000 pixels a side, 1.6 GB once decoded.
    @Test func oneThatSaysItIsVast() {
        #expect(size(header(20_000, 20_000), filling: 100) == nil)
        #expect(size(header(.max >> 1, .max >> 1), filling: nil) == nil)
        #expect(size(Data("<svg/>".utf8), filling: 100) == nil && size(Data(), filling: 100) == nil)
    }
}
