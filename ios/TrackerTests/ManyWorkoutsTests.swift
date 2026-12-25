// A file somebody else made may hold thousands of workouts, or be as large as
// they like (docs/ios/port/23-swiftui-xcode27.md §6.18).

import Foundation
import SwiftUI
import Testing
@testable import Tracker
import TrackerKit
import UIKit

@MainActor struct ManyWorkoutsTests {
    private final class Drawn { var rows: Set<Int> = [] }

    private struct Row: View {
        let id: Int, drawn: Drawn

        var body: some View {
            let _ = drawn.rows.insert(id)
            CheckboxRow("Sunday \(id)", isOn: .constant(true)) {}
        }
    }

    private func drawn(_ count: Int) throws -> Int {
        let drawn = Drawn()
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: ScrollView {
            CheckboxList(legend: "Workouts") { ForEach(0 ..< count, id: \.self) { Row(id: $0, drawn: drawn) } }
        })
        window.isHidden = false
        window.layoutIfNeeded()
        window.isHidden = true
        window.rootViewController = nil
        return drawn.rows.count
    }

    /// Six thousand rows drawn at once hold the app still for eleven seconds.
    @Test func onlyTheRowsInSightAreDrawn() throws {
        #expect(try drawn(40) == 40)
        #expect(try (1 ..< 200).contains(drawn(6000)))
    }

    @Test func aFileLargerThanAnyTrackIsNotRead() async throws {
        let folder = URL.temporaryDirectory.appending(path: "many-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        // A file of nothing: its size is all it has.
        let vast = folder.appending(path: "vast.gpx"), small = folder.appending(path: "run.gpx")
        try Data().write(to: vast)
        let handle = try FileHandle(forWritingTo: vast)
        try handle.truncate(atOffset: UInt64(PickedFiles.maxBytes) + 1)
        try handle.close()
        try Data("<gpx></gpx>".utf8).write(to: small)
        let read = await PickedFiles.read([vast, small])
        #expect(read.map(\.name) == ["vast.gpx", "run.gpx"])
        #expect(read.map { $0.bytes?.count } == [nil, 11])
    }
}
