import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor @Suite struct ScratchPictures {
    @Test func pictures() throws {
        for scheme in [ColorScheme.light, .dark] {
            for size in [DynamicTypeSize.large, .accessibility5] {
                let board = Board(label: "Tile actions") {
                    Tile(
                        color: .brick, title: "Run", value: "31.0", unit: "km", valueSize: .sm, note: "By @jonasberg.bsky.social",
                        action: TileAction(label: "a", icon: .plus, text: "Track this too") {}, size: .auto)
                    Tile(
                        color: .slate, title: "Water", value: "6", unit: "glasses", valueSize: .sm, note: "By @mira.bsky.social",
                        action: TileAction(label: "b", icon: .plus, text: "Track this too", held: true) {}, size: .auto)
                    Tile(
                        color: .moss, title: "Stretch", value: "5", unit: "days running", valueSize: .sm, note: "By @sam.bsky.social",
                        action: TileAction(label: "c", icon: .plus, text: "Track this too") {}, size: .auto)
                }
                .environment(\.layoutMode, .phone)
                .padding(16)
                .frame(width: 329)
                .background(Palette.page)
                .dynamicTypeSize(size)
                .environment(\.colorScheme, scheme)
                let renderer = ImageRenderer(content: board)
                renderer.scale = 2
                let image = try #require(renderer.uiImage)
                let name = "actions-\(scheme == .dark ? "dark" : "light")-\(size == .large ? "l" : "ax5")"
                try image.pngData()?.write(to: URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/shots/a42-data/\(name).png"))
            }
        }
    }
}
