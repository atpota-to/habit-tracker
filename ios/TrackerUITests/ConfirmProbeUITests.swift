// PROBE

import XCTest

nonisolated final class ConfirmProbeUITests: XCTestCase {
    @MainActor func testProbe() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-route", "settings:Weight/health", "-fixture", "default", "-health", "samples",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        var said: [String] = []
        func button(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch }
        for gap in [0.2, 0.2, 0.25, 0.16, 0.2] {
            app.launch()
            XCTAssertTrue(button("Use Apple Health").waitForExistence(timeout: 60))
            button("Use Apple Health").tap()
            XCTAssertTrue(button("Copied into the tracker").waitForExistence(timeout: 15))
            button("Copied into the tracker").tap()
            let next = button("Next").frame
            let went = Self.tapTwice(CGPoint(x: next.midX, y: next.midY), gap: gap)
            Thread.sleep(forTimeInterval: 2)
            let copy = button("Copy them"), stayed = copy.exists
            if stayed { copy.tap() }
            said.append("\(gap): went \(went), stayed \(stayed), then on \(button("Continue").waitForExistence(timeout: 5))")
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
