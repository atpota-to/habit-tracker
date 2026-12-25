// SCRATCH of f75-sizes, never committed: plays the scenes of a file.
//   name | launch args | step; step; …
import XCTest

nonisolated final class F75Scenes: XCTestCase {
    @MainActor private var out: String { ProcessInfo.processInfo.environment["F75_OUT"] ?? "/tmp/f75" }

    /// Where a resized window starts on the screen; `nil` for one that fills it.
    @MainActor private var origin: CGPoint?

    @MainActor private func fill(_ app: XCUIApplication) {
        guard let at = origin else { return }
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard").coordinate(withNormalizedOffset: .zero)
        board.withOffset(CGVector(dx: at.x + 42, dy: at.y + 32)).press(forDuration: 1)
        Thread.sleep(forTimeInterval: 1)
        board.withOffset(CGVector(dx: at.x + 41, dy: at.y + 192)).tap()
        Thread.sleep(forTimeInterval: 1.5)
        if app.frame.width >= 820 { (origin, corner) = (nil, nil) }
    }

    /// Where a resized window's corner is on the screen.
    @MainActor private var corner: CGPoint?

    @MainActor func testScenes() throws {
        continueAfterFailure = true
        let env = ProcessInfo.processInfo.environment
        let text = try String(contentsOfFile: env["F75_FILE"] ?? "", encoding: .utf8)
        let only = env["F75_ONLY"].map { $0.split(separator: ",").map(String.init) }
        let device = XCUIDevice.shared
        defer { device.orientation = .portrait; device.appearance = .light }
        device.appearance = env["F75_THEME"] == "dark" ? .dark : .light
        let began = Date(), most = Double(env["F75_MAX"] ?? "420") ?? 420
        for line in text.split(separator: "\n") where !line.hasPrefix("#") {
            let parts = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count >= 3 else { continue }
            if let only, !only.contains(parts[0]) { continue }
            if Date().timeIntervalSince(began) > most { say("OUT OF TIME before \(parts[0])"); break }
            play(parts[0], parts[1], parts[2...].joined(separator: "|"))
        }
        if origin != nil {
            let app = XCUIApplication()
            fill(app)
            say("at the end the window is \(app.frame)")
        }
    }

    @MainActor private func say(_ words: String) {
        let line = words + "\n", file = out + "/log.txt"
        if let h = FileHandle(forWritingAtPath: file) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() } else { try? line.write(toFile: file, atomically: true, encoding: .utf8) }
    }

    @MainActor private func play(_ name: String, _ arguments: String, _ steps: String) {
        let app = XCUIApplication(), device = XCUIDevice.shared, env = ProcessInfo.processInfo.environment
        app.launchArguments = arguments.split(separator: " ").map { $0.replacingOccurrences(of: "%20", with: " ") } + (env["F75_ARGS"] ?? "").split(separator: " ").map(String.init)
        if let size = env["F75_TYPE"], !size.isEmpty { app.launchArguments += ["-UIPreferredContentSizeCategoryName", size] }
        app.launchEnvironment["TZ"] = "Europe/London"
        let list = steps.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let start = Date()
        if !list.contains(where: { $0.hasPrefix("turn") }) || env["F75_KEEP"] == nil { turn(env["F75_SIDE"] ?? "left", device) }
        app.launch()
        for step in list {
            let bits = step.split(separator: ":", maxSplits: 1).map(String.init), verb = bits[0], what = bits.count > 1 ? bits[1] : ""
            switch verb {
            case "wait":
                if !find(what, app).waitForExistence(timeout: 40) { say("\(name): NEVER SAW \(what)"); shot(name + "-failed", app); return }
            case "gone": if !find(what, app).waitForNonExistence(timeout: 15) { say("\(name): STILL THERE \(what)") }
            case "tap", "tapif":
                let e = find(what, app)
                guard e.waitForExistence(timeout: verb == "tap" ? 12 : 2) else { if verb == "tap" { say("\(name): NO \(what)"); shot(name + "-failed", app); return }; continue }
                if !e.isHittable { say("\(name): \(what) NOT HITTABLE at \(e.frame)") }
                e.tap()
            case "reach":
                let e = find(what, app); var n = 0
                while n < 14, !(e.exists && e.isHittable) { swipe(app, 0.62, 0.3); n += 1 }
                say("\(name): \(what) reached after \(n) swipes, hittable \(e.exists && e.isHittable), \(e.exists ? e.frame : .zero)")
            case "has": say("\(name): \(what) exists \(find(what, app).exists) hittable \(find(what, app).exists && find(what, app).isHittable) \(find(what, app).exists ? "\(find(what, app).frame)" : "")")
            case "value": let e = find(what, app); say("\(name): \(what) value = \(e.exists ? "\(e.value ?? "nil")" : "absent")")
            case "field":
                let e = app.descendants(matching: .any).matching(NSPredicate(format: "elementType IN %@", [XCUIElement.ElementType.textView, .textField, .searchField, .secureTextField].map(\.rawValue)))
                let n = Int(what) ?? 0; let f = e.element(boundBy: n); if f.waitForExistence(timeout: 8), f.isHittable { f.tap() } else { say("\(name): no field \(n) to tap \(f.exists ? "\(f.label) \(f.frame)" : "")") }
            case "into":
                let f = app.descendants(matching: .any).matching(NSPredicate(format: "elementType IN %@ AND (label CONTAINS %@ OR placeholderValue CONTAINS %@)", [XCUIElement.ElementType.textView, .textField, .searchField, .secureTextField].map(\.rawValue), what, what)).firstMatch
                if f.waitForExistence(timeout: 8), f.isHittable { f.tap() } else { say("\(name): no field \(what) to tap \(f.exists ? "\(f.frame)" : "")") }
            case "type":
                if app.descendants(matching: .any).matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch.waitForExistence(timeout: 2) { app.typeText(what.replacingOccurrences(of: "\\n", with: "\n")) } else { say("\(name): nothing to type in") }
            case "up": for _ in 0..<(Int(what) ?? 1) { swipe(app, 0.7, 0.3) }
            case "down": for _ in 0..<(Int(what) ?? 1) { swipe(app, 0.35, 0.8) }
            case "end": for _ in 0..<6 { app.swipeUp(velocity: .fast) }
            case "turn": turn(what, device); settle(app, wide: what != "portrait")
            case "sleep": Thread.sleep(forTimeInterval: Double(what) ?? 1)
            case "focus":
                // The field with the keyboard, and what is over it.
                let keys = app.keyboards.firstMatch
                let f = app.descendants(matching: .any).matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch
                say("\(name): keyboard \(keys.exists ? "\(keys.frame)" : "none") field \(f.exists ? "\(f.frame) \(f.label) hittable \(f.isHittable)" : "none")")
            case "shot": shot(name + (what.isEmpty ? "" : "-" + what), app)
            case "tree": try? app.debugDescription.write(toFile: out + "/\(name)\(what).tree.txt", atomically: true, encoding: .utf8)
            case "edges": edges(name, app)
            case "home": device.press(.home)
            case "resize", "narrow":
                // A window put back to the whole screen by the system starts over.
                if app.frame.width >= 819 { (corner, origin) = (nil, nil) } else if verb == "narrow" { break }
                // The window's corner, dragged to a point of the screen.
                let to = what.split(separator: "x").compactMap { Double($0) }, w = app.frame
                let board = XCUIApplication(bundleIdentifier: "com.apple.springboard").coordinate(withNormalizedOffset: .zero)
                let from = corner ?? CGPoint(x: w.maxX - 6, y: w.maxY - 6)
                board.withOffset(CGVector(dx: from.x, dy: from.y)).press(forDuration: 0.4, thenDragTo: board.withOffset(CGVector(dx: to[0], dy: to[1])), withVelocity: .slow, thenHoldForDuration: 0.3)
                corner = CGPoint(x: to[0], y: to[1])
                Thread.sleep(forTimeInterval: 1)
                origin = CGPoint(x: to[0] + 6 - app.frame.width, y: to[1] + 6 - app.frame.height)
                say("\(name): window \(w) then \(app.frame)")
            case "tapat", "doubleat", "pressat":
                let at = what.split(separator: "x").compactMap { Double($0) }
                let point = XCUIApplication(bundleIdentifier: "com.apple.springboard").coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: at[0], dy: at[1]))
                if verb == "tapat" { point.tap() } else if verb == "doubleat" { point.doubleTap() } else { point.press(forDuration: 1) }
                Thread.sleep(forTimeInterval: 1)
                say("\(name): \(step) window \(app.frame)")
            case "fill": fill(app); say("\(name): filled \(app.frame)")
            case "frame": say("\(name): window \(app.frame)")
            default: say("\(name): what is \(verb)?")
            }
        }
        say("\(name) done \(Int(Date().timeIntervalSince(start)))s")
    }

    @MainActor private func find(_ what: String, _ app: XCUIApplication) -> XCUIElement {
        let pre: NSPredicate
        if what.hasPrefix("~") { pre = NSPredicate(format: "label CONTAINS %@", String(what.dropFirst())) } else { pre = NSPredicate(format: "label == %@", what) }
        for q in [app.buttons, app.switches, app.staticTexts] { let m = q.matching(pre).firstMatch; if m.exists { return m } }
        return app.descendants(matching: .any).matching(pre).firstMatch
    }

    @MainActor private func swipe(_ app: XCUIApplication, _ a: CGFloat, _ b: CGFloat) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: a)), to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: b))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .default, thenHoldForDuration: 0.1)
    }

    @MainActor private func turn(_ to: String, _ device: XCUIDevice) {
        let o: UIDeviceOrientation = to == "left" ? .landscapeLeft : to == "right" ? .landscapeRight : .portrait
        if device.orientation != o { device.orientation = o; Thread.sleep(forTimeInterval: 0.6) }
    }

    @MainActor private func settle(_ app: XCUIApplication, wide: Bool) {
        for _ in 0..<40 where (app.frame.width > app.frame.height) != wide { Thread.sleep(forTimeInterval: 0.25) }
        Thread.sleep(forTimeInterval: 0.8)
    }

    @MainActor private func shot(_ name: String, _ app: XCUIApplication) {
        // Still for two looks in a row, 8 s at most.
        var last = Data(), image = app.screenshot().image
        for _ in 0..<12 {
            let now = image.jpegData(compressionQuality: 0.2) ?? Data()
            if now == last { break }
            last = now
            Thread.sleep(forTimeInterval: 0.35)
            image = XCUIScreen.main.screenshot().image
        }
        let size = CGSize(width: image.size.width * image.scale / 2, height: image.size.height * image.scale / 2)
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: f).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        try? small.pngData()?.write(to: URL(filePath: out + "/\(name).png"))
    }

    /// Every control, and whether it stands under a side's cut-out, off the window or under the home indicator.
    @MainActor private func edges(_ name: String, _ app: XCUIApplication) {
        guard let snap = try? app.snapshot() else { return }
        let window = app.frame, side: CGFloat = window.width > window.height && window.width < 1000 ? 59 : 0
        func walk(_ e: any XCUIElementSnapshot) {
            let f = e.frame
            if [.button, .textField, .textView, .switch, .staticText, .searchField, .link, .slider].contains(e.elementType), !f.isEmpty, f.maxY > 0, f.minY < window.maxY {
                if f.minX < side - 0.5 || f.maxX > window.width - side + 0.5 { say("\(name): EDGE \(e.elementType.rawValue) “\(e.label)” \(f)") }
                if e.elementType == .button, f.width < 43.5 || f.height < 43.5 { say("\(name): SMALL “\(e.label)” \(f)") }
            }
            e.children.forEach(walk)
        }
        walk(snap)
    }
}
