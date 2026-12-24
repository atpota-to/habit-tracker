// SCRATCH, never committed: pictures of the gallery at the largest text size.
import SwiftUI
import Testing
import TrackerKit
import UIKit

@testable import Tracker

@MainActor @Suite struct ZLooksShots {
    private let out = "/private/tmp/claude-501/s/285632413746/scratchpad/shots/rv-looks/after/"

    private func shoot(_ view: some View, _ name: String, height: CGFloat, dark: Bool = false, width: CGFloat = 393) async throws {
        try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = dark ? .dark : .light
        let host = UIHostingController(rootView: view.foregroundStyle(Palette.ink).tint(Palette.ink).environment(\.layoutMode, .phone))
        host.safeAreaRegions = []
        window.rootViewController = host
        window.frame = CGRect(x: 0, y: 0, width: width, height: height)
        window.isHidden = false
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(1.2))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.5; format.opaque = true; format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try image.pngData()?.write(to: URL(filePath: out + name + ".png"))
    }

    private func page(_ section: GallerySection) -> some View {
        VStack(alignment: .leading, spacing: Space.s10) { section.page }
            .padding(.horizontal, Space.gutter).padding(.vertical, Space.s6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Palette.page)
    }

    @Test(arguments: [GallerySection.lists, .fields, .checkin, .shell]) func largest(_ section: GallerySection) async throws {
        let heights: [GallerySection: CGFloat] = [.lists: 10500, .fields: 6500, .checkin: 10500, .shell: 8000]
        try await shoot(page(section).dynamicTypeSize(.accessibility5), "\(section.rawValue)-AX5", height: heights[section]!)
    }

    @Test func fieldsDark() async throws {
        try await shoot(page(.fields).dynamicTypeSize(.accessibility5), "fields-AX5-dark", height: 6500, dark: true)
        try await shoot(page(.fields).dynamicTypeSize(.large), "fields-L-dark", height: 2600, dark: true)
        try await shoot(page(.lists).dynamicTypeSize(.large), "lists-L", height: 5200)
    }

    /// The section's action as it was, at widths a hair apart.
    @Test func before() async throws {
        let old = VStack(alignment: .leading, spacing: 30) {
            ForEach([320.0, 343, 349, 353, 361, 361.33, 363.67, 377], id: \.self) { w in
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: "Groups").type(.section).frame(maxWidth: .infinity, alignment: .leading)
                    Button {} label: { Text(verbatim: "See all") }.buttonStyle(.concept(.text, size: .sm))
                        .padding(.trailing, -Space.s1).padding(.leading, -Space.s2)
                }
                .frame(minHeight: Size.target)
                .padding(.leading, 6).frame(width: w)
            }
        }
        try await shoot(old.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(Palette.page).dynamicTypeSize(.accessibility5), "before", height: 1500)
    }
}
