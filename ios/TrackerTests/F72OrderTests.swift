import SwiftUI
import Testing
import UIKit

@testable import Tracker

/// Scratch, never committed.
@MainActor struct F72OrderTests {
    private func order(_ view: some View) async throws -> [String] {
        typealias Set = @convention(c) (Bool) -> Void
        if let lib = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW) {
            for name in ["_AXSSetAutomationEnabled", "_AXSApplicationAccessibilitySetEnabled"] {
                if let f = dlsym(lib, name) { unsafeBitCast(f, to: Set.self)(true) }
            }
        }
        let host = UIHostingController(rootView: view)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(1))
        var out: [String] = []
        func walk(_ e: NSObject, _ depth: Int) {
            if e.isAccessibilityElement { out.append("\(e.accessibilityLabel ?? "-") \(Int(e.accessibilityFrame.minX)),\(Int(e.accessibilityFrame.minY))"); return }
            if let list = e.accessibilityElements as? [NSObject], !list.isEmpty { for c in list { walk(c, depth + 1) }; return }
            let n = e.accessibilityElementCount()
            if n != NSNotFound, n > 0 { for i in 0 ..< n { if let c = e.accessibilityElement(at: i) as? NSObject { walk(c, depth + 1) } }; return }
            if let v = e as? UIView { for s in v.subviews { walk(s, depth + 1) } }
        }
        walk(host.view, 0)
        return out
    }

    @Test func theOrder() async throws {
        let plain = try await order(HStack { Text("one"); Button("two") {}.frame(height: 44).background(.red).contentShape(.rect); Text("three").font(.caption) })
        let row = try await order(HStack { Text("Water"); MoveButtons(name: "Water", isFirst: false, isLast: false) { _ in } })
        let bar = try await order(HStack { Text("1 of 3").font(.caption); Button("Skip") {}.buttonStyle(.concept(.text, size: .sm)) })
        let contained = try await order(HStack { Text("1 of 3").font(.caption); Button("Skip") {}.buttonStyle(.concept(.text, size: .sm)) }.accessibilityElement(children: .contain))
        try "\(plain)\n\(row)\n\(bar)\n\(contained)".write(toFile: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/f72-a/order.txt", atomically: true, encoding: .utf8)
    }
}
