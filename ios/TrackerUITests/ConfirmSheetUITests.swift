// PROBE: how long after the first tap the second one of a double tap reaches
// the answer.

import XCTest

nonisolated final class ConfirmSheetUITests: XCTestCase {
    @MainActor func testProbe() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL", "-route", "/check-ins/evening"]
        var said: [String] = []
        for gap in [0.55, 0.65, 0.75, 0.9, 1.2, 2.0] {
            app.launch()
            let ask = app.buttons["Delete this check-in"].firstMatch, go = app.buttons["Delete"].firstMatch
            XCTAssertTrue(ask.waitForExistence(timeout: 60))
            scroll(app, to: ask)
            let bar = app.tabBars.firstMatch, answer = CGRect(x: 128, y: 768, width: 251, height: 54)
            let aim = bar.frame.minY - ask.frame.height / 2 - 4
            for _ in 0..<4 where abs(ask.frame.midY - aim) > 4 {
                let from = app.coordinate(withNormalizedOffset: .init(dx: 0.98, dy: 0.5))
                from.press(forDuration: 0.05, thenDragTo: from.withOffset(.init(dx: 0, dy: aim - ask.frame.midY)), withVelocity: .slow, thenHoldForDuration: 0.3)
            }
            let both = ask.frame.intersection(answer)
            guard !both.isNull else { said.append("\(gap): \(ask.frame) misses"); continue }
            let went = Self.tapTwice(CGPoint(x: both.midX, y: both.midY), gap: gap)
            Thread.sleep(forTimeInterval: 2)
            said.append("\(gap): went \(went), ask \(ask.exists), question \(go.exists) at \(both)")
        }
        XCTFail("PROBE " + said.joined(separator: " | "))
    }

    @MainActor static func tapTwice(_ point: CGPoint, gap: Double) -> Bool {
        typealias MakePath = @convention(c) (AnyObject, Selector, CGPoint, Double) -> Unmanaged<AnyObject>
        typealias Lift = @convention(c) (AnyObject, Selector, Double) -> Void
        typealias MakeRecord = @convention(c) (AnyObject, Selector, NSString, Int) -> Unmanaged<AnyObject>
        typealias Send = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer?) -> Bool
        guard let pathType = NSClassFromString("XCPointerEventPath") as? NSObject.Type, let recordType = NSClassFromString("XCSynthesizedEventRecord") as? NSObject.Type else { return false }
        func imp(_ type: AnyClass, _ name: String) -> IMP? { class_getInstanceMethod(type, NSSelectorFromString(name)).map(method_getImplementation) }
        guard let makePath = imp(pathType, "initForTouchAtPoint:offset:"), let lift = imp(pathType, "liftUpAtOffset:"),
              let makeRecord = imp(recordType, "initWithName:interfaceOrientation:"), let send = imp(recordType, "synthesizeWithError:") else { return false }
        func alloc(_ type: NSObject.Type) -> AnyObject { (type as AnyObject).perform(NSSelectorFromString("alloc")).takeUnretainedValue() }
        let record = unsafeBitCast(makeRecord, to: MakeRecord.self)(alloc(recordType), NSSelectorFromString("initWithName:interfaceOrientation:"), "two taps", 1).takeUnretainedValue()
        for start in [0, gap] {
            let path = unsafeBitCast(makePath, to: MakePath.self)(alloc(pathType), NSSelectorFromString("initForTouchAtPoint:offset:"), point, start).takeUnretainedValue()
            unsafeBitCast(lift, to: Lift.self)(path, NSSelectorFromString("liftUpAtOffset:"), start + 0.05)
            _ = record.perform(NSSelectorFromString("addPointerEventPath:"), with: path)
        }
        return unsafeBitCast(send, to: Send.self)(record, NSSelectorFromString("synthesizeWithError:"), nil)
    }
}
