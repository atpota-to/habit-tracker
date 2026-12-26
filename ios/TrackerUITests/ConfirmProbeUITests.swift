// PROBE

import XCTest

nonisolated final class ConfirmProbeUITests: XCTestCase {
    @MainActor func testProbe() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-gallery", "overlays", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        var said: [String] = [], answer = CGRect.zero
        for gap in [1.5, 0.8, 0.55, 0.4, 0.3, 0.2, 0.1] {
            app.launch()
            let ask = app.buttons["Leave the challenge"].firstMatch, go = app.buttons["Leave"].firstMatch
            XCTAssertTrue(ask.waitForExistence(timeout: 60))
            if answer == .zero {
                ask.tap()
                XCTAssertTrue(go.waitForExistence(timeout: 10))
                answer = go.frame
                app.buttons["Cancel"].firstMatch.tap()
                XCTAssertTrue(go.waitForNonExistence(timeout: 10))
            }
            for _ in 0..<8 where abs(ask.frame.midY - answer.midY) > 8 {
                let from = app.coordinate(withNormalizedOffset: .init(dx: 0.98, dy: 0.5))
                let by = max(-250, min(250, answer.midY - ask.frame.midY))
                from.press(forDuration: 0.05, thenDragTo: from.withOffset(.init(dx: 0, dy: by)), withVelocity: .slow, thenHoldForDuration: 0.3)
            }
            let both = ask.frame.intersection(answer)
            guard !both.isNull else { said.append("\(gap): \(ask.frame) misses \(answer)"); continue }
            let went = Self.tapTwice(CGPoint(x: both.midX, y: both.midY), gap: gap)
            Thread.sleep(forTimeInterval: 4)
            said.append("\(gap): went \(went), question up \(go.exists) at \(both)")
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
