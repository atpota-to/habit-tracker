import ObjectiveC
import XCTest

nonisolated final class ZZProbeTests: XCTestCase {
    @MainActor private func dump(_ object: NSObject, _ depth: Int = 0) -> String {
        var out = "", type: AnyClass? = object.classForCoder
        while let at = type, at != NSObject.self {
            var n: UInt32 = 0
            if let list = class_copyIvarList(at, &n) {
                for i in 0..<Int(n) {
                    guard let raw = ivar_getName(list[i]), let kind = ivar_getTypeEncoding(list[i]) else { continue }
                    let name = String(cString: raw), k = String(cString: kind)
                    if k.hasPrefix("@"), let value = object_getIvar(object, list[i]) as? NSObject {
                        out += " \(name)=\(String(describing: value).prefix(500));"
                        if depth < 2, String(cString: class_getName(value.classForCoder)).contains("Audit") { out += "{\(dump(value, depth + 1))}" }
                    } else { out += " \(name):\(k);" }
                }
                free(list)
            }
            type = class_getSuperclass(at)
        }
        return out
    }

    @MainActor func testWhatTheAuditMeans() throws {
        continueAfterFailure = true
        for (route, extra) in [("/notifications", ["-social", "-unread"]), ("/friends", []), ("/trackers", [])] {
            let app = XCUIApplication()
            app.launchArguments = ["-fixture", "default", "-route", route] + extra
            app.launch()
            _ = app.staticTexts.firstMatch.waitForExistence(timeout: 90)
            sleep(3)
            var found: [String] = []
            try app.performAccessibilityAudit(for: .elementDetection) { issue in
                found.append(issue.compactDescription + " " + self.dump(issue))
                return true
            }
            print("PROBE \(route): \(found.count) \(found)")
            XCTContext.runActivity(named: "PROBE \(route): \(found.count) \(found)") { $0.add(XCTAttachment(screenshot: app.screenshot())) }
        }
    }
}
