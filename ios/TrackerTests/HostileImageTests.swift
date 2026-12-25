// SCRATCH (fin-hostile): what a stranger's picture costs.
import Foundation
import SwiftUI
import Testing
@testable import TrackerKit
import UIKit
@testable import Tracker

@MainActor @Suite(.serialized) struct HostileImageTests {
    nonisolated struct Serves: HTTPTransport {
        let data: Data
        func send(_ request: HTTPRequest) async throws -> HTTPResponse { HTTPResponse(status: 200, headers: ["content-type": "image/png"], body: data) }
    }
    nonisolated static func footprint() -> Int {
        var info = task_vm_info_data_t(); var n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4)
        _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
        return Int(info.phys_footprint) >> 20
    }
    @Test(arguments: ["bomb10", "bomb12", "bomb20"]) func avatar(_ file: String) async throws {
        let data = try Data(contentsOf: URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/fin-hostile/\(file).png"))
        let session = PreviewImages.session(Serves(data: data))
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene), before = Self.footprint()
        window.rootViewController = UIHostingController(rootView: Avatar(name: "Mira", size: .s76, imageURL: URL(string: "https://pds.example/\(file)")).environment(\.imageSession, session))
        window.isHidden = false
        var most = 0
        for _ in 0..<400 { try await Task.sleep(for: .milliseconds(10)); most = max(most, Self.footprint()) }
        let line = "\(file): \(data.count) bytes, footprint \(before) MB before, \(most) MB at most, \(Self.footprint()) MB after\n"
        let log = URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/fin-hostile/image.log")
        try ((try? String(contentsOf: log, encoding: .utf8)) ?? "" + "").appending(line).write(to: log, atomically: true, encoding: .utf8)
        window.isHidden = true
    }
}
