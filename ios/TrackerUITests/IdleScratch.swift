// SCRATCH, never landed: type, touch, and see whether the app is ever idle again.
import XCTest

nonisolated final class IdleScratch: XCTestCase {
    nonisolated(unsafe) static var shm: UnsafeMutablePointer<Int32>?
    nonisolated(unsafe) static var cap = 5.0
    nonisolated(unsafe) static var waits: [Double] = []

    private var env: [String: String] { ProcessInfo.processInfo.environment }

    /// XCTest's wait, ended after `cap` seconds instead of 60.
    private static func shorten() {
        guard let c = NSClassFromString("XCUIApplicationProcess") else { print("no class"); return }
        let sel = NSSelectorFromString("waitForQuiescenceIncludingAnimationsIdle:usingActivity:isPreEvent:")
        guard let m = class_getInstanceMethod(c, sel) else { print("no method"); return }
        typealias F = @convention(c) (AnyObject, Selector, Bool, Bool, Bool) -> Void
        let old = unsafeBitCast(method_getImplementation(m), to: F.self)
        let block: @convention(block) (AnyObject, Bool, Bool, Bool) -> Void = { me, animations, activity, pre in
            old(me, sel, false, activity, pre)
            guard animations, let shm else { return }
            let from = Date()
            while shm[0] > 0, Date().timeIntervalSince(from) < cap { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
            waits.append(Date().timeIntervalSince(from))
        }
        class_replaceMethod(c, sel, imp_implementationWithBlock(block), method_getTypeEncoding(m))
        print("shortened \(String(cString: method_getTypeEncoding(m)!))")
    }

    private func note(_ s: String) {
        let path = env["IDLE_OUT"]! + "/results.txt"
        if let f = fopen(path, "a") { fputs(s + "\n", f); fclose(f) }
        print("IDLE " + s)
    }

    @MainActor func testTypeAndTouch() {
        continueAfterFailure = true
        let out = env["IDLE_OUT"]!, modes = (env["IDLE_MODES"] ?? "uikit,swiftui,ours").split(separator: ",").map(String.init)
        let tries = Int(env["IDLE_TRIES"] ?? "3")!, until = Date().addingTimeInterval(Double(env["IDLE_MAX"] ?? "400")!)
        let hold = Double(env["IDLE_HOLD"] ?? "8")!, words = env["IDLE_WORDS"] ?? " Q"
        if env["IDLE_REAL"] == nil { Self.shorten() }
        for n in 1...tries {
            for spec in modes {
                guard Date() < until else { note("out of time"); return }
                // "<page>:<what follows the typing>"
                let parts = spec.split(separator: ":").map(String.init), mode = parts[0], then = parts.count > 1 ? parts[1] : "title"
                let name = "\(env["IDLE_TAG"] ?? "run")-\(mode)-\(then)-\(n)", path = out + "/" + name
                try? FileManager.default.removeItem(atPath: path + ".shm")
                let app = XCUIApplication()
                app.launchArguments = ["-fixture", "default", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
                app.launchArguments += mode == "ours" ? ["-route", "/profile/edit"] : mode == "signin" ? [] : ["-bare", mode]
                if mode == "signin" { app.launchArguments = ["-fixture", "signed-out", "-route", "/sign-in"] }
                app.launchEnvironment["IDLE_PROBE"] = path
                Self.shm = nil
                app.launch()
                let fd = open(path + ".shm", O_RDWR)
                if fd >= 0 { Self.shm = mmap(nil, 64, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0)?.bindMemory(to: Int32.self, capacity: 16); close(fd) }
                guard let shm = Self.shm else { note("\(name) no shm"); continue }
                let field = mode == "signin" ? app.textFields.firstMatch : app.textFields["Name"]
                guard field.waitForExistence(timeout: 30) else { note("\(name) no field"); continue }
                field.tap()
                if then == "settle" { Thread.sleep(forTimeInterval: 2) }
                let before = shm[1]
                Self.waits = []
                let t0 = Date()
                field.typeText(words)
                let typed = Date().timeIntervalSince(t0)
                let afterType = shm[0]
                let t1 = Date()
                let bar = app.navigationBars.firstMatch
                switch then {
                case "none", "settle": break
                case "field": field.tap()
                case "drag":
                    bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
                default:
                    (bar.exists ? bar.staticTexts.firstMatch : app.staticTexts.firstMatch).tap()
                }
                let touched = Date().timeIntervalSince(t1)
                let from = Date()
                while shm[0] > 0, Date().timeIntervalSince(from) < 4 { Thread.sleep(forTimeInterval: 0.02) }
                let stuck = shm[0]
                note("\(stuck > 0 ? "STUCK" : "fine ") \(name) count \(stuck) after typing \(afterType) typed \(String(format: "%.2f", typed)) touched \(String(format: "%.2f", touched)) animations \(shm[1] - before) strays \(shm[4]) xct \(shm[5]) pid \(shm[7]) waits \(Self.waits.map { String(format: "%.2f", $0) })")
                if stuck > 0 {
                    let shot = XCUIScreen.main.screenshot()
                    try? shot.pngRepresentation.write(to: URL(fileURLWithPath: path + ".png"))
                    Thread.sleep(forTimeInterval: hold)
                    note("      after \(hold)s count \(shm[0])")
                }
                Self.shm = nil
                app.terminate()
            }
        }
    }

    /// Many goes in one launch: "<page>:<what follows>:<wait or fast>:<ms the main thread is held at each letter>".
    @MainActor func testManyTimes() {
        continueAfterFailure = true
        let out = env["IDLE_OUT"]!, specs = env["IDLE_MODES"]!.split(separator: ",").map(String.init)
        let cycles = Int(env["IDLE_CYCLES"] ?? "8")!, until = Date().addingTimeInterval(Double(env["IDLE_MAX"] ?? "360")!)
        let hold = Double(env["IDLE_HOLD"] ?? "4")!, words = env["IDLE_WORDS"] ?? "Q"
        Self.shorten()
        var goes: [String: Int] = [:], stuck: [String: Int] = [:]
        var launch = 0, held = false
        func clock() -> String { String(format: "%.1f", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 100000)) }
        while Date() < until {
            launch += 1
            for spec in specs {
                guard Date() < until else { break }
                let parts = spec.split(separator: ":").map(String.init), mode = parts[0], then = parts[1], fast = parts[2] == "fast"
                let name = "\(env["IDLE_TAG"] ?? "run")-\(parts.joined(separator: "-"))-\(launch)", path = out + "/" + name
                try? FileManager.default.removeItem(atPath: path + ".shm")
                let app = XCUIApplication()
                app.launchArguments = ["-fixture", "default", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
                app.launchArguments += mode == "ours" ? ["-route", "/profile/edit"] : ["-bare", mode]
                if parts.count > 3 { app.launchArguments += ["-busy", parts[3]] }
                if parts.count > 4 { app.launchArguments += ["-load", parts[4]] }
                if parts.count > 5 { app.launchArguments += parts[5] == "arg" ? ["-AutomaticMinimizationEnabled", "NO"] : ["-minimize", parts[5]] }
                if mode == "over" { app.launchArguments += ["-route", "/profile"] }
                app.launchEnvironment["IDLE_PROBE"] = path
                Self.shm = nil; Self.cap = 5
                app.launch()
                let fd = open(path + ".shm", O_RDWR)
                if fd >= 0 { Self.shm = mmap(nil, 64, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0)?.bindMemory(to: Int32.self, capacity: 16); close(fd) }
                guard let shm = Self.shm else { note("\(name) no shm"); continue }
                let field = app.textFields["Name"], bar = app.navigationBars["Edit profile"].staticTexts.firstMatch
                guard field.waitForExistence(timeout: 30) else { note("\(name) no field"); continue }
                field.tap()
                if then == "cost", launch == 1 { Thread.sleep(forTimeInterval: 4); note("idle from \(clock())"); Thread.sleep(forTimeInterval: 30); note("idle to \(clock())") }
                if fast { Self.cap = 0 }
                var cyclesDone = 0
                for n in 1...cycles {
                    guard Date() < until else { break }
                    cyclesDone = n
                    goes[spec, default: 0] += 1
                    let before = shm[1]
                    if parts.count > 5, parts[5] == "tap" { app.tapKeys(words) } else { field.typeText(words) }
                    let afterType = shm[0]
                    if then == "title" || then == "cost" { bar.tap() } else if then == "field" { field.tap() }
                    let from = Date()
                    while shm[0] > 0, Date().timeIntervalSince(from) < 4 { Thread.sleep(forTimeInterval: 0.02) }
                    if shm[0] > 0 {
                        stuck[spec, default: 0] += 1
                        note("STUCK \(name) go \(n) count \(shm[0]) after typing \(afterType) animations \(shm[1] - before)")
                        if !held, mode == "ours", parts.count < 5 || parts[4] == "0" { held = true; Thread.sleep(forTimeInterval: 2); note("stuck from \(clock())"); Thread.sleep(forTimeInterval: hold); note("stuck to \(clock())") }
                        break
                    }
                    if then == "none" { bar.tap(); while shm[0] > 0, Date().timeIntervalSince(from) < 6 { Thread.sleep(forTimeInterval: 0.02) } }
                }
                note("      \(name) \(cyclesDone) goes, value \(field.value ?? "-"), \(shm[1]) starts, keyboards \(app.keyboards.count) \(app.keyboards.firstMatch.exists ? "\(app.keyboards.firstMatch.frame)" : "-")")
                Self.cap = 5
                Self.shm = nil
                app.terminate()
            }
            note("\(env["IDLE_TAG"] ?? "run") so far " + specs.map { "\($0): \(stuck[$0] ?? 0) of \(goes[$0] ?? 0)" }.joined(separator: ", "))
        }
    }
}
